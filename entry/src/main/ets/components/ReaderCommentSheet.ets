import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { webview } from '@kit.ArkWeb';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Book } from '../model/Book';
import { CommentCursor, ReaderParagraphComment, ReaderCommentMessage, ReaderCommentMessages } from '../model/ReaderComment';
import { BookSourceService } from '../service/BookSourceService';
import { OpenPluginService } from '../service/OpenPluginService';
import { LocalRuleReaderActionResult } from '../service/rulesource/LocalRuleRuntimeTypes';
import { LightSourceRequest } from '../service/rulesource/light/LightSourceRequestPolicy';
import { LightPersistedCookieRecord, LightSourceCookies } from '../service/rulesource/light/LightSourceCookies';
import { LocalRuleWebSession } from '../service/rulesource/LocalRuleWebSession';
import { ReaderCommentWebPolicy } from '../service/text/ReaderCommentWebPolicy';
import { LightReaderCommentDocument } from '../service/rulesource/light/LightReaderCommentDocument';
import { ListDataSource } from '../utils/ListDataSource';
import { AppColor } from '../theme/Theme';

@ComponentV2
struct CommentThread {
  @Require @Param root: ReaderCommentMessage;
  @Local expanded: boolean = false;
  @Local busy: boolean = false;
  @Local failed: boolean = false;
  @Local page: ReaderCommentMessages = new ReaderCommentMessages();
  @Local limit: number = 0;

  aboutToAppear(): void {
    this.page.cursors = [new CommentCursor(this.root.plugin ?? '', this.root.thread ?? '')];
  }

  private async load(): Promise<void> {
    this.busy = true;
    this.failed = false;
    try {
      if (this.limit >= this.page.items.length && this.page.cursors.length) {
        this.page = await OpenPluginService.instance.more(this.page);
      }
      this.limit = Math.min(this.page.items.length, this.limit + 10);
    } catch (_error) { this.failed = true; }
    finally { this.busy = false; }
  }

  build() {
    Column({ space: 8 }) {
      Button(this.expanded ? $r('app.string.jt_collapse') : $r('app.string.jt_replies'))
        .fontColor(AppColor.Brand).fontSize(13).backgroundColor(Color.Transparent).height(30)
        .onClick((): void => {
          this.expanded = !this.expanded;
          if (this.expanded && !this.busy && !this.limit) this.load();
        })
      if (this.expanded) {
        ForEach(this.page.items.slice(0, this.limit), (item: ReaderCommentMessage) => {
          Column({ space: 4 }) {
            Text(item.author || $r('app.string.reader_comment_guest')).fontSize(12).fontColor(AppColor.Brand)
            if (item.replyTo) {
              Text($r('app.string.reader_comment_reply_to', item.replyTo)).fontSize(12).fontColor($r('sys.color.font_secondary'))
            }
            Text(item.text).fontSize(14).fontColor($r('sys.color.font_primary')).copyOption(CopyOptions.LocalDevice)
          }.alignItems(HorizontalAlign.Start).width('100%').padding(10).borderRadius(10)
            .backgroundColor($r('app.color.reader_comment_bubble_background'))
        }, (item: ReaderCommentMessage): string => item.id)
        if (this.busy) {
          InfinityLoadingIndicator({ indicatorSize: 18 })
        } else if (this.failed || this.limit < this.page.items.length || this.page.cursors.length) {
          Button(this.failed ? $r('app.string.common_retry') : $r('app.string.jt_more'))
            .fontColor(AppColor.Brand).backgroundColor(Color.Transparent).onClick((): void => { this.load(); })
        } else if (!this.limit) {
          Text($r('app.string.reader_comment_empty')).fontSize(12).fontColor($r('sys.color.font_secondary'))
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

class ReaderCommentCookie {
  url: string = '';
  header: string = '';
}

@ComponentV2
export struct ReaderCommentSheet {
  @Param book: Book | null = null;
  @Param chapterIndex: number = -1;
  @Param chapterDiscussion: boolean = false;
  @Param comment: ReaderParagraphComment = new ReaderParagraphComment();
  @Param dark: boolean = false;
  @Param offlineComments: ReaderCommentMessages | null = null;
  @Event onClose: () => void = () => {};
  @Local loading: boolean = true;
  @Local failed: boolean = false;
  @Local ready: boolean = false;
  @Local message: string = '';
  @Local itemCount: number = 0;
  @Local pluginSelected: boolean = false;
  @Local hotOnly: boolean = false;
  @Local commentScope: string = 'chapter';
  @Local hotCount: number = 0;
  private hotItems: ListDataSource<ReaderCommentMessage> = new ListDataSource<ReaderCommentMessage>();
  @Local page: ReaderCommentMessages = new ReaderCommentMessages();
  @Local paging: boolean = false;
  @Local pageFailed: boolean = false;
  @Local visibleCount: number = 0;
  private pluginItems: ListDataSource<ReaderCommentMessage> = new ListDataSource<ReaderCommentMessage>();
  private scopeItems: ListDataSource<ReaderCommentMessage> = new ListDataSource<ReaderCommentMessage>();
  private items: ListDataSource<ReaderCommentMessage> = new ListDataSource<ReaderCommentMessage>();
  private controller: webview.WebviewController = new webview.WebviewController();
  private request: LightSourceRequest = new LightSourceRequest(2);
  private result: LocalRuleReaderActionResult = new LocalRuleReaderActionResult();
  private alive: boolean = false;
  private serial: number = 0;
  private lease: number = 0;
  private timer: number = -1;
  private collectTimer: number = -1;
  private documentBase64: string = '';
  private started: boolean = false;
  private served: boolean = false;
  private cookiesReady: boolean = false;
  private storedCookies: LightPersistedCookieRecord[] = [];
  private header: string = '';
  private visited: string[] = [];
  private closing: Promise<void> = Promise.resolve();
  private sourceUrl: string = '';

  aboutToAppear(): void {
    this.alive = true;
    this.commentScope = this.chapterDiscussion ? 'chapter' : 'paragraph';
    if (this.comment.messages) {
      this.page = this.comment.messages;
      const hot = this.page.items.filter((item: ReaderCommentMessage): boolean => item.hot === true);
      this.hotItems.setItems(hot);
      this.hotCount = hot.length;
      this.pluginSelected = !this.comment.url || hot.length > 0;
      this.showPage();
    }
    this.prepare();
  }
  aboutToDisappear(): void {
    this.alive = false;
    this.serial++;
    this.request.cancel();
    this.clearTimer();
    this.releaseWeb();
  }

  private showPage(): void {
    this.visibleCount = Math.min(this.page.items.length, this.visibleCount + 20);
    this.pluginItems.setItems(this.page.items.slice(0, this.visibleCount));
    this.refreshScopeItems();
  }

  private refreshScopeItems(): void {
    const visible = this.page.items.slice(0, this.visibleCount).filter((item: ReaderCommentMessage): boolean => {
      if (this.commentScope === 'hot') return item.hot === true || item.scope === 'hot';
      if (item.scope === undefined) return this.commentScope === 'chapter' && item.hot !== true;
      return item.scope === this.commentScope;
    });
    this.scopeItems.setItems(visible);
  }

  private scopeCount(scope: string): number {
    return this.page.items.filter((item: ReaderCommentMessage): boolean => {
      if (scope === 'hot') return item.hot === true || item.scope === 'hot';
      if (item.scope === undefined) return scope === 'chapter' && item.hot !== true;
      return item.scope === scope;
    }).length;
  }

  private selectScope(scope: string): void {
    this.commentScope = scope;
    this.hotOnly = scope === 'hot';
    this.refreshScopeItems();
  }

  private async loadMore(): Promise<void> {
    if (this.hotOnly || this.paging || !this.pluginSelected) return;
    this.pageFailed = false;
    this.paging = true;
    try {
      if (this.visibleCount < this.page.items.length) {
        this.showPage();
      } else if (this.page.cursors?.length) {
        this.page = await OpenPluginService.instance.more(this.page);
        this.showPage();
      }
    } catch (_error) { this.pageFailed = true; }
    finally { this.paging = false; }
  }

  private clearTimer(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    if (this.collectTimer >= 0) clearTimeout(this.collectTimer);
    this.timer = -1;
    this.collectTimer = -1;
  }

  private accept(raw: string): boolean {
    const data: ReaderCommentMessages = JSON.parse(LightReaderCommentDocument.parse(raw));
    if (data.items.length === 0 && !data.empty) return false;
    this.releaseWeb();
    this.showSource(data, this.serial);
    return true;
  }

  private async showSource(data: ReaderCommentMessages, ticket: number): Promise<void> {
    const result = this.book && data.items.length > 0 ?
      await OpenPluginService.instance.sourceComments(this.book, this.chapterIndex,
        this.chapterDiscussion, this.comment.offset, data) : data;
    if (!this.alive || ticket !== this.serial) return;
    this.items.setItems(result.items);
    this.itemCount = result.items.length;
    this.loading = false;
  }

  private collect(): void {
    if (!this.alive || !this.ready || this.failed || this.collectTimer >= 0) return;
    const ticket = this.serial;
    this.collectTimer = setTimeout((): void => {
      this.collectTimer = -1;
      this.controller.runJavaScript(LightReaderCommentDocument.COLLECT).then((raw: string): void => {
        if (!this.alive || ticket !== this.serial || !this.ready || this.failed) return;
        if (!this.accept(raw)) this.collect();
      }).catch((): void => {
        if (this.alive && ticket === this.serial && this.ready && !this.failed) this.collect();
      });
    }, 250);
  }

  private async prepare(): Promise<void> {
    // EPUB notes are already extracted from the bounded local reader: no second Web lease or source request.
    if (this.offlineComments !== null) {
      this.items.setItems(this.offlineComments.items);
      this.itemCount = this.offlineComments.items.length;
      this.loading = false;
      return;
    }
    const ticket = ++this.serial;
    this.request.cancel();
    await this.releaseWeb();
    if (!this.alive || ticket !== this.serial) return;
    this.request = new LightSourceRequest(2);
    this.loading = true;
    this.failed = false;
    this.message = '';
    this.itemCount = 0;
    this.items.setItems([]);
    this.started = false;
    this.served = false;
    this.visited = [];
    this.controller = new webview.WebviewController();
    try {
      const book = this.book;
      if (!book) throw new Error('Missing book');
      this.sourceUrl = book.sourceUrl;
      const result = await BookSourceService.getParagraphComment(book, this.chapterIndex, this.comment.url, this.request);
      if (!this.alive || ticket !== this.serial) return;
      this.result = result;
      if (this.accept(result.commentData || result.value || '')) return;
      if (!result.html && !result.url) {
        this.loading = false;
        this.message = result.message || result.value || '';
        return;
      }
      if ((result.html?.length ?? 0) > 2 * 1024 * 1024) throw new Error('Comment page too large');
      if (!result.offline && !ReaderCommentWebPolicy.remote(result.url)) {
        if (!result.html) throw new Error('Invalid comment address');
        result.url = 'https://reader-comments.invalid/';
      }
      this.documentBase64 = result.offline ? new util.Base64Helper().encodeToStringSync(
        new util.TextEncoder().encodeInto(result.html)) : '';
      const lease = await LocalRuleWebSession.acquire(20000);
      if (!this.alive || ticket !== this.serial) { LocalRuleWebSession.release(lease); return; }
      this.lease = lease;
      this.storedCookies = result.offline ? [] : await LightSourceCookies.getStoredCookieRecords(this.sourceUrl);
      this.header = result.offline ? '' : await LightSourceCookies.getStoredCookieHeader(this.sourceUrl, result.url);
      if (!this.alive || ticket !== this.serial) { await this.releaseWeb(); return; }
      this.ready = true;
      this.timer = setTimeout((): void => { if (ticket === this.serial && this.alive) this.fail(); }, 20000);
    } catch (error) {
      hilog.warn(0x0000, 'ReaderComment', 'prepare failed: %{public}s',
        String(error).replace(/https?:\/\/\S+/g, '[url]').substring(0, 240));
      if (this.alive && ticket === this.serial) this.fail();
    }
  }

  private fail(): void {
    this.clearTimer();
    this.request.cancel();
    this.loading = false;
    this.failed = true;
    this.releaseWeb();
  }

  private attach(): void {
    if (!this.alive || this.lease === 0) return;
    try {
      webview.WebCookieManager.clearAllCookiesSync(true);
      this.controller.clearSslCache();
      for (const record of this.storedCookies) {
        webview.WebCookieManager.configCookieSync(record.url, record.cookie, true, true);
      }
      const origin = LightSourceCookies.requestOrigin(this.result.url);
      if (!this.result.offline && !this.storedCookies.some((record: LightPersistedCookieRecord): boolean =>
        LightSourceCookies.requestOrigin(record.url) === origin)) {
        for (const raw of this.header.split(';')) {
          const pair = raw.trim();
          if (pair.indexOf('=') > 0) webview.WebCookieManager.configCookieSync(this.result.url, pair + '; Path=/', true, true);
        }
      }
      this.cookiesReady = true;
      this.storedCookies = [];
      this.header = '';
    } catch (_error) { this.fail(); }
  }

  private pageEnd(url: string): void {
    if (!this.alive || !this.ready || this.failed) return;
    if (!this.started) {
      if (url !== 'about:blank' || !this.cookiesReady) return;
      this.started = true;
      try {
        if (this.result.offline) this.controller.loadData(this.documentBase64, 'text/html', 'base64');
        else this.controller.loadUrl(this.result.url);
        this.collect();
      } catch (_error) { this.fail(); }
      return;
    }
    if (url === 'about:blank') return;
    this.remember(url);
    this.collect();
    try { this.controller.clearHistory(); } catch (_error) { /* 网页已退出 */ }
  }

  @Builder
  commentRow(item: ReaderCommentMessage) {
    Row({ space: 10 }) {
      Stack() {
        Circle().fill(AppColor.BrandSoft).width(34).height(34)
        Text(item.author.substring(0, 1) || $r('app.string.reader_comment_avatar'))
          .fontSize(15).fontColor(AppColor.Brand).fontWeight(FontWeight.Medium)
        if (item.avatar) {
          Image(item.avatar).width(34).height(34).borderRadius(17).objectFit(ImageFit.Cover)
        }
      }.width(34).height(34)
      Column({ space: 6 }) {
        Text(item.author || $r('app.string.reader_comment_guest')).fontSize(12)
          .fontColor($r('sys.color.font_secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Column({ space: 6 }) {
          if (item.replyTo) {
            Text($r('app.string.reader_comment_reply_to', item.replyTo)).fontSize(12).fontColor(AppColor.Brand)
          }
          Text(item.text).fontSize(15).lineHeight(23).fontColor($r('sys.color.font_primary'))
            .copyOption(CopyOptions.LocalDevice).width('100%')
        }.alignItems(HorizontalAlign.Start).padding({ left: 14, right: 14, top: 11, bottom: 11 })
          .backgroundColor($r('app.color.reader_comment_bubble_background'))
          .border({ width: 1, color: $r('app.color.reader_comment_bubble_border') })
          .borderRadius({ topLeft: 4, topRight: 16, bottomLeft: 16, bottomRight: 16 }).width('100%')
        if (item.thread) { CommentThread({ root: item }) }
        if (item.time || item.likes) {
          Row({ space: 10 }) {
            if (item.time) { Text(item.time).fontSize(10).fontColor($r('sys.color.font_tertiary')) }
            if (item.likes && item.likes !== '0') {
              Text($r('app.string.reader_comment_likes', item.likes)).fontSize(10).fontColor($r('sys.color.font_tertiary'))
            }
          }
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: item.replyTo ? 28 : 18, right: 22 })
  }

  private remember(url: string): void {
    if (ReaderCommentWebPolicy.remote(url) && !this.visited.includes(url) && this.visited.length < 16) this.visited.push(url);
  }

  private intercept(request: WebResourceRequest): WebResourceResponse | null {
    const url = request.getRequestUrl();
    if (this.result.offline && !ReaderCommentWebPolicy.navigation(url, true, request.isMainFrame(), this.documentBase64) &&
      !/^data:image\//i.test(url)) return this.response('', 403);
    if (!this.result.offline && this.result.html && !this.served && request.isMainFrame() && url === this.result.url) {
      this.served = true;
      return this.response(this.result.html, 200);
    }
    return null;
  }

  private response(html: string, status: number): WebResourceResponse {
    const response = new WebResourceResponse();
    response.setResponseData(html);
    response.setResponseCode(status);
    response.setReasonMessage(status === 200 ? 'OK' : 'Blocked');
    response.setResponseMimeType('text/html');
    response.setResponseEncoding('UTF-8');
    return response;
  }

  private releaseWeb(): Promise<void> {
    this.clearTimer();
    this.ready = false;
    const lease = this.lease;
    if (lease === 0) return this.closing;
    this.lease = 0;
    const snapshots: ReaderCommentCookie[] = [];
    try { this.controller.stop(); } catch (_error) { /* 已停止 */ }
    if (this.cookiesReady && !this.result.offline) {
      for (const url of this.visited) {
        try {
          const snapshot = new ReaderCommentCookie();
          snapshot.url = url;
          snapshot.header = webview.WebCookieManager.fetchCookieSync(url, true);
          snapshots.push(snapshot);
        } catch (_error) { /* 读取失败不能清空已存会话 */ }
      }
    }
    this.cookiesReady = false;
    const sourceUrl = this.sourceUrl;
    this.closing = (async (): Promise<void> => {
      try {
        for (const snapshot of snapshots) {
          try { await LightSourceCookies.saveWebCookies(sourceUrl, snapshot.url, snapshot.header); }
          catch (_error) { /* 退出仍须释放租约 */ }
        }
        // 等 Web 条件节点卸载后再允许其他书源使用无痕容器。
        await new Promise<void>((resolve): void => { setTimeout(resolve, 0); });
      } finally {
        try { webview.WebCookieManager.clearAllCookiesSync(true); } catch (_error) { /* 容器已销毁 */ }
        LocalRuleWebSession.release(lease);
      }
    })();
    return this.closing;
  }

  @Builder
  private messageList(messages: ListDataSource<ReaderCommentMessage>) {
    List({ space: 18 }) {
      LazyForEach(messages, (item: ReaderCommentMessage) => {
        ListItem() { this.commentRow(item) }
      }, (item: ReaderCommentMessage): string => item.id)
      if (!this.hotOnly && this.pluginSelected && (this.visibleCount < this.page.items.length || this.page.cursors?.length || this.paging)) {
        ListItem() {
          Button(this.paging ? $r('app.string.reader_comment_loading') :
            (this.pageFailed ? $r('app.string.common_retry') : $r('app.string.jt_more')))
            .enabled(!this.paging).width('100%').fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
            .onClick((): void => { this.loadMore(); })
        }
      }
    }.onReachEnd((): void => { this.loadMore(); })
      .width('100%').height('100%').contentStartOffset(4).contentEndOffset(28).scrollBar(BarState.Off)
      .id('reader-comment-messages')
  }

  @Builder
  private originTab(label: Resource, plugin: boolean) {
    Button(label).fontSize(14).height(34).layoutWeight(1)
      .fontColor(this.pluginSelected === plugin ? AppColor.Brand : $r('sys.color.font_secondary'))
      .backgroundColor(this.pluginSelected === plugin ? AppColor.BrandSoft : Color.Transparent)
      .onClick((): void => { this.hotOnly = false; this.pluginSelected = plugin; })
  }

  @Builder
  private commentScopeTabs() {
    Row({ space: 6 }) {
      ForEach(['paragraph', 'chapter', 'hot'], (scope: string) => {
        Button(scope === 'paragraph' ? $r('app.string.jtp_paragraph') :
          scope === 'chapter' ? $r('app.string.jtp_chapter') : $r('app.string.jtp_hot'))
          .fontSize(13).height(34).enabled(this.scopeCount(scope) > 0)
          .fontColor(this.commentScope === scope ? AppColor.Brand : $r('sys.color.font_secondary'))
          .backgroundColor(this.commentScope === scope ? AppColor.BrandSoft : Color.Transparent)
          .onClick((): void => this.selectScope(scope))
      }, (scope: string): string => scope)
    }.width('100%').padding({ left: 20, right: 20, bottom: 8 })
  }

  build() {
    Column() {
      Row() {
        Text(this.chapterDiscussion ? $r('app.string.jtp_chapter') : $r('app.string.reader_comment_title'))
          .fontSize(18).fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        if (this.pluginSelected || this.itemCount > 0) {
          Text(String(this.hotOnly ? this.hotCount : (this.pluginSelected ? this.page.items.length : this.itemCount)))
            .fontSize(12).fontColor(AppColor.Brand).margin({ left: 8 })
        }
        Blank()
        Button($r('app.string.common_close')).fontSize(14).fontColor(AppColor.Brand)
          .height(40)
          .backgroundColor(Color.Transparent).onClick((): void => this.onClose())
      }.width('100%').height(40).padding({ left: 20, right: 12 })
      if (this.comment.url && this.comment.messages) {
        Row({ space: 8 }) {
          this.originTab($r('app.string.reader_comment_source'), false)
          this.originTab($r('app.string.reader_comment_plugin'), true)
        }.width('100%').padding({ left: 20, right: 20, bottom: 10 })
      }
      if (this.pluginSelected && this.page.items.length > 0) {
        this.commentScopeTabs()
      }
      Stack() {
        if (this.ready) {
          Web({ src: 'about:blank', controller: this.controller, incognitoMode: true })
            .width('100%').height('100%')
            .opacity(0).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
            .javaScriptAccess(true).domStorageAccess(!this.result.offline).databaseAccess(false)
            .fileAccess(false).geolocationAccess(false).mixedMode(MixedMode.None)
            .blockNetwork(this.result.offline === true).onlineImageAccess(!this.result.offline)
            .multiWindowAccess(false).allowWindowOpenMethod(false)
            .darkMode(this.dark ? WebDarkMode.On : WebDarkMode.Off).forceDarkAccess(false)
            .onControllerAttached((): void => this.attach())
            .onOverrideUrlLoading((request: WebResourceRequest): boolean =>
              !ReaderCommentWebPolicy.navigation(request.getRequestUrl(), this.result.offline === true, request.isMainFrame(), this.documentBase64))
            .onLoadIntercept((event?: OnLoadInterceptEvent): boolean => !!event?.data &&
              !ReaderCommentWebPolicy.navigation(event.data.getRequestUrl(), this.result.offline === true, event.data.isMainFrame(), this.documentBase64))
            .onInterceptRequest((event?: OnInterceptRequestEvent): WebResourceResponse | null => event ? this.intercept(event.request) : null)
            .onPermissionRequest((event: OnPermissionRequestEvent): void => event.request.deny())
            .onShowFileSelector((event: OnShowFileSelectorEvent): boolean => { event.result.handleFileList([]); return true; })
            .onAlert((event: OnAlertEvent): boolean => { event.result.handleCancel(); return true; })
            .onConfirm((event: OnConfirmEvent): boolean => { event.result.handleCancel(); return true; })
            .onPrompt((event: OnPromptEvent): boolean => { event.result.handleCancel(); return true; })
            .onPageBegin((event: OnPageBeginEvent): void => this.remember(event.url))
            .onPageEnd((event: OnPageEndEvent): void => this.pageEnd(event.url))
            .onErrorReceive((event: OnErrorReceiveEvent): void => {
              if (event.request.isMainFrame()) {
                hilog.warn(0x0000, 'ReaderComment', 'web failed: %{public}d', event.error.getErrorCode());
                this.fail();
              }
            })
            .onHttpErrorReceive((event: OnHttpErrorReceiveEvent): void => {
              if (event.request.isMainFrame()) {
                hilog.warn(0x0000, 'ReaderComment', 'http failed: %{public}d', event.response.getResponseCode());
                this.fail();
              }
            })
        }
        if (this.pluginSelected) {
          this.messageList(this.scopeItems)
        } else if (this.itemCount > 0) {
          this.messageList(this.items)
        } else {
          Column({ space: 14 }) {
            if (this.loading) { InfinityLoadingIndicator({ indicatorSize: 30 }) }
            Text(this.failed ? $r('app.string.reader_comment_failed') : this.loading ?
              $r('app.string.reader_comment_loading') : this.message || $r('app.string.reader_comment_empty'))
              .fontSize(14).fontColor($r('sys.color.font_secondary')).textAlign(TextAlign.Center)
            if (this.failed) {
              Button($r('app.string.common_retry')).fontColor(AppColor.OnBrand).backgroundColor(AppColor.Brand)
                .onClick((): void => { this.prepare(); })
            }
          }.width('100%').height('100%').padding(24).justifyContent(FlexAlign.Center)
        }
      }.layoutWeight(1).width('100%')
    }.width('100%').height('100%').backgroundColor(Color.Transparent)
  }
}

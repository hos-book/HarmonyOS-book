import { url } from '@kit.ArkTS';
import { OpenPluginService, PluginInput, PluginNode, PluginLayout, PluginRoute, capabilityTitle } from '../service/OpenPluginService';
import { AppColor, AppFont, AppTheme, AppSpace } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';
import { ListDataSource } from '../utils/ListDataSource';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { AudioService } from '../service/AudioService';
import { SearchCache } from '../utils/SearchCache';
import { LocalRuleSourceImportParser } from '../service/rulesource/LocalRuleSourceImportParser';
import { LocalRuleSourceImportService } from '../service/rulesource/LocalRuleSourceImportService';
import { BookListService } from '../service/BookListService';
import { BookSourceService } from '../service/BookSourceService';
import { DataService } from '../service/DataService';
import { TextReadingProgressService } from '../service/text/TextReadingProgressService';
import { ReaderParagraphComment } from '../model/ReaderComment';
import { ReaderCommentSheet } from '../components/ReaderCommentSheet';
import { PluginVideoPlayer } from '../components/PluginVideoPlayer';
import { PreferenceService } from '../service/PreferenceService';
import { LightSourceCookies } from '../service/rulesource/light/LightSourceCookies';

class BookQuery {
  keyword: string;
  constructor(keyword: string) { this.keyword = keyword; }
}

@ComponentV2
export struct OpenPluginPage {
  @Param embedded: boolean = false;
  @Param bottomInset: number = 0;
  @Local refreshing: boolean = false;
  @Require @Param route: PluginRoute;
  @Require @Param navStack: NavPathStack;
  @Local loading: boolean = true;
  @Local failed: boolean = false;
  @Local query: string = '';
  @Local episode: PluginNode | null = null;
  @Local expanded: boolean = false;
  @Local showingHistory: boolean = false;
  @Local layout: PluginLayout = new PluginLayout();
  @Local empty: boolean = false;
  @Local comments: ReaderParagraphComment = new ReaderParagraphComment();
  @Local showingComments: boolean = false;
  private items: ListDataSource<PluginNode> = new ListDataSource<PluginNode>();

  aboutToAppear(): void {
    this.query = this.route.input.query;
    this.load();
  }

  private async playSong(node: PluginNode): Promise<void> {
    const playlist = OpenPluginService.playlist(this.route.id, node, this.layout.children);
    const book = playlist.book;
    if (!book) return;
    SearchCache.put(book);
    await AudioService.getInstance().playChapter(book, book.chapters[playlist.index]);
    this.navStack.pushPathByName('player', book.id);
  }

  private async importSource(): Promise<void> {
    const definition = await OpenPluginService.instance.sourceDefinition(this.route.id);
    const report = LocalRuleSourceImportParser.parse(definition);
    if (!report.sources.length) throw new Error('plugin_source');
    const stats = await LocalRuleSourceImportService.importSourcesWithStats(report.sources);
    const sourceUrl = stats.affectedUrls[0];
    if (sourceUrl) {
      const plugin = OpenPluginService.instance.providers('bookSource').find(item => item.id === this.route.id);
      if (plugin?.account && plugin.accountCookie && sourceUrl.startsWith('https://')) {
        const address = url.URL.parseURL(sourceUrl);
        if (address.hostname.toLowerCase() === plugin.host.toLowerCase() && !address.port) {
          await LightSourceCookies.saveWebCookies(sourceUrl, plugin.account.cookieUrl, plugin.accountCookie);
        }
      }
      await PreferenceService.setHomeSourceUrl(sourceUrl);
    }
    this.getUIContext().getPromptAction().showToast({
      message: $r('app.string.source_manage_import_result', stats.writtenCount, stats.duplicateCount, stats.skippedLockedCount)
    });
    this.navStack.pushPathByName('ruleSources', null);
  }

  private async shelf(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const books = await BookListService.shelf(context);
    const nodes: PluginNode[] = [];
    for (const entry of books) {
      if (entry.book.contentType !== 'text') continue;
      const node = new PluginNode();
      node.type = 'shelf';
      node.id = entry.book.id;
      node.text = entry.book.title;
      node.detail = entry.book.author;
      nodes.push(node);
    }
    this.layout = new PluginLayout();
    this.items.setItems(nodes);
    this.empty = nodes.length === 0;
  }

  private async chooseBook(node: PluginNode): Promise<void> {
    if (this.route.input.action.startsWith('shelf:')) {
      const input = new PluginInput();
      input.capability = this.route.input.capability;
      input.action = 'bind:' + this.route.input.action.slice(6);
      input.book = node.text;
      input.author = node.detail;
      this.layout = await OpenPluginService.instance.render(this.route.id, input);
      this.items.setItems(this.layout.children);
      return;
    }
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const book = await DataService.getBookById(context, node.id);
    if (!book) return;
    this.loading = true;
    try {
      const position = await TextReadingProgressService.get(context, book.id);
      const index = position?.resourceIndex ?? 0;
      const chapter = book.chapters[index];
      const text = await BookSourceService.getTextChapterContent(book, chapter.originSourceValue ?? chapter.source.value,
        chapter.title, chapter.variables);
      const discussion = await OpenPluginService.instance.discussion(book, index, text.content, false, [], this.route.id);
      if (discussion.chapter) {
        this.comments = discussion.chapter;
        this.showingComments = true;
      } else {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.reader_comment_empty') });
      }
    } finally { this.loading = false; }
  }

  @Builder
  private discussionSheet(): void {
    ReaderCommentSheet({ chapterDiscussion: true, comment: this.comments, offlineComments: this.comments.messages ?? null,
      onClose: (): void => { this.showingComments = false; } })
  }

  private async load(): Promise<void> {
    this.loading = !this.refreshing;
    this.failed = false;
    this.episode = null;
    try {
      if (this.route.input.action.startsWith('shelf:') || this.route.input.action === 'refreshComments') {
        await this.shelf();
        return;
      }
      this.layout = await OpenPluginService.instance.render(this.route.id, this.route.input);
      this.items.setItems(this.layout.children);
      this.empty = this.layout.children.length === 0;
    } catch (_error) { this.failed = true; }
    finally { this.loading = false; this.refreshing = false; }
  }

  private async toggleHistory(): Promise<void> {
    this.showingHistory = !this.showingHistory;
    const items = this.showingHistory ? await OpenPluginService.instance.videoHistory(this.route.id) : this.layout.children;
    this.items.setItems(items);
    this.empty = items.length === 0;
  }

  private open(action: string): void {
    const input: PluginInput = JSON.parse(JSON.stringify(this.route.input));
    input.query = this.query;
    input.action = action;
    this.episode = null;
    this.navStack.pushPathByName('openPlugin', new PluginRoute(this.route.id, input));
  }

  private select(node: PluginNode): void {
    this.dispatch(node).catch((): void => {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    });
  }

  private async dispatch(node: PluginNode): Promise<void> {
    if (node.type === 'shelf') await this.chooseBook(node);
    else if (node.type === 'book' && node.bookId) this.navStack.pushPathByName('detail', node.bookId);
    else if (node.type === 'book') this.navStack.pushPathByName('search', new BookQuery(node.target));
    else if (node.type === 'sources') this.navStack.pushPathByName('ruleSources', null);
    else if (node.type === 'button') this.open(node.target);
    else if (node.type === 'importSource') await this.importSource();
    else if (node.type === 'track') await this.playSong(node);
    else if (node.type === 'episode') {
      this.episode = node;
      const history = await OpenPluginService.instance.videoHistory(this.route.id, node);
      if (this.showingHistory) this.items.setItems(history);
    }
  }

  @Builder
  private card(node: PluginNode): void {
    Flex({ direction: this.layout.columns > 1 ? FlexDirection.Column : FlexDirection.Row,
      alignItems: ItemAlign.Start }) {
      if (node.cover) {
        Image(node.cover).width(this.layout.columns > 1 ? '100%' : node.coverWidth)
          .aspectRatio(node.ratio).objectFit(ImageFit.Cover).borderRadius(node.radius)
      }
      Column({ space: AppSpace.Xs }) {
        if (node.badge) {
          Text(node.badge).fontSize(12).fontColor(Color.White).backgroundColor(AppColor.Brand)
            .borderRadius(6).padding({ left: 6, right: 6, top: 2, bottom: 2 })
        }
        Text(node.text).fontSize(node.fontSize)
          .fontColor(node.color || (node.target ? AppColor.Brand : AppTheme.TextPrimary))
          .fontWeight(node.type === 'title' ? FontWeight.Bold : FontWeight.Medium)
        if (node.detail) {
          Text(node.detail).fontColor(node.color || AppTheme.TextSecondary).fontSize(14).maxLines(3)
        }
      }.alignItems(HorizontalAlign.Start).padding(AppSpace.Sm).flexShrink(1)
    }.width('100%').backgroundColor(node.background || Color.Transparent)
      .borderRadius(node.radius).onClick((): void => { this.select(node); })
  }

  build() {
    Column({ space: this.expanded ? 0 : AppSpace.Sm }) {
      if (!this.expanded && !this.embedded) {
        Row({ space: AppSpace.Sm }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
          }.backgroundColor(Color.Transparent).accessibilityText($r('app.string.common_back'))
            .onClick((): void => { this.navStack.pop(); })
          Text(this.layout.title || (this.route.input.action.startsWith('shelf:') || this.route.input.action === 'refreshComments' ?
            $r('app.string.jt_shelf') : capabilityTitle(this.route.input.capability))).fontSize(AppFont.Title)
            .fontColor(AppTheme.TextPrimary).layoutWeight(1)
          if (OpenPluginService.instance.hasAccount(this.route.id)) {
            Button(OpenPluginService.instance.accountCookie(this.route.id).length > 0 ?
              $r('app.string.jtp_account_logged_in') : $r('app.string.jtp_account')).fontColor(AppColor.Brand)
              .backgroundColor(Color.Transparent)
              .onClick((): void => { this.navStack.pushPathByName('openPluginAccount', this.route.id); })
          }
          if (this.route.input.capability === 'video') {
            Button(this.showingHistory ? $r('app.string.jtp_episodes') : $r('app.string.jtp_recent'))
              .fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
              .onClick((): void => { this.toggleHistory(); })
          }
        }.width('100%')
        Search({ value: this.query, placeholder: $r('app.string.jtp_search') })
          .onChange((value: string): void => { this.query = value; })
          .onSubmit((): void => { this.open('search'); })
      }
      if (this.episode) {
        PluginVideoPlayer({ pluginId: this.route.id, episode: this.episode, expanded: this.expanded,
          onExpand: (value: boolean): void => { this.expanded = value; } })
          .width('100%').height(this.expanded ? '100%' : '38%')
      }
      if (!this.expanded) {
        if (this.loading) {
          InfinityLoadingIndicator({ indicatorSize: 32 })
        } else if (this.failed) {
          Text($r('app.string.comic_plugin_operation_error')).fontColor(AppTheme.TextSecondary)
          Button($r('app.string.common_retry')).backgroundColor(AppColor.Brand).onClick((): void => { this.load(); })
        } else if (this.empty) {
          Text($r('app.string.jtp_empty')).fontColor(AppTheme.TextSecondary)
        } else {
          Refresh({ refreshing: $$this.refreshing }) {
          Grid() {
            LazyForEach(this.items, (node: PluginNode) => {
              GridItem() { this.card(node) }
            }, (node: PluginNode): string => node.id)
            GridItem() { Row().height(this.bottomInset + WindowUtils.getBottomSafeVp() + AppSpace.Md) }
              .columnStart(0).columnEnd(this.layout.columns - 1)
          }.columnsTemplate('repeat(' + this.layout.columns + ', 1fr)')
            .columnsGap(this.layout.gap).rowsGap(this.layout.gap)
            .height('100%').width('100%')
            .backgroundColor(this.layout.background || Color.Transparent)
          }.layoutWeight(1).width('100%').pullToRefresh(this.route.input.capability === 'ranking')
            .onRefreshing((): void => { this.load(); })
        }
      }
    }.width('100%').height('100%').padding({ top: this.expanded || this.embedded ? 0 : WindowUtils.getStatusBarHeightVp() + AppSpace.Sm,
      left: this.expanded ? 0 : AppSpace.Md, right: this.expanded ? 0 : AppSpace.Md })
      .bindSheet(this.showingComments!!, this.discussionSheet(), {
        height: '72%', detents: ['72%', SheetSize.LARGE], dragBar: true, showClose: false
      })
  }
}

import { AppLocale } from '../utils/AppLocale';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { BookMetadataPolicy } from '../utils/BookMetadataPolicy';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { AppStorageV2, curves, LengthMetrics } from '@kit.ArkUI';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColor, AppSpace, AppFont, AppMaterial, AppTheme, AppTitleBar } from '../theme/Theme';
import { PhysicalBookCover, PHYSICAL_BOOK_COVER_RADIUS } from '../components/PhysicalBookCover';
import { ThemeBackgroundComponent } from '../components/ThemeBackgroundComponent';
import { ThemeBackgroundScene } from '../model/AppThemeVisual';
import { Book, Chapter } from '../model/Book';
import { GeneralSettings } from '../model/GeneralSettings';
import { PlayerStartParams, PlayerState, PLAYER_STATE_KEY } from '../model/PlayerState';
import { BookSourceService } from '../service/BookSourceService';
import { BookMetadataText as LocalRuleMetadataText } from '../utils/BookMetadataText';
import { DataService } from '../service/DataService';
import { PreferenceService, PlayHistoryItem } from '../service/PreferenceService';
import { DownloadService, DownloadUpdatePayload, EVT_DOWNLOAD_UPDATED } from '../service/DownloadService';
import { ChapterCacheService } from '../service/ChapterCacheService';
import { DownloadStore, DownloadBookRecord } from '../service/DownloadStore';
import { DownloadPolicy } from '../service/DownloadPolicy';
import { SourceDataService } from '../service/SourceDataService';
import { SearchCache } from '../utils/SearchCache';
import { WindowUtils } from '../utils/WindowUtils';
import { AdaptiveLayout } from '../utils/AdaptiveLayout';
import { TextReaderRouteParams, TextReadingPosition, EVT_READER_JUMP_CHAPTER, ReaderJumpChapterEvent } from '../model/TextReading';
import { TextReadingProgressService, EVT_TEXT_READING_PROGRESS_CHANGED } from '../service/text/TextReadingProgressService';
import { ReaderHoldingHandService } from '../service/text/ReaderHoldingHandService';
import { OneShotLayoutCallback, OneShotTransitionIds } from '../utils/OneShotTransition';
import { PlayerDragState, PlayerDragTransition } from '../utils/PlayerDragTransition';
import { CoverImage } from '../components/CoverImage';
import { ImmersiveCircleButton } from '../components/ImmersiveCircleButton';
import { ImmersiveActionButton } from '../components/ImmersiveActionButton';
import { ImmersiveSummaryTag } from '../components/ImmersiveSummaryTag';
import { BookGroupSheet } from '../components/BookGroupSheet';
import { BookPresentation } from '../model/BookPresentation';
import { ChapterSheet } from '../components/ChapterSheet';
import { BookSourceSwitchSheet } from '../components/BookSourceSwitchSheet';
import { BookSourcePromptService } from '../service/BookSourcePromptService';

const DETAIL_LOG_DOMAIN: number = 0x0000;
const DETAIL_LOG_TAG: string = 'BookDetailPage';

const META_INTRO_LINE_HEIGHT: number = 26;
const DETAIL_ACTION_HEIGHT: number = 46;

/**
 * HDS 迷你标题栏高度。详情页的顶栏按钮改由标题栏承载（见 DetailTitleBarActions），
 * 正文顶部要留出等高的占位，否则首屏标题会被标题栏压住。
 */
const DETAIL_TITLE_BAR_HEIGHT: number = 56;
const DETAIL_TOOL_ICON_SIZE: number = AppTitleBar.IconSize;

/**
 * 详情页返回拦截：目录/换源弹层打开时，返回键先关弹层而不是退整页。
 * 与 PlayerPage 的 PlayerBackInterceptor 同一套做法，由 Index.ets 的
 * detail NavDestination.onBackPressed 调用。
 */
export class DetailBackInterceptor {
  private static handler: (() => boolean) | null = null;

  static set(handler: (() => boolean) | null): void {
    DetailBackInterceptor.handler = handler;
  }

  /** 返回 true 表示已消费（关掉了弹层），false 表示放行（正常退页）。 */
  static consume(): boolean {
    return DetailBackInterceptor.handler ? DetailBackInterceptor.handler() : false;
  }
}

/**
 * 详情页顶栏按钮的共享状态。
 *
 * 为什么顶栏按钮不画在详情页自己身上：
 * 详情页用 HdsNavDestination 的 titleBar + scrollEffect 出顶部沉浸模糊，而 HDS 标题栏
 * 整体 zIndex 高于 NavDestinationContent（实测 dumpLayout 里 TitleBar zIndex=2），
 * 且会阻塞兄弟节点的命中测试。结果是页面自己画的返回/操作按钮既被模糊盖成灰影、
 * 也完全点不动（实测操作按钮不生效、点返回不退页）。所以按钮必须成为标题栏内容的一部分，
 * 由 Index.ets 的 titleBar({ content: { stackBuilder } }) 渲染。
 *
 * 但按钮要读详情页的刷新状态、要调详情页的方法，于是用这个单例做桥：动作回调由详情页
 * 在 aboutToAppear 里挂上，状态变化通过 onChanged 通知 Index（Index 必须改自己的 @Local
 * 才会重跑 stackBuilder，光改 @Trace 是刷不动标题栏内容的）。
 * 与 DetailBackInterceptor 同一套做法。
 */
@ObservedV2
export class DetailTitleBarState {
  @Trace refreshing: boolean = false;
  @Trace refreshBusy: boolean = true;
  @Trace toolsVisible: boolean = false;
  @Trace historyLabel: Resource | null = null;
  @Trace horizontalPadding: number = 16;
  onRefresh: () => void = () => {};
  onSwitchSource: () => void = () => {};
  onGroup: () => void = () => {};
  onHistory: () => void = () => {};
  /**
   * 状态变化通知。标题栏内容是一次性渲染的独立子树，靠 @Trace 刷不动它，
   * 只能由 Index 收到通知后改自己的 @Local，重跑 titleBar 的 stackBuilder。
   */
  onChanged: () => void = () => {};

  private static current: DetailTitleBarState = new DetailTitleBarState();

  static get(): DetailTitleBarState {
    return DetailTitleBarState.current;
  }
}

/**
 * 详情页顶栏由 Index.ets 渲染，返回居左，书籍操作与刷新居右。
 *
 * 刷新状态必须由 Index.ets 以 @Param 下发，不能在这里读 DetailTitleBarState 的 @Trace：
 * 实测标题栏内容是被 HDS 一次性渲染进独立子树的，外部 @ObservedV2 的 @Trace 变化
 * 不会触发这里重新 build（日志里 DetailTitleBarActions 只在启动时 build 了 3 次）。
 * 所以 Index 自己持一份 @Local，刷新状态一变就重跑 titleBar 的 stackBuilder。
 */
@ComponentV2
export struct DetailTitleBarActions {
  @Event onBack: () => void = () => {};
  @Param refreshing: boolean = false;
  @Param refreshBusy: boolean = true;
  @Param toolsVisible: boolean = false;
  @Param historyLabel: Resource | null = null;
  @Param horizontalPadding: number = 16;

  build() {
    Row() {
      ImmersiveCircleButton({
        icon: $r('sys.symbol.chevron_left'),
        label: $r('app.string.common_back'),
        diameter: AppTitleBar.ButtonSize,
        iconSize: DETAIL_TOOL_ICON_SIZE,
        onPress: (): void => this.onBack()
      })
      Blank()
      if (this.toolsVisible) {
        Row({ space: 8 }) {
          ImmersiveCircleButton({
            icon: $r('sys.symbol.arrow_left_arrow_right'), label: $r('app.string.book_detail_action_switch_source'),
            diameter: AppTitleBar.ButtonSize, iconSize: DETAIL_TOOL_ICON_SIZE,
            onPress: (): void => { DetailTitleBarState.get().onSwitchSource(); }
          })
          ImmersiveCircleButton({
            icon: $r('sys.symbol.folder'), label: $r('app.string.book_group_action'),
            diameter: AppTitleBar.ButtonSize, iconSize: DETAIL_TOOL_ICON_SIZE,
            onPress: (): void => { DetailTitleBarState.get().onGroup(); }
          })
          if (this.historyLabel !== null) {
            ImmersiveCircleButton({
              icon: $r('sys.symbol.clock'), label: this.historyLabel,
              diameter: AppTitleBar.ButtonSize, iconSize: DETAIL_TOOL_ICON_SIZE,
              onPress: (): void => { DetailTitleBarState.get().onHistory(); }
            })
          }
        }.margin({ right: 8 })
      }
      Stack({ alignContent: Alignment.Center }) {
        ImmersiveCircleButton({
          icon: $r('sys.symbol.arrow_clockwise'),
          label: this.refreshing ? $r('app.string.book_detail_refreshing') : $r('app.string.book_detail_refresh'),
          diameter: AppTitleBar.ButtonSize,
          iconSize: DETAIL_TOOL_ICON_SIZE,
          iconColor: this.refreshing ? Color.Transparent : AppTheme.TextPrimary,
          onPress: (): void => { DetailTitleBarState.get().onRefresh(); }
        })
        if (this.refreshing) {
          InfinityLoadingIndicator({ indicatorSize: DETAIL_TOOL_ICON_SIZE })
            .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        }
      }.width(AppTitleBar.ButtonSize).height(AppTitleBar.ButtonSize).enabled(!this.refreshBusy)
        .opacity(this.refreshBusy && !this.refreshing ? 0.45 : 1)
        .id('book-detail-refresh')
    }
    .width('100%')
    .height(DETAIL_TITLE_BAR_HEIGHT)
    .alignItems(VerticalAlign.Center)
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    // Transparent：自身与子节点照常响应，但不阻塞兄弟节点。
    // 注意这消不掉「顶部那条带拖不动正文」——真正阻塞的是 HDS 的 TitleBar 容器本身，
    // 这里只是别再多加一层阻塞。
    .hitTestBehavior(HitTestMode.Transparent)
  }
}

@ComponentV2
export struct BookDetailPage {
  @Local generalSettings: GeneralSettings = GeneralSettings.current;
  @Param navStack: NavPathStack = new NavPathStack();
  @Param bookId: string = '';
  /**
   * 正文滚动控制器，由详情 NavDestination 传入并共用（bindToScrollable）。
   * 顶栏的沉浸渐变模糊是 HDS 按这个 Scroller 的滚动量绘制的，必须与 Scroll 是同一个实例。
   */
  @Param contentScroller: Scroller = new Scroller();
  @Param transitionCoverHidden: boolean = false;
  @Param cardBook: Book | undefined = undefined;
  @Param recordEntryCover: image.PixelMap | undefined = undefined;
  @Local recordCoverReady: boolean = false;
  @Param identityShiftX: number = 0;
  @Param identityShiftY: number = 0;
  @Param bodyShiftY: number = 0;
  @Param deferEntry: boolean = false;
  @Param coverExpansion: boolean = false;
  @Param backgroundReveal: number = 1;
  @Param heroReveal: number = 1;
  @Param infoReveal: number = 1;
  @Param bodyReveal: number = 1;
  @Param introReveal: number = 1;
  private entryStarted: boolean = false;
  @Local entryMaterialStage: number = 0;
  @Local ambientOpacity: number = 0;
  @Local book: Book | null = null;
  @Local loadingDetail: boolean = true;
  @Local resolvingBook: boolean = true;
  @Local refreshing: boolean = false;
  @Local loadFailed: boolean = false;
  @Local isFavorite: boolean = false;
  @Local loadingToc: boolean = false;
  @Local tocFailed: boolean = false;
  private tocGeneration: number = 0;
  private detailActive: boolean = false;
  private readonly refreshAction: () => void = (): void => { this.refreshBook(); };
  private detailVisible: boolean = false;
  private holdingHand: ReaderHoldingHandService = new ReaderHoldingHandService();
  @Local holdingHandLeft: boolean = false;
  @Local playerState: PlayerState = AppStorageV2.connect(PlayerState, PLAYER_STATE_KEY, () => new PlayerState())!;
  @Local playerTransition: PlayerDragState = PlayerDragTransition.getInstance().state;
  private openingPrimaryAction: boolean = false;
  @Local lastHistory: PlayHistoryItem | null = null;
  @Local textReadingProgress: TextReadingPosition | null = null;
  @Local introExpanded: boolean = false;
  @Computed
  get displayIntro(): string {
    return LocalRuleMetadataText.intro(this.book?.intro ?? '');
  }
  @Computed
  get displayUpdateTime(): string {
    return LocalRuleMetadataText.intro(this.book?.updateTime ?? '').trim();
  }
  @Local debugInfo: string = '';
  @Local downloadTick: number = 0;
  @Local viewportWidth: number = WindowUtils.getWindowWidthVp();
  @Local viewportHeight: number = WindowUtils.getWindowHeightVp();
  /** 章节目录弹层；详情页只保留入口，目录本体与播放/阅读页共用 ChapterSheet。 */
  @Local showChapterSheet: boolean = false;
  /** 换源弹层。 */
  @Local showSourceSheet: boolean = false;
  @Local showGroupSheet: boolean = false;
  @Local savingGroup: boolean = false;
  /** 书源名独立展示在简介下方。 */
  @Local sourceName: string = '';
  /** 弹层刚被关闭的时刻，用于返回键兜底（见 handleBack）。 */
  private sheetDismissedAt: number = 0;
  private static readonly SHEET_BACK_GUARD_MS: number = 600;
  private viewportUpdateTimerId: number = -1;
  private readingProgressHandler = (): void => {
    const book = this.book;
    if (!this.detailActive || !book || (book.contentType !== 'text' && book.contentType !== 'comic')) return;
    this.loadTextReadingProgress(book.id).catch((error: Error): void => {
      hilog.warn(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'reading progress refresh failed: %{public}s', error.message);
    });
  };
  private downloadHandler = (evt: emitter.EventData): void => {
    const data = evt.data as DownloadUpdatePayload;
    if (!data || data.bookId !== this.bookId) return;
    this.downloadTick = this.downloadTick + 1;
  };

  aboutToAppear(): void {
    this.detailActive = true;
    this.holdingHand.onChange = (left: boolean): void => { this.updateHoldingHand(left); };
    hilog.info(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, '====== BookDetailPage aboutToAppear START, bookId=%{public}s ======', this.bookId);
    // 命中 SearchCache 时同步可拿到 book,首屏立刻有内容;
    // 首帧先展示缓存内容，再推迟数据加载到转场后。
    this.primeBookFromCache();
    this.downloadTick = this.downloadTick + 1;
    emitter.on(EVT_DOWNLOAD_UPDATED, this.downloadHandler);
    emitter.on(EVT_TEXT_READING_PROGRESS_CHANGED, this.readingProgressHandler);
    DetailBackInterceptor.set((): boolean => this.handleBack());
    // 顶栏按钮画在 HDS 标题栏里（Index.ets 渲染），这里把动作和初始态挂上去。
    const titleBarState = DetailTitleBarState.get();
    titleBarState.onRefresh = this.refreshAction;
    titleBarState.onSwitchSource = (): void => { this.showSourceSheet = true; };
    titleBarState.onGroup = (): void => { this.showGroupSheet = true; };
    titleBarState.onHistory = (): void => { this.openSessionHistory(); };
    this.syncTitleBarRefresh();
    titleBarState.horizontalPadding = this.horizontalPadding();
    titleBarState.onChanged();
    this.finishEntering();
  }

  @Monitor('generalSettings.adaptiveHandedness')
  private syncHoldingHand(): void {
    this.holdingHand.setVisible(this.detailActive && this.detailVisible && this.generalSettings.adaptiveHandedness);
    if (!this.generalSettings.adaptiveHandedness) this.updateHoldingHand(false);
  }

  private updateHoldingHand(left: boolean): void {
    if (this.holdingHandLeft === left) return;
    if (!this.detailActive || !this.detailVisible) {
      this.holdingHandLeft = left;
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.4, 1) }, (): void => {
      this.holdingHandLeft = left;
    });
  }

  @Monitor('refreshing', 'resolvingBook', 'loadingDetail', 'loadingToc', 'deferEntry', 'book', 'loadFailed',
    'generalSettings.historyEnabled')
  private syncTitleBarRefresh(): void {
    if (!this.detailActive) return;
    const titleBarState = DetailTitleBarState.get();
    titleBarState.toolsVisible = this.book !== null && !this.loadingDetail && !this.loadFailed;
    titleBarState.historyLabel = this.generalSettings.historyEnabled ?
      (this.isReadingBook() ? $r('app.string.book_detail_action_read_record') :
        $r('app.string.book_detail_action_listen_record')) : null;
    titleBarState.refreshing = this.refreshing;
    titleBarState.refreshBusy = this.refreshing || this.resolvingBook || this.loadingDetail ||
      this.loadingToc || this.deferEntry || this.book === null;
    titleBarState.onChanged();
  }

  /**
   * 弹层打开时优先关弹层；否则放行给 Navigation 退页。
   *
   * 注意 bindSheet 自己也会处理返回键：按下返回时它先把弹层关掉（onDisappear 里
   * showXxxSheet 已经变成 false），同一个返回事件随后才轮到 NavDestination。
   * 此时如果只看 showXxxSheet，会判定成「没有弹层」而把整页也退掉。
   * 所以额外记录「弹层刚刚关闭」的时间窗，在这个窗口内一律消费掉返回事件。
   */
  private handleBack(): boolean {
    if (this.savingGroup) return true;
    if (this.showGroupSheet) { this.showGroupSheet = false; return true; }
    if (Date.now() - this.sheetDismissedAt < 32) { this.sheetDismissedAt = 0; return true; }
    if (this.showChapterSheet) {
      this.showChapterSheet = false;
      return true;
    }
    if (this.showSourceSheet) {
      this.showSourceSheet = false;
      return true;
    }
    return false;
  }

  @Monitor('deferEntry')
  private finishEntering(): void {
    if (!this.detailActive || this.deferEntry || this.entryStarted) return;
    this.entryStarted = true;
    // 先提交封面交接和导航结束，再分帧恢复背景与五个独立材质，避免集中在结束帧。
    this.restoreEntryMaterials();
  }

  private restoreEntryMaterials(): void {
    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
      if (!this.detailActive || this.deferEntry) return;
      this.entryMaterialStage++;
      if (this.entryMaterialStage === 1) this.loadBook();
      if (this.entryMaterialStage === 2 && !this.coverExpansion) {
        this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseInOut }, (): void => {
          this.ambientOpacity = 1;
        });
      }
      if (this.entryMaterialStage < 2) this.restoreEntryMaterials();
    }));
  }

  /** 同步从 SearchCache 取 book,让首帧有内容,后续重活推迟 */
  private primeBookFromCache(): void {
    hilog.info(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'primeBookFromCache: START');
    const cached = SearchCache.get(this.bookId) ?? this.cardBook;
    if (cached) {
      hilog.info(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'primeBookFromCache: found cached book, title=%{public}s, cover=%{public}s',
        cached.title, cached.cover.substring(0, 60));
      this.book = cached;
      // 先展示已有资料，章节加载仅影响目录区域。
      this.loadingDetail = false;
      // 音频搜索结果只有基础信息时，首帧直接展示目录骨架，避免先闪出”暂无章节信息”。
      this.loadingToc = (cached.contentType === 'text' || cached.contentType === 'comic') ? cached.chapters.length === 0 : this.needsAudioTocLoad(cached);
    } else {
      hilog.warn(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'primeBookFromCache: NO cached book found in SearchCache');
    }
  }

  private needsAudioTocLoad(book: Book): boolean {
    const tocIncomplete = book.tocComplete === false || book.chapters.length === 0 ||
      (book.chapters.length === 1 && book.chapterCount > 1);
    return book.contentType !== 'text' && book.contentType !== 'comic' && tocIncomplete &&
      book.bookUrl.length > 0 && book.sourceUrl.length > 0;
  }

  aboutToDisappear(): void {
    this.detailActive = false;
    this.detailVisible = false;
    this.holdingHand.setVisible(false);
    this.tocGeneration++;
    this.cancelViewportUpdateTimer();
    emitter.off(EVT_DOWNLOAD_UPDATED, this.downloadHandler);
    emitter.off(EVT_TEXT_READING_PROGRESS_CHANGED, this.readingProgressHandler);
    const titleBarState = DetailTitleBarState.get();
    // 同级替换时，顶栏动作可能已交给新详情页。
    if (titleBarState.onRefresh !== this.refreshAction) return;
    DetailBackInterceptor.set(null);
    titleBarState.onRefresh = (): void => {};
    titleBarState.onSwitchSource = (): void => {};
    titleBarState.onGroup = (): void => {};
    titleBarState.onHistory = (): void => {};
    titleBarState.toolsVisible = false;
    titleBarState.historyLabel = null;
    titleBarState.refreshing = false;
    titleBarState.refreshBusy = true;
    titleBarState.horizontalPadding = 16;
    titleBarState.onChanged();
  }

  private cancelViewportUpdateTimer(): void {
    if (this.viewportUpdateTimerId !== -1) {
      clearTimeout(this.viewportUpdateTimerId);
      this.viewportUpdateTimerId = -1;
    }
  }

  private handleViewportSizeChange(newValue: SizeOptions): void {
    if (typeof newValue.width !== 'number' || typeof newValue.height !== 'number') return;
    const width: number = newValue.width;
    const height: number = newValue.height;
    if (Math.abs(width - this.viewportWidth) < 1 && Math.abs(height - this.viewportHeight) < 1) return;
    this.cancelViewportUpdateTimer();
    this.viewportUpdateTimerId = setTimeout(() => {
      this.viewportUpdateTimerId = -1;
      this.viewportWidth = width;
      this.viewportHeight = height;
      if (this.inlineCatalog()) this.showChapterSheet = false;
      // 标题栏里的按钮也要跟着断点改左右边距。
      const titleBarState = DetailTitleBarState.get();
      titleBarState.horizontalPadding = AdaptiveLayout.horizontalPadding(width, height);
      titleBarState.onChanged();
    }, 0);
  }

  private inlineCatalog(): boolean {
    return this.viewportWidth >= AdaptiveLayout.MEDIUM_WIDTH;
  }

  private desktopLayout(): boolean {
    return this.viewportWidth >= AdaptiveLayout.LARGE_WIDTH;
  }

  private catalogWidth(): number {
    return this.desktopLayout() ? Math.min(460, this.viewportWidth * 0.33) : this.viewportWidth * 0.46;
  }

  private controlsWidth(): number {
    return Math.max(196, Math.min(268, this.viewportWidth * 0.21));
  }

  private horizontalPadding(): number {
    return AdaptiveLayout.horizontalPadding(this.viewportWidth, this.viewportHeight);
  }

  private detailHeroHeight(): number {
    return AdaptiveLayout.detailHeroHeight(this.viewportWidth, this.viewportHeight);
  }

  private detailCoverWidth(): number {
    return this.desktopLayout() ? this.controlsWidth() :
      Math.min(124, this.viewportWidth * (this.inlineCatalog() ? 0.15 : 0.31));
  }

  private displayCategories(): string[] {
    return BookMetadataPolicy.categories(LocalRuleMetadataText.intro(this.book?.category ?? ''));
  }

  private displayStatus(): ResourceStr {
    if (this.book?.completed === undefined) return '';
    return this.book.completed ? $r('app.string.shelf_status_completed') : $r('app.string.shelf_status_ongoing');
  }

  private async loadBook(): Promise<void> {
    this.resolvingBook = true;
    this.loadingDetail = this.book === null;
    this.loadFailed = false;
    try {
      await this.loadBookData();
    } catch (e) {
      this.loadFailed = true;
      this.debugInfo = e instanceof Error ? e.message : String(e);
      hilog.error(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG,
        'detail load failed, id=%{public}s error=%{public}s', this.bookId, this.debugInfo);
    } finally {
      this.loadingDetail = false;
      this.resolvingBook = false;
    }
  }

  private async loadBookData(): Promise<void> {
    const b = await this.findBookById(this.bookId);
    if (!this.detailActive) return;
    if (!b) {
      this.loadFailed = true;
      hilog.error(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG,
        'book lookup missed, id=%{public}s cacheSize=%{public}d', this.bookId, SearchCache.size());
      return;
    }
    if (b) {
      if (b.id.startsWith('import_') && b.chapters.length === 0) {
        b.chapters = await DataService.getChaptersForBook(b.id);
      }
      await PreferenceService.applyTocOrder(b);
      if (await BookSourcePromptService.needsSwitch(b)) {
        if (!this.detailActive) return;
        this.book = this.copyBookForRender(b);
        this.isFavorite = await PreferenceService.isFavorite(b.id);
        this.loadingDetail = false;
        this.loadingToc = false;
        this.tocFailed = true;
        this.debugInfo = AppLocale.text($r('app.string.book_source_switch_required_message'), b.title);
        if (this.detailActive && await BookSourcePromptService.confirmSwitch(this.getUIContext(), b) && this.detailActive) {
          this.showSourceSheet = true;
        }
        return;
      }
      if ((b.contentType === 'text' || b.contentType === 'comic')) {
        this.book = this.copyBookForRender(b);
        this.loadingDetail = false;
        await this.loadTextBook(b);
        return;
      }
      if (!this.needsAudioTocLoad(b) && !(await BookSourceService.isAudioTocCurrent(b))) {
        b.tocComplete = false;
        b.variables = {};
      }
      // 独立 KV 为权威:贴回跳过头尾,详情页起播也带上正确 skip(否则会用无 skip 对象喂 AudioService)
      await PreferenceService.applySkipConfig(b);
      if (!this.detailActive) return;
      // 先快速渲染基础信息
      // 本地目录恢复会修改缓存对象；V2 需要新引用才能刷新依赖 chapters 的分支。
      this.book = this.copyBookForRender(b);
      DownloadService.getInstance().hydrateBookDurations(b.id).catch((_e: Error): void => {});
      this.isFavorite = await PreferenceService.isFavorite(b.id);
      this.resolveSourceName(b.sourceUrl);
      const needsToc = this.needsAudioTocLoad(b);
      if (!needsToc) {
        this.loadingToc = false;
        this.refreshMetadata(b, this.tocGeneration);
      }
      this.prepareAudioStart(b, needsToc);
    }
  }

  private async prepareAudioStart(book: Book, needsToc: boolean): Promise<void> {
    await Promise.all([this.loadHistory(book.id), needsToc ? this.loadTocFromSource(book) : Promise.resolve()]);
    const current = this.book;
    if (!this.detailActive || !current || current.id !== book.id || this.tocFailed || !current.sourceUrl) return;
    const index = this.currentChapterIndex();
    const target = index >= 0 ? current.chapters[index] : PreferenceService.chapterAtDisplayIndex(current, 0);
    if (target && target.source.type === 'url' && !DownloadService.getInstance().getDownloadedFilePath(current.id, target)) {
      ChapterCacheService.getInstance().preloadAudioAddress(current, target);
    }
  }

  private async refreshMetadata(book: Book, generation: number): Promise<void> {
    try {
      const loaded = await BookSourceService.loadBookMetadata(book);
      if (!loaded || !this.isCurrentRefresh(generation, book)) return;
      SearchCache.put(loaded);
      this.book = this.copyBookForRender(loaded);
      await DataService.upsertCachedBook(loaded);
    } catch (error) {
      hilog.warn(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'metadata refresh failed: %{public}s', String(error));
    }
  }

  private async loadTextBook(book: Book): Promise<void> {
    const startedAt = Date.now();
    const generation = ++this.tocGeneration;
    this.loadingToc = book.tocComplete === false || book.chapters.length === 0;
    this.tocFailed = false;
    try {
      this.isFavorite = await PreferenceService.isFavorite(book.id);
      await this.loadTextReadingProgress(book.id);
      const sourceBook = !this.loadingToc ? book : await BookSourceService.loadTextBook(book,
        (partial: Book): void => {
          if (!this.detailActive || generation !== this.tocGeneration) return;
          const display = this.copyBookForRender(partial);
          if (book.chapters.length > display.chapters.length) display.chapters = book.chapters.slice();
          this.book = display;
        });
      if (!this.detailActive || generation !== this.tocGeneration) return;
      const loaded = this.copyBookForRender(sourceBook);
      this.book = loaded;
      SearchCache.put(loaded);
      this.isFavorite = await PreferenceService.isFavorite(loaded.id);
      if (this.isFavorite) await DataService.upsertCachedBook(loaded);
      if (!this.loadingToc) this.refreshMetadata(loaded, generation);
      await this.loadTextReadingProgress(loaded.id);
      this.resolveSourceName(loaded.sourceUrl);
      hilog.info(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG,
        'text detail ready, id=%{public}s chapters=%{public}d elapsedMs=%{public}d',
        loaded.id, loaded.chapters.length, Date.now() - startedAt);
    } catch (e) {
      if (!this.detailActive || generation !== this.tocGeneration) return;
      this.tocFailed = true;
      if (book.chapters.length > 0) {
        this.book = this.copyBookForRender(book);
        SearchCache.put(book);
      }
      this.debugInfo = e instanceof Error ? e.message : String(e);
      hilog.error(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG,
        'text detail failed, id=%{public}s elapsedMs=%{public}d error=%{public}s',
        book.id, Date.now() - startedAt, this.debugInfo);
    } finally {
      if (this.detailActive && generation === this.tocGeneration) this.loadingToc = false;
    }
  }

  /** 手动刷新直接调用书源详情和完整目录；现有内容保持可读，成功后整体替换。 */
  private async refreshBook(): Promise<void> {
    const current = this.book;
    if (!this.detailActive || !current || this.refreshing || this.resolvingBook ||
      this.loadingDetail || this.loadingToc || this.deferEntry) return;
    const fallback = this.copyBookForRender(current);
    const generation = ++this.tocGeneration;
    this.refreshing = true;
    try {
      let result: Book;
      if (fallback.id.startsWith('import_')) {
        const context = this.getUIContext().getHostContext();
        if (!context) throw new Error('Detail context unavailable');
        const stored = await DataService.getBookById(context, fallback.id);
        if (!stored) throw new Error('Imported book unavailable');
        result = this.copyBookForRender(stored);
        result.chapters = await DataService.getChaptersForBook(fallback.id);
        result.tocComplete = true;
      } else {
        result = await BookSourceService.refreshCatalog(this.copyBookForRender(fallback));
      }
      if (result.chapters.length === 0 || result.tocComplete === false) {
        throw new Error('Refreshed catalog is empty or incomplete');
      }
      if (!this.isCurrentRefresh(generation, fallback)) return;
      const loaded = this.copyBookForRender(result);
      loaded.chapterCount = loaded.chapters.length;
      await PreferenceService.applyTocOrder(loaded);
      if (loaded.contentType !== 'text' && loaded.contentType !== 'comic') {
        await PreferenceService.applySkipConfig(loaded);
      }
      BookPresentation.apply(loaded);
      if (!this.isCurrentRefresh(generation, fallback)) return;
      await DataService.upsertCachedBook(loaded);
      if (!this.isCurrentRefresh(generation, fallback)) return;
      SearchCache.put(loaded);
      this.book = loaded;
      this.loadFailed = false;
      this.tocFailed = false;
      this.debugInfo = '';
      this.resolveSourceName(loaded.sourceUrl);
      this.showToast($r('app.string.book_detail_refresh_success'));
    } catch (error) {
      if (!this.isCurrentRefresh(generation, fallback)) return;
      SearchCache.put(fallback);
      this.debugInfo = error instanceof Error ? error.message : String(error);
      hilog.warn(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'detail refresh failed: %{public}s', this.debugInfo);
      this.showToast($r('app.string.book_detail_refresh_failed'));
    } finally {
      this.refreshing = false;
    }
  }

  private isCurrentRefresh(generation: number, book: Book): boolean {
    return this.detailActive && generation === this.tocGeneration && this.bookId === book.id &&
      this.book?.id === book.id && this.book?.sourceUrl === book.sourceUrl;
  }

  private copyBookForRender(book: Book): Book {
    const value: Book = {
      id: book.id,
      contentType: book.contentType,
      title: book.title,
      author: book.author,
      narrator: book.narrator,
      cover: book.cover,
      coverFromDetail: book.coverFromDetail,
      coverFallback: book.coverFallback,
      category: book.category,
      intro: book.intro,
      wordCount: book.wordCount,
      latestChapterTitle: book.latestChapterTitle,
      updateTime: book.updateTime,
      totalDuration: book.totalDuration,
      chapterCount: book.chapterCount,
      rating: book.rating,
      tags: book.tags.slice(),
      chapters: book.chapters.slice(),
      tocComplete: book.tocComplete,
      bookUrl: book.bookUrl,
      sourceUrl: book.sourceUrl,
      variables: book.variables,
      skipIntro: book.skipIntro,
      skipOutro: book.skipOutro,
      chaptersDescending: book.chaptersDescending,
      completed: book.completed
    };
    return value;
  }

  private retryLoadBook(): void {
    this.loadBook();
  }

  private async loadTextReadingProgress(bookId: string): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const position = await TextReadingProgressService.get(context, bookId);
    if (this.detailActive && this.book?.id === bookId) this.textReadingProgress = position;
  }

  /** 从 Preferences 加载本书的播放历史。 */
  private async loadHistory(bookId: string): Promise<void> {
    const history = await PreferenceService.getHistory();
    const item = history.find((h) => h.bookId === bookId);
    if (item) this.lastHistory = item;
  }

  /** 解析书源展示名；失败时静默降级为不显示。 */
  private resolveSourceName(sourceUrl: string): void {
    if (sourceUrl.length === 0) return;
    SourceDataService.getSourceByUrl(sourceUrl)
      .then((source): void => {
        if (!this.detailActive || !source) return;
        if (source.bookSourceUrl !== this.book?.sourceUrl) return;
        this.sourceName = source.bookSourceName ?? '';
      })
      .catch((): void => {});
  }

  private async findBookById(id: string): Promise<Book | null> {
    const cached = SearchCache.get(id);
    if (cached && (BookSourceService.pendingAudioBook(id) !== undefined ||
      BookSourceService.pendingTextBook(id) !== undefined)) return cached;
    if (cached && cached.chapters.length > 0 && !this.needsAudioTocLoad(cached)) return cached;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (cached) {
      // 保留详情封面优先级，再恢复目录；本地读失败仍能在线加载。
      const stored = await DataService.getBookById(ctx, id).catch((): undefined => undefined);
      if (stored) SearchCache.restoreMetadata(cached, stored);
      if (stored && stored.chapters.length > 0 && (stored.tocComplete !== false || cached.chapters.length === 0)) {
        cached.chapters = stored.chapters;
        cached.tocComplete = stored.tocComplete;
        cached.chapterCount = Math.max(cached.chapterCount, stored.chapterCount, stored.chapters.length);
        const restoredVariables: Record<string, string> = {};
        if (stored.variables !== undefined) {
          for (const key of Object.keys(stored.variables)) restoredVariables[key] = stored.variables[key];
        }
        if (cached.variables !== undefined) {
          for (const key of Object.keys(cached.variables)) restoredVariables[key] = cached.variables[key];
        }
        cached.variables = restoredVariables;
      }
      return cached;
    }
    const imported = await DataService.getBookById(ctx, id);
    if (imported) return imported;
    const record = await DownloadStore.getBook(id);
    if (record) return DownloadService.getInstance().recordToBook(record);
    return null;
  }

  private async loadTocFromSource(book: Book): Promise<void> {
    const generation = ++this.tocGeneration;
    const startedAt = Date.now();
    this.loadingToc = true;
    this.tocFailed = false;
    const fallback = this.copyBookForRender(book);
    let firstShown = false;
    try {
      await BookSourceService.loadAudioBook(book, (loaded: Book): void => {
        if (!this.detailActive || generation !== this.tocGeneration) return;
        const display = this.copyBookForRender(loaded);
        if (loaded.tocComplete === false && fallback.chapters.length > display.chapters.length) {
          display.chapters = fallback.chapters.slice();
        }
        this.book = display;
        this.loadingToc = loaded.tocComplete === false;
        if (!firstShown && loaded.chapters.length > 0) {
          firstShown = true;
          hilog.info(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG,
            'toc first visible, chapters=%{public}d elapsedMs=%{public}d',
            loaded.chapters.length, Date.now() - startedAt);
        }
      });
    } catch (error) {
      if (!this.detailActive || generation !== this.tocGeneration) return;
      this.tocFailed = true;
      if (fallback.chapters.length > 0) {
        this.book = fallback;
        SearchCache.put(fallback);
      }
      this.debugInfo = error instanceof Error ? error.message : String(error);
      hilog.warn(DETAIL_LOG_DOMAIN, DETAIL_LOG_TAG, 'toc load failed: %{public}s', this.debugInfo);
    } finally {
      if (this.detailActive && generation === this.tocGeneration) this.loadingToc = false;
    }
  }

  /**
   * 当前章节在完整章节列表中的索引。
   * 1) 正在播放本书:取播放章;
   * 2) 否则用最近播放历史定位节目。
   */
  private currentChapterIndex(): number {
    if (!this.book) return -1;
    if ((this.book.contentType === 'text' || this.book.contentType === 'comic')) {
      const position = this.textReadingProgress;
      if (!position || this.book.chapters.length === 0) return -1;
      return Math.max(0, Math.min(position.resourceIndex, this.book.chapters.length - 1));
    }
    if (this.playerState.currentBook && this.playerState.currentChapter
        && this.playerState.currentBook.id === this.bookId) {
      return DataService.resolveChapterIndex(
        this.book,
        this.playerState.currentChapter.id,
        this.playerState.currentChapter.title
      );
    }
    if (this.lastHistory) {
      return DataService.resolveChapterIndex(this.book, this.lastHistory.chapterId, this.lastHistory.chapterTitle);
    }
    return -1;
  }


  private async toggleFavorite(): Promise<void> {
    if (!this.book) return;
    if (this.bookId.startsWith('import_') && this.isFavorite) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.shelf_imported_remove_hint') });
      } catch (_e) { /* ignore */ }
      return;
    }
    // 收藏 id 还在、但本地快照已彻底丢失(书架占位卡场景):这一下应"补回快照、保留收藏",
    // 而不是把仅存的收藏 id 也 toggle 掉 —— 否则用户重搜后点心形,体感是"重新加入书架没用"。
    if (this.isFavorite && !this.bookId.startsWith('import_')) {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const snap = await DataService.getBookById(ctx, this.book.id);
      if (!snap) {
        const needToc = (this.book.tocComplete === false || !this.book.chapters || this.book.chapters.length === 0)
          && !!this.book.bookUrl && !!this.book.sourceUrl;
        if (needToc) {
          await this.loadTocFromSource(this.book);
        }
        await DataService.upsertCachedBook(SearchCache.get(this.book.id) ?? this.book);
        this.isFavorite = true;
        try {
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.shelf_readded') });
        } catch (_e) { /* ignore */ }
        return;
      }
    }
    this.isFavorite = await PreferenceService.toggleFavorite(this.book.id);
    if (this.isFavorite) {
      // 在线书:章节还没拉到就先把 toc 拉齐再写缓存,避免书架点击时拿到空 chapters
      const needToc = (this.book.tocComplete === false || !this.book.chapters || this.book.chapters.length === 0)
        && !!this.book.bookUrl && !!this.book.sourceUrl;
      if (needToc) {
        await this.loadTocFromSource(this.book);
      }
      await DataService.upsertCachedBook(SearchCache.get(this.book.id) ?? this.book);

    }
  }

  private downloadRecord(): DownloadBookRecord | null {
    if (this.downloadTick < 0) return null;
    return DownloadService.getInstance().getBookStatus(this.bookId);
  }

  private downloadProgress(): number {
    if (this.downloadTick < 0) return 0;
    return DownloadService.getInstance().getBookProgress(this.bookId).progressPercent;
  }

  private downloadStatusText(): string {
    const record = this.downloadRecord();
    if (!record || record.chapters.length === 0) return AppLocale.text($r('app.string.localized_book_detail_page_009'));
    const total = record.chapters.filter((item) => item.status !== 'deleted').length;
    if (record.status === 'completed') return AppLocale.text($r('app.string.localized_book_detail_page_001'), String(record.downloadedCount), String(total));
    if (record.status === 'downloading' || record.status === 'queued') {
      return AppLocale.text($r('app.string.localized_book_detail_page_002'), String(record.downloadedCount), String(total), String(Math.round(this.downloadProgress())))
        + `${record.failedCount > 0 ? AppLocale.text($r('app.string.localized_book_detail_page_003'), String(record.failedCount)) : ''}`;
    }
    if (record.status === 'paused') return AppLocale.text($r('app.string.localized_book_detail_page_004'), String(record.downloadedCount), String(total));
    if (record.failedCount > 0) {
      const failed = record.chapters.find((item) => item.status === 'failed');
      const reason = failed ? DownloadPolicy.failureText(failed.failureCode
        ?? DownloadPolicy.classifyFailure(failed.failureReason)) : '';
      return AppLocale.text($r('app.string.localized_book_detail_page_005'), String(record.downloadedCount), String(total), String(record.failedCount), String(reason ? ` · ${reason}` : ''));
    }
    return AppLocale.text($r('app.string.localized_book_detail_page_001'), String(record.downloadedCount), String(total));
  }

  private currentDownloadStartIndex(): number {
    const idx = this.currentChapterIndex();
    return idx >= 0 ? idx : 0;
  }

  private showToast(message: string | Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message });
    } catch (_e) {
      // ignore
    }
  }

  private async downloadWholeBook(): Promise<void> {
    if (!this.book) return;
    try {
      const queued = await DownloadService.getInstance().downloadBook(this.book);
      this.downloadTick = this.downloadTick + 1;
      this.showToast(queued > 0 ? $r('app.string.download_queued_all') : $r('app.string.download_no_new_chapters'));
    } catch (_e) {
      this.showToast($r('app.string.download_operation_failed'));
    }
  }

  private async downloadNextTwenty(): Promise<void> {
    if (!this.book) return;
    try {
      const queued = await DownloadService.getInstance()
        .downloadNextChapters(this.book, this.currentDownloadStartIndex(), 20);
      this.downloadTick = this.downloadTick + 1;
      this.showToast(queued > 0 ? $r('app.string.download_queued_next_twenty') : $r('app.string.download_next_unavailable'));
    } catch (_e) {
      this.showToast($r('app.string.download_operation_failed'));
    }
  }

  private async downloadIncremental(): Promise<void> {
    if (!this.book) return;
    try {
      const queued = await DownloadService.getInstance().downloadIncremental(this.book);
      this.downloadTick = this.downloadTick + 1;
      this.showToast(queued > 0 ? $r('app.string.download_queued_incremental') : $r('app.string.download_no_new_chapters'));
    } catch (_e) {
      this.showToast($r('app.string.download_operation_failed'));
    }
  }

  private async pauseDownload(): Promise<void> {
    try {
      await DownloadService.getInstance().pauseBook(this.bookId);
      this.downloadTick = this.downloadTick + 1;
      this.showToast($r('app.string.download_paused'));
    } catch (_e) {
      this.showToast($r('app.string.download_operation_failed'));
    }
  }

  private async resumeDownload(): Promise<void> {
    try {
      await DownloadService.getInstance().resumeBook(this.bookId);
      this.downloadTick = this.downloadTick + 1;
      this.showToast($r('app.string.download_resumed'));
    } catch (_e) {
      this.showToast($r('app.string.download_operation_failed'));
    }
  }

  private confirmDeleteBookDownload(): void {
    if (!this.book) return;
    const prompt = this.getUIContext().getPromptAction();
    prompt.showDialog({
      title: $r('app.string.download_delete_title'),
      message: $r('app.string.download_delete_message'),
      buttons: [
        { text: $r('app.string.common_cancel'), color: '#8F8F8F' },
        { text: $r('app.string.download_delete_confirm'), color: '#FF4444' }
      ]
    }).then((result) => {
      if (result.index === 1) {
        DownloadService.getInstance().deleteBookDownload(this.bookId).then(() => {
          this.downloadTick = this.downloadTick + 1;
          this.showToast($r('app.string.download_deleted'));
        }).catch(() => this.showToast($r('app.string.download_operation_failed')));
      }
    }).catch(() => this.showToast($r('app.string.download_operation_failed')));
  }

  private async openPrimaryAction(chapter?: Chapter): Promise<void> {
    if (!this.book || this.openingPrimaryAction || this.playerTransition.active) return;
    this.openingPrimaryAction = true;
    try {
      if (this.book.contentType === 'text' || this.book.contentType === 'comic') {
        this.openTextReader(chapter);
      } else {
        await this.startPlay(chapter);
      }
    } catch (_error) {
      if (this.detailActive && this.detailVisible) this.showToast($r('app.string.book_detail_load_failed'));
    } finally {
      this.openingPrimaryAction = false;
    }
  }

  private openTextReader(chapter?: Chapter): void {
    if (!this.book) return;
    if (this.book.contentType === 'comic') {
      SearchCache.put(this.book);
      const index = chapter ? DataService.resolveChapterIndex(this.book, chapter.id, chapter.title) : -1;
      this.navStack.pushPathByName('comicReader', TextReaderRouteParams.of(this.book.id, index));
      return;
    }
    const loadingBook = SearchCache.get(this.bookId);
    if (loadingBook && BookSourceService.pendingTextBook(this.bookId) !== undefined) this.book = loadingBook;
    let resourceIndex = -1;
    if (chapter) {
      resourceIndex = DataService.resolveChapterIndex(this.book, chapter.id, chapter.title);
    }
    SearchCache.put(this.book);
    // 阅读页已在栈内（从阅读页进详情）：返回原阅读页，选中章节时再跳章，避免重开丢失进度。
    const names = this.navStack.getAllPathName();
    for (let index = names.length - 2; index >= 0; index--) {
      if (names[index] !== 'reader') continue;
      // getParamByIndex 返回 unknown：按栈内 reader 路由参数断言后再校验类型与书目
      const param = this.navStack.getParamByIndex(index) as TextReaderRouteParams | undefined;
      if (param instanceof TextReaderRouteParams && param.bookId === this.book.id) {
        this.navStack.popToIndex(index);
        if (resourceIndex >= 0) {
          const event = new ReaderJumpChapterEvent();
          event.bookId = this.book.id;
          event.resourceIndex = resourceIndex;
          emitter.emit(EVT_READER_JUMP_CHAPTER, { data: event });
        }
        return;
      }
    }
    const params = TextReaderRouteParams.of(this.book.id, resourceIndex);
    this.navStack.pushPathByName('reader', params);
  }

  private async startPlay(chapter?: Chapter): Promise<void> {
    if (!this.book || this.playerTransition.active) return;
    // 播放页复用后台任务持有的目录。
    const loadingBook = SearchCache.get(this.bookId);
    if (loadingBook && BookSourceService.pendingAudioBook(this.bookId) !== undefined) this.book = loadingBook;
    SearchCache.put(this.book);
    await this.cleanStackBeforePushPlayer();
    const paths: string[] = this.navStack.getAllPathName();
    if (!this.detailActive || paths[paths.length - 1] !== 'detail') return;
    const transition = PlayerDragTransition.getInstance();
    const origin = transition.captureCover(this.getUIContext(),
      OneShotTransitionIds.detailCover(this.bookId), PHYSICAL_BOOK_COVER_RADIUS);
    if (origin !== undefined) transition.beginTap(origin, 'detail');
    this.navStack.pushPathByName('player', new PlayerStartParams(this.bookId, chapter?.id ?? ''));
  }

  /** 只移除被详情盖住的旧播放器，保留当前详情作为转场起点和返回目标。 */
  private async cleanStackBeforePushPlayer(): Promise<void> {
    if (!this.navStack.getAllPathName().includes('player')) return;
    this.navStack.removeByName('player');
    // 旧页销毁会注销播放页的全局回调，完成后再创建新页，避免清掉新页的回调。
    await new Promise<void>((resolve): void => {
      this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => resolve()));
      }));
    });
  }

  // ==================== 沉浸光感背景 ====================

  /** 氛围层总高度：铺满视口，首帧尚未拿到尺寸时用兜底值。 */
  private ambientHeight(): number {
    return this.viewportHeight > 0 ? this.viewportHeight : 800;
  }

  /** 封面主色层：低分辨率放大 + 模糊，渲染成本与首页海报背景同级。 */
  @Builder
  buildAmbientCover() {
    if (this.book!.cover && this.book!.cover.startsWith('http')) {
      CoverImage({ url: this.book!.cover, imgWidth: '100%',
        imgHeight: this.detailHeroHeight() / 2, useFixedHeight: true,
        radius: 0, themedDecoration: false,
        showPlaceholder: !this.coverExpansion, eagerLoad: this.coverExpansion })
        .width('100%').height(this.detailHeroHeight() / 2)
        .blur(55 / 4)
    } else if (this.book!.cover && this.book!.cover.startsWith('file://')) {
      Image(this.book!.cover)
        .width('100%').height(this.detailHeroHeight() / 2)
        .objectFit(ImageFit.Cover)
        .sourceSize({ width: 100, height: 140 })
        .blur(55 / 4)
    } else if (this.book!.cover && this.book!.cover.startsWith('/')) {
      Image('file://' + this.book!.cover)
        .width('100%').height(this.detailHeroHeight() / 2)
        .objectFit(ImageFit.Cover)
        .sourceSize({ width: 100, height: 140 })
        .blur(55 / 4)
    } else if (this.book!.cover) {
      Image($rawfile(this.book!.cover))
        .width('100%').height(this.detailHeroHeight() / 2)
        .objectFit(ImageFit.Cover)
        .sourceSize({ width: 100, height: 140 })
        .blur(55 / 4)
    }
  }

  /**
   * 固定氛围背景：封面主色 + 主题遮罩。
   * 遮罩首尾都用同主题不透明色插值，避免 Color.Transparent 被当作透明黑而产生灰黑横带。
   */
  @Builder
  buildAmbientBackdrop() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.buildAmbientCover()
      }
      .width('25%')
      .height(this.detailHeroHeight() / 2)
      .renderGroup(true)
      .scale({ x: 4, y: 4, centerX: 0, centerY: 0 })
      .opacity(AppTheme.ShowCoverBackdrop ? 0.36 : 0)

      Column()
        .width('100%')
        .height(this.ambientHeight())
        .linearGradient({
          angle: 180,
          colors: [
            [AppTheme.DetailTop, 0.0],
            [AppTheme.DetailMid, 0.38],
            [AppTheme.DetailBottom, 0.62],
            [AppTheme.Background, 0.86],
            [AppTheme.Background, 1.0]
          ]
        })
    }
    .width('100%')
    .height(this.ambientHeight())
    .clip(true)
    .opacity(this.coverExpansion ? 1 : this.ambientOpacity)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }

  // ==================== 封面 + 书名 ====================

  private heroSubtitle(): string {
    return (this.book?.author ?? '').trim() || (this.book?.narrator ?? '').trim();
  }

  @Builder
  private recordCoverOverlay() {
    if (this.recordEntryCover !== undefined && !this.recordCoverReady && this.book?.cover.startsWith('http')) {
      Image(this.recordEntryCover).syncLoad(true).width('100%').height('100%')
        .objectFit(ImageFit.Fill).hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  private buildCover() {
    PhysicalBookCover({ url: this.book!.cover, title: this.book!.title, author: this.book!.author,
      localPlaceholder: this.book!.id.startsWith('import_'), imgWidth: this.detailCoverWidth(),
      eagerLoad: this.coverExpansion,
      onImageReady: (): void => { this.recordCoverReady = true; } })
      .overlay(this.recordCoverOverlay(), { align: Alignment.Center })
      .id(OneShotTransitionIds.detailCover(this.bookId))
      .opacity(this.transitionCoverHidden || (this.playerTransition.active &&
        this.playerTransition.sourceNodeId === OneShotTransitionIds.detailCover(this.bookId)) ? 0 : 1)
  }

  @Builder
  private buildIdentity() {
    Column({ space: 7 }) {
      Text(this.book!.title)
        .fontSize(this.desktopLayout() ? 30 : 23)
        .fontColor(AppTheme.TextPrimary)
        .fontWeight(FontWeight.Bold)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (this.heroSubtitle().length > 0) {
        Text(this.heroSubtitle())
          .fontSize(15)
          .fontColor(AppTheme.TextSecondary)
      }
      this.buildStatsRow()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.heroReveal)
    .translate({ x: this.identityShiftX, y: this.identityShiftY + 12 * (1 - this.heroReveal) })
  }

  @Builder
  private buildHero() {
    Row({ space: 16 }) {
      this.buildCover()
      Column() {
        this.buildIdentity()
      }.layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  private displayRating(): number {
    return BookMetadataPolicy.rating(this.book?.rating, this.book?.category ?? '');
  }

  /** 无评分不显示胶囊，不用「暂无」或 0.0 分占位。 */
  private scoreText(): ResourceStr {
    const rating = this.displayRating();
    if (rating <= 0) return '';
    return $r('app.string.book_detail_score', rating.toFixed(1));
  }

  /** 更新时间只保留日期段，避免被时间戳撑爆。 */
  private displayUpdateShort(): string {
    const value = BookMetadataPolicy.text(this.displayUpdateTime);
    if (value.length === 0) return '';
    const datePart = value.split(' ')[0].split('T')[0];
    return datePart.length > 0 ? datePart : value;
  }

  /** 集数和章节数统一归入目录。 */
  private displayScale(): string {
    const wordCount = BookMetadataPolicy.text(this.book?.wordCount);
    if (wordCount.length > 0) return wordCount;
    const total = this.book?.totalDuration ?? 0;
    return total > 0 ? this.formatTotalDuration(total) : '';
  }

  private formatTotalDuration(seconds: number): string {
    const hours = Math.floor(seconds / 3600);
    if (hours > 0) return AppLocale.text($r('app.string.localized_book_detail_page_006'), String(hours));
    const minutes = Math.floor(seconds / 60);
    return AppLocale.text($r('app.string.localized_book_detail_page_007'), String(minutes > 0 ? minutes : 1));
  }

  @Builder
  private buildStatsRow() {
    if (this.displayRating() > 0 || this.book?.completed !== undefined || this.displayScale().length > 0) {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(4), cross: LengthMetrics.vp(4) } }) {
        if (this.displayRating() > 0) {
          ImmersiveSummaryTag({ compact: true, compactIcon: $r('sys.symbol.star_fill'), value: this.scoreText() })
        }
        if (this.book?.completed !== undefined) {
          ImmersiveSummaryTag({ compact: true, value: this.displayStatus() })
        }
        if (this.displayScale().length > 0) {
          ImmersiveSummaryTag({ compact: true, value: this.displayScale() })
        }
      }.width('100%')
    }
  }


  @Builder
  buildGroupSheet() {
    BookGroupSheet({ initialGroup: BookPresentation.get(this.bookId)?.group ?? '',
      onConfirm: async (group: string, groups: string[]): Promise<void> => {
        if (!this.book || this.savingGroup) return;
        this.savingGroup = true;
        try {
          await DataService.upsertCachedBook(this.book);
          await PreferenceService.setBookGroup([this.book.id], group, groups);
          if (!await PreferenceService.isFavorite(this.book.id)) await PreferenceService.toggleFavorite(this.book.id);
          this.isFavorite = true;
          this.showGroupSheet = false;
        } finally { this.savingGroup = false; }
      } })
  }

  private isReadingBook(): boolean {
    return this.book?.contentType === 'text' || this.book?.contentType === 'comic';
  }

  /** 保留书源已有编号，仅为无编号标题补充目录序号。 */
  private formatChapterLabel(index: number, rawTitle: string): string {
    const title = rawTitle.trim();
    const numbered = /^[【\[（(]?\s*(?:第\s*[0-9０-９零〇一二两三四五六七八九十百千万]+\s*[章集回节節話话期]|[0-9０-９]+\s*[章集回节節話话期]|[0-9０-９]+(?:\s|[、.．:：_\-]|$))/;
    if (numbered.test(title) || /第\s*[0-9０-９零〇一二两三四五六七八九十百千万]+\s*[章集回节節話话期]/.test(title)) return title;
    const unit = (this.book?.contentType === 'text' || this.book?.contentType === 'comic') ? AppLocale.text($r('app.string.player_sleep_chapter_unit')) : AppLocale.text($r('app.string.localized_chapter_sheet_003'));
    const prefix = AppLocale.text($r('app.string.localized_book_detail_page_008'), String(index + 1), String(unit));
    return title.length > 0 ? `${prefix} ${title}` : prefix;
  }

  private chapterLabel(index: number): string {
    if (!this.book || index < 0) return '';
    const chapters = this.book.chapters;
    if (index >= chapters.length) return '';
    return this.formatChapterLabel(index, chapters[index].title);
  }

  /** 历史章节标题，供进度行与换源定位使用。 */
  private historyChapterTitle(): string {
    if (!this.book) return '';
    if ((this.book.contentType === 'text' || this.book.contentType === 'comic')) {
      return this.textReadingProgress?.chapterTitle ?? '';
    }
    if (!this.lastHistory) return '';
    const idx = DataService.resolveChapterIndex(this.book, this.lastHistory.chapterId, this.lastHistory.chapterTitle);
    return idx >= 0 ? this.book.chapters[idx].title : (this.lastHistory.chapterTitle ?? '');
  }

  private latestChapterLabel(): string {
    const latest = (this.book?.latestChapterTitle ?? '').trim();
    if (latest.length > 0) return latest;
    const chapters = this.book?.chapters ?? [];
    if (chapters.length === 0) return '';
    const last = chapters[chapters.length - 1];
    return this.chapterLabel(chapters.length - 1) || last.title;
  }

  private countLine(): ResourceStr {
    if (!this.book) return '';
    const total = Math.max(this.book.chapterCount, this.book.chapters.length);
    if (total <= 0) return '';
    return this.isReadingBook() ? $r('app.string.book_detail_total_text', total) :
      $r('app.string.book_detail_total_audio', total);
  }

  private updateLabel(): string {
    const date = this.displayUpdateShort();
    return date ? AppLocale.text($r('app.string.book_detail_updated_on'), date) : '';
  }

  @Builder
  private buildCatalogEntry() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text($r('app.string.book_detail_action_chapters'))
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
        Blank()
        Text(this.countLine()).fontSize(13).fontColor(AppTheme.TextSecondary)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary])
      }.width('100%')
      if (this.latestChapterLabel().length > 0 || this.displayUpdateShort().length > 0) {
        Row({ space: 10 }) {
          Text(this.latestChapterLabel()).fontSize(14).fontColor(AppTheme.TextSecondary)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.displayUpdateShort().length > 0) {
            Text(this.updateLabel()).fontSize(12).fontColor(AppTheme.TextSecondary)
          }
        }.width('100%')
      }
    }
    .width('100%')
    .padding({ top: 18, bottom: 18 })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick((): void => { this.showChapterSheet = true; })
  }

  private sourceLabel(): string {
    return this.sourceName.trim() || (this.book?.tags[0] ?? '').trim();
  }

  @Computed
  get detailTags(): string[] {
    const source = this.sourceLabel();
    const tags: string[] = [];
    for (const raw of this.displayCategories().concat(this.book?.tags ?? [])) {
      const tag = raw.trim();
      if (tag.length > 0 && tag !== source && !tags.includes(tag)) tags.push(tag);
    }
    return tags;
  }

  @Builder
  private buildIntroBlock() {
    Column() {
      Text(this.isReadingBook() ? $r('app.string.book_detail_intro_heading') : $r('app.string.book_detail_album_heading'))
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
      if (this.detailTags.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.detailTags, (tag: string) => {
            Text(tag)
              .fontSize(13).fontColor(AppColor.Brand)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(8)
              .backgroundColor((AppTheme.resolve().packaged ? AppTheme.Surface : $r('sys.color.comp_background_tertiary')))
              .margin({ right: 7, top: 7 })
          }, (tag: string): string => tag)
        }.width('100%').margin({ top: 5 })
      }
      Text(this.displayIntro || AppLocale.text($r('app.string.home_book_intro_empty')))
        .fontColor(AppTheme.TextSecondary)
        .fontSize(15).lineHeight(META_INTRO_LINE_HEIGHT)
        .maxLines(this.introExpanded ? 100 : 6)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').margin({ top: 12 })
        .onClick((): void => { if (this.displayIntro.length > 60) this.introExpanded = !this.introExpanded; })
      if (this.displayIntro.length > 60) {
        Text(this.introExpanded ? $r('app.string.tts_close') : $r('app.string.localized_book_detail_page_010'))
          .fontSize(14).fontColor(AppColor.Brand).height(36)
          .onClick((): void => { this.introExpanded = !this.introExpanded; })
      }
      if (this.sourceLabel().length > 0) {
        Row({ space: 10 }) {
          Text($r('app.string.book_detail_source_heading')).fontSize(13).fontColor(AppTheme.TextSecondary)
          Text(this.sourceLabel()).fontSize(13).fontColor(AppTheme.TextPrimary).layoutWeight(1)
        }.width('100%').margin({ top: 16 })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ top: 20 })
  }


  private primaryCtaLabel(): ResourceStr {
    const index = this.currentChapterIndex();
    const title = this.book?.chapters[index]?.title.trim() || this.historyChapterTitle().trim();
    if (title.length > 0) return title;
    return this.isReadingBook() ? $r('app.string.book_detail_start_read') : $r('app.string.book_detail_start_listen');
  }

  @Builder
  private buildSaveButton() {
    ImmersiveCircleButton({
      icon: this.isFavorite ? $r('sys.symbol.bookshelf_badge_checkmark_fill') : $r('sys.symbol.bookshelf'),
      label: this.isFavorite ? $r('app.string.book_detail_action_in_shelf') : $r('app.string.book_detail_action_add_shelf'),
      diameter: DETAIL_ACTION_HEIGHT, iconSize: 20,
      iconColor: this.isFavorite ? AppColor.Brand : AppTheme.TextPrimary,
      onPress: (): void => { this.toggleFavorite(); }
    })
  }

  @Builder
  private buildControls() {
    Row({ space: 12 }) {
      if (!this.holdingHandLeft) {
        this.buildSaveButton()
      }
      ImmersiveActionButton({
        icon: this.isReadingBook() ? $r('sys.symbol.book') : $r('sys.symbol.play_fill'),
        label: this.primaryCtaLabel(), buttonHeight: DETAIL_ACTION_HEIGHT, textSize: 16,
        horizontalInset: 18, marqueeOnce: true, marqueeFadeout: !this.isReadingBook(),
        onPress: (): void => { this.openPrimaryAction(); }
      }).layoutWeight(1)
      if (this.holdingHandLeft) {
        this.buildSaveButton()
      }
    }
    .width('100%').margin({ top: 22 })
    .opacity(this.infoReveal)
    .translate({ y: this.bodyShiftY + 16 * (1 - this.infoReveal) })
  }

  @Builder
  private buildDescription() {
    Column() {
      Column() {
        Divider().color(AppTheme.Divider)
        if (!this.inlineCatalog()) {
          this.buildCatalogEntry()
          Divider().color(AppTheme.Divider)
        }
      }.width('100%').opacity(this.bodyReveal)
        .translate({ y: 18 * (1 - this.bodyReveal) })
      Column() {
        this.buildIntroBlock()
      }.width('100%').opacity(this.introReveal)
        .translate({ y: 20 * (1 - this.introReveal) })
    }
    .width('100%').margin({ top: 22 })
    .translate({ y: this.bodyShiftY })
  }

  @Builder
  private buildDetailContent() {
    Row() {
      Scroll(this.contentScroller) {
        Column() {
          if (this.desktopLayout()) {
            Row({ space: 28 }) {
              Column() {
                this.buildCover()
                this.buildControls()
              }.width(this.controlsWidth())
              Column() {
                this.buildIdentity()
                this.buildDescription()
              }.layoutWeight(1)
            }.width('100%').alignItems(VerticalAlign.Top)
          } else {
            this.buildHero()
            this.buildControls()
            this.buildDescription()
          }
        }
        .width('100%')
        .padding({ left: this.horizontalPadding(), right: this.horizontalPadding(),
          top: DETAIL_TITLE_BAR_HEIGHT + 48, bottom: WindowUtils.getBottomSafeVp() + 28 })
      }
      .height('100%').layoutWeight(1).align(Alignment.Top)
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      if (this.inlineCatalog()) {
        Divider().vertical(true).color(AppTheme.Divider).height('100%')
        Column() {
          this.buildChapterSheetContent()
        }
        .width(this.catalogWidth()).height('100%')
        .padding({ top: DETAIL_TITLE_BAR_HEIGHT + 40, bottom: WindowUtils.getBottomSafeVp() })
        .opacity(this.bodyReveal)
      }
    }.width('100%').height('100%')
  }

  /** 目录弹层当前章 id。 */
  private currentChapterId(): string {
    const index = this.currentChapterIndex();
    if (index < 0 || !this.book) return '';
    const chapters = this.book.chapters;
    return index < chapters.length ? chapters[index].id : '';
  }

  /** 目录弹层当前章进度文案（仅有声书）。 */
  private currentChapterProgressText(): string {
    if (!this.book || (this.book.contentType === 'text' || this.book.contentType === 'comic')) return '';
    if (this.playerState.currentBook?.id !== this.bookId) return '';
    if (this.playerState.durationMs <= 0) return '';
    const percent = Math.round(this.playerState.progressMs / this.playerState.durationMs * 100);
    return `${percent}%`;
  }

  @Builder
  buildChapterSheetContent() {
    ChapterSheet({
      book: this.book,
      currentId: this.currentChapterId(),
      headerTitle: this.inlineCatalog() ? $r('app.string.book_detail_action_chapters') : (this.book?.title ?? ''),
      embedded: this.inlineCatalog(),
      detailSummary: this.inlineCatalog() ? this.updateLabel() : '',
      loading: this.loadingToc || this.deferEntry,
      failed: this.tocFailed,
      currentProgressText: this.currentChapterProgressText(),
      onSelect: (chapter: Chapter): void => {
        this.showChapterSheet = false;
        this.openPrimaryAction(chapter);
      },
      onRetry: (): void => {
        const book = this.book;
        if (!book) return;
        if ((book.contentType === 'text' || book.contentType === 'comic')) this.loadTextBook(book);
        else this.loadTocFromSource(book);
      },
      onClose: (): void => { this.showChapterSheet = false; }
    })
  }

  @Builder
  buildSourceSheetContent() {
    BookSourceSwitchSheet({
      book: this.book,
      chapterTitle: this.historyChapterTitle(),
      chapterIndex: Math.max(0, this.currentChapterIndex()),
      onSelect: async (book: Book, index: number, _matched: boolean, oldFavoriteId: string, replace: boolean): Promise<void> => {
        await this.switchSource(book, index, oldFavoriteId, replace);
      }
    })
  }

  /**
   * 换源：写入缓存后原地替换详情路由。
   * 只替换路由而不复用旧组件，避免旧 bookId 的加载态/目录残留。
   */
  private async switchSource(book: Book, index: number, oldFavoriteId: string, replace: boolean): Promise<void> {
    if (!this.detailActive || !this.showSourceSheet) return;
    if (index < 0 || index >= book.chapters.length) return;
    SearchCache.put(book);
    await DataService.upsertCachedBook(book);
    if (!this.detailActive) return;
    if (oldFavoriteId) await PreferenceService.replaceFavoriteSource(oldFavoriteId, book.id, replace);
    this.showSourceSheet = false;
    this.navStack.replacePath({ name: 'detail', param: book.id }, false);
  }

  /** 收听/阅读记录：按本书过滤会话历史。 */
  private openSessionHistory(): void {
    if (!this.book) return;
    const param: Record<string, Object> = { 'bookIds': JSON.stringify([this.book.id]) as Object };
    this.navStack.pushPathByName('sessionHistory', param);
  }

  // ==================== 页面骨架 ====================

  build() {
    Stack() {
      // 底色与氛围层共用渐变进度，正文和封面保持各自的动效节奏。
      Stack({ alignContent: Alignment.TopStart }) {
        if (!AppTheme.ShowCoverBackdrop) {
          ThemeBackgroundComponent({ scene: ThemeBackgroundScene.Shelf })
        } else if (this.book !== null && (this.coverExpansion || this.entryMaterialStage >= 1)) {
          this.buildAmbientBackdrop()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.Background)
      .renderGroup(this.coverExpansion)
      .opacity(this.backgroundReveal)
      .hitTestBehavior(HitTestMode.None)
      Column() {
        if (this.loadingDetail) {
          Column({ space: AppSpace.Sm }) {
            InfinityLoadingIndicator({ indicatorSize: 40 })
            Text($r('app.string.book_detail_loading'))
              .fontSize(AppFont.Body)
              .fontColor(AppTheme.TextSecondary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loadFailed) {
          Column({ space: AppSpace.Md }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
              .fontSize(42)
              .fontColor([AppColor.Brand])
            Text($r('app.string.book_detail_load_failed'))
              .fontSize(AppFont.Body)
              .fontColor(AppTheme.TextSecondary)
            Text($r('app.string.common_retry'))
              .fontSize(AppFont.Body)
              .fontColor(AppColor.Brand)
              .height(44)
              .padding({ left: AppSpace.Lg, right: AppSpace.Lg })
              .onClick(() => this.retryLoadBook())
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.book) {
          Stack() {
            Column() {
              this.buildDetailContent()
            }
            .width('100%')
            .height('100%')
            .bindSheet($$this.showChapterSheet, this.buildChapterSheetContent(), {
              height: '90%',
              detents: ['90%', '60%', SheetSize.LARGE], preferType: SheetType.BOTTOM,
              showClose: false,
              dragBar: true,
              backgroundColor: AppMaterial.SheetBackground,
              blurStyle: AppMaterial.PlayerSheetBlur,
              systemMaterial: AppMaterial.PlayerSheet,
              onDisappear: (): void => {
                this.sheetDismissedAt = Date.now();
                this.showChapterSheet = false;
              }
            })

          }
          .width('100%')
          .height('100%')
          // 换源面板与目录面板分别绑定到独立容器。
          .bindSheet($$this.showSourceSheet, this.buildSourceSheetContent(), {
            height: '82%',
            detents: ['82%', '45%', SheetSize.LARGE], dragBar: true, preferType: SheetType.BOTTOM,
            showClose: true,
            backgroundColor: AppMaterial.SheetBackground,
            blurStyle: AppMaterial.PlayerSheetBlur,
            systemMaterial: AppMaterial.PlayerSheet,
            onDisappear: (): void => {
              this.sheetDismissedAt = Date.now();
              this.showSourceSheet = false;
            }
          })
        } else {
          Column() {
            InfinityLoadingIndicator({ indicatorSize: 40 })
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.showGroupSheet, this.buildGroupSheet(), {
      height: '65%', detents: ['65%', '45%', SheetSize.LARGE], preferType: SheetType.BOTTOM, dragBar: true, showClose: true, backgroundColor: AppMaterial.SheetBackground,
      blurStyle: AppMaterial.SheetBlur, systemMaterial: AppMaterial.Sheet,
      onWillDismiss: (action: DismissSheetAction): void => { if (!this.savingGroup) action.dismiss(); },
      onDisappear: (): void => { this.sheetDismissedAt = Date.now(); }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onVisibleAreaChange([0, 1], (visible: boolean): void => {
      this.detailVisible = visible;
      this.syncHoldingHand();
    })
    .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
      this.handleViewportSizeChange(newValue);
    })
  }
}

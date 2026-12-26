import { AppLocale } from '../utils/AppLocale';
import { openMainBookDetail } from '../utils/MainBookNavigation';
import { ReaderFloatingLyrics } from '../components/ReaderFloatingLyrics';
import { ChapterSheet } from '../components/ChapterSheet';
import { BookSourceService } from '../service/BookSourceService';
import lazy { HdsBarLayoutMode, HdsAnimationMode } from '@kit.UIDesignKit';
import { AppAppearance } from '../model/AppAppearance';
import { GeneralSettings } from '../model/GeneralSettings';
import { Book, Chapter } from '../model/Book';
import { RankingBookCard } from '../components/RankingBookCard';
import { RankingCardStore, rankingCardStore } from '../utils/RankingCardStore';
import { RankingReaderTransition } from '../utils/RankingReaderTransition';
import { RankingMatch } from '../service/ranking/BookMatchService';
import { TextReaderRouteParams, TextReadingPosition } from '../model/TextReading';
import { TextReadingProgressService } from '../service/text/TextReadingProgressService';
import { ReaderHapticService } from '../service/text/ReaderHapticService';
import { ReadingSession, SessionLocation } from '../service/ReadingSessionService';
import { TextToSpeechService } from '../service/text/TextToSpeechService';
import { TextToSpeechState } from '../model/TextToSpeechState';
import { HdsCompat } from '../utils/HdsCompat';
import { PlatformCompat } from '../utils/PlatformCompat';
import { common } from '@kit.AbilityKit';
import { AppStorageV2, FrameCallback, SymbolGlyphModifier } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, HdsBarStyle, HdsTabsBarChangeMode, HdsTabsFloatingStyle } from '@kit.UIDesignKit';
import { emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PlayerState, PLAYER_STATE_KEY } from '../model/PlayerState';
import { HomePage } from './HomePage';
import { HomeBlockSection } from '../model/BookSource';
import { FavoritePage } from './FavoritePage';
import { ReadingStatsPage } from './ReadingStatsPage';
import { ProfilePage } from './ProfilePage';
import { MiniPlayer } from '../components/MiniPlayer';
import { PlayerDragState, PlayerDragTransition } from '../utils/PlayerDragTransition';
import { AudioService } from '../service/AudioService';
import { DataService } from '../service/DataService';
import { PreferenceService } from '../service/PreferenceService';
import { PlaybackStore } from '../service/PlaybackStore';
import { WindowUtils } from '../utils/WindowUtils';
import { EVT_SWITCH_TAB } from './ImportPage';
import { WebEngineGate } from '../service/WebEngineGate';
import { AppColor, AppTheme, AppMaterial, AppMotion, AppCurve } from '../theme/Theme';
import { ThemeIcons, ThemeIconRole } from '../theme/ThemeIcons';
import { BookSourceAudioWebRuntimeHost } from '../service/rulesource/light/BookSourceAudioWebRuntimeHost';
import { RuleSourceImportWebHost } from '../service/rulesource/light/RuleSourceImportWebHost';
import { MainTabPolicy } from '../utils/MainTabPolicy';
import { BottomTabIconService } from '../service/BottomTabIconService';
import { ThemeBackgroundComponent } from '../components/ThemeBackgroundComponent';
import { AppBackgroundScene } from '../model/AppBackground';
import { ThemeBackgroundScene } from '../model/AppThemeVisual';
import { AppBackgroundService } from '../service/AppBackgroundService';
import { ThemeBundles } from '../theme/ThemeBundles';

/**
 * 全局事件:点击某本书时调,统一收口路由策略。
 */
export const EVT_NAVIGATE_TO_BOOK = 'app.navigate.to.book';

export interface NavigateToBookPayload {
  bookId: string;
  chapterId?: string;
  progressMs?: number;
  forceDetail?: boolean;
}

const FLOATING_SIDE_MARGIN: number = 16;
const FLOATING_BAR_GAP: number = 8;
const FLOATING_TAB_HEIGHT: number = 54;
const FLOATING_STACKED_PLAYER_OFFSET: number = 2;
const FIXED_TAB_HEIGHT: number = 52;
const FLOATING_WIDE_BREAKPOINT: number = 600;
const TAB_RESTORE_WIDTH_GROWTH: number = 48;
const TAB_RESTORE_HEIGHT_GROWTH: number = 80;
const TAB_SLIDE_DURATION: number = 300;

class MainTabsAppearance {
  style: HdsTabsFloatingStyle | undefined = undefined;
  background: ResourceColor = Color.Transparent;
  surface: ResourceColor = Color.Transparent;
  materialSupported: boolean = false;
}

class RankingAudioRouteParams {
  bookId: string;
  chapterId: string;
  progressMs: number;
  constructor(bookId: string, chapterId: string, progressMs: number = 0) {
    this.bookId = bookId;
    this.chapterId = chapterId;
    this.progressMs = progressMs;
  }
}

class MainIdleFrame extends FrameCallback {
  private action: () => void;

  constructor(action: () => void) {
    super();
    this.action = action;
  }

  onIdle(_timeLeftInNano: number): void {
    this.action();
  }
}

class RankingHistoryRouteParams {
  bookIds: string;
  constructor(bookId: string) { this.bookIds = JSON.stringify([bookId]); }
}

@ComponentV2
export struct MainPage {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param contentActive: boolean = true;
  @Param allowPlayerDrag: boolean = true;
  @Event onOpenMiniPlayer: (bookId: string) => void = () => {};
  @Event onOpenProfileMenu: (name: string) => void = () => {};
  @Param parallelNavigation: boolean = false;
  @Event onCloseTabDetail: () => void = () => {};
  @Event onBackHandlerChange: (handler: (() => boolean) | undefined) => void = () => {};
  @Event onHomeShownHandlerChange: (handler: (() => void) | undefined) => void = () => {};
  private pendingHomeResume: (() => void) | undefined = undefined;
  @Local cardStore: RankingCardStore = rankingCardStore;
  @Local playerTransitionState: PlayerDragState = PlayerDragTransition.getInstance().state;
  private cardBackHandler: (() => boolean) | undefined = undefined;
  @Local cardBarInsetVp: number = 0;
  private cardBarObserved: boolean = false;
  private cardBarMeasuredAt: number = 0;
  private readonly cardBarDrawHandler = (): void => {
    const now: number = Date.now();
    if (now - this.cardBarMeasuredAt < 120) return;
    this.cardBarMeasuredAt = now;
    this.measureCardBottomBar();
  };
  private homeBackHandler: (() => boolean) | undefined = undefined;
  private shelfBackHandler: (() => boolean) | undefined = undefined;
  private recordsBackHandler: (() => boolean) | undefined = undefined;
  @Local appearance: AppAppearance = AppAppearance.current;
  @Local bottomTabIcons: BottomTabIconService = BottomTabIconService.instance;
  @Local appBackgrounds: AppBackgroundService = AppBackgroundService.instance;

  private tabBackgroundScene(): AppBackgroundScene {
    if (this.currentTab === 1) return AppBackgroundScene.Shelf;
    if (this.currentTab === 2) return AppBackgroundScene.Record;
    if (this.currentTab === 3) return AppBackgroundScene.Profile;
    return AppBackgroundScene.Home;
  }

  private tabThemeScene(): ThemeBackgroundScene {
    if (this.currentTab === 1) return ThemeBackgroundScene.Shelf;
    if (this.currentTab === 2) return ThemeBackgroundScene.Record;
    return ThemeBackgroundScene.Home;
  }

  @Computed
  private get tabBackdropVisible(): boolean {
    if (AppTheme.resolve().id !== ThemeBundles.DefaultId) return true;
    return this.appearance.useLegacyThemeOverrides && this.appBackgrounds.revision > 0 &&
      this.appBackgrounds.resolve(this.tabBackgroundScene()).preset !== 'theme';
  }

  private useFloatingTabs(): boolean { return PlatformCompat.floatingTabs; }
  private useVerticalTabs(): boolean { return PlatformCompat.supports(24) && this.appearance.verticalBottomTabs; }
  private useWideFloatingBars(): boolean { return this.useVerticalTabs() && this.viewportWidth >= FLOATING_WIDE_BREAKPOINT; }

  private bottomTabInset(): number {
    return this.useFloatingTabs()
      ? this.floatingTabBottomVp + FLOATING_TAB_HEIGHT
      : this.bottomSafeVp + FIXED_TAB_HEIGHT;
  }
  @Monitor('cardStore.visible')
  private onCardVisibleChanged(): void {
    if (this.cardStore.visible) this.startCardBarObserver();
    else this.stopCardBarObserver();
  }

  /** 卡片用原始底栏高度，+12 的呼吸区由卡片自己的 CARD_EDGE_GAP 负责。 */
  private cardBottomInset(): number {
    if (!this.useFloatingTabs()) return this.bottomSafeVp + FIXED_TAB_HEIGHT;
    if (this.cardBarInsetVp > 0) return this.cardBarInsetVp;
    // 标签栏本身高度：不带竖向双栏的 72 内容补偿。
    return this.floatingTabBottomVp + FLOATING_TAB_HEIGHT;
  }

  private startCardBarObserver(): void {
    if (this.cardBarObserved || !this.useFloatingTabs()) return;
    this.getUIContext().getUIObserver().on('willDraw', this.cardBarDrawHandler);
    this.cardBarObserved = true;
    this.measureCardBottomBar();
  }

  private stopCardBarObserver(): void {
    if (!this.cardBarObserved) return;
    this.getUIContext().getUIObserver().off('willDraw', this.cardBarDrawHandler);
    this.cardBarObserved = false;
    this.cardBarInsetVp = 0;
  }

  /**
   * 原版 PlayerDragTransition.measure 会读取包含祖先绘制位移的真实位置；
   * HDS 底栏收展不能只看 getRectangleById 的 windowOffset。
   */
  private measureCardBottomBar(): void {
    if (!this.cardStore.visible || !this.useFloatingTabs()) return;
    try {
      const ui = this.getUIContext();
      const host = PlayerDragTransition.measure(ui, 'main-page-root');
      const bar = PlayerDragTransition.measure(ui, 'main-mini-bar');
      const hostBottom: number = host.isValid() ?
        WindowUtils.pxToVp(host.topPx + host.heightPx) : WindowUtils.getWindowHeightVp();
      const windowHeight: number = WindowUtils.getWindowHeightVp();
      // 标签栏的实际高度，不包含竖向双栏的 72vp 内容补偿。
      const tabBase: number = this.floatingTabBottomVp + FLOATING_TAB_HEIGHT;
      const tabTop: number = windowHeight - tabBase;
      let raw: number = Math.max(0, hostBottom - tabTop);
      if (bar.isValid()) {
        raw = Math.max(raw, hostBottom - WindowUtils.pxToVp(bar.topPx));
      }
      if (raw > 0 && Math.abs(raw - this.cardBarInsetVp) > 0.5) this.cardBarInsetVp = raw;
    } catch (_error) { /* 布局尚未提交时保留上一次值 */ }
  }
  @Monitor('appearance.verticalBottomTabs')
  private onTabStyleChanged(): void {
    this.resetTabPreparation();
    if (this.miniBarExpandTimer !== -1) clearTimeout(this.miniBarExpandTimer);
    this.miniBarExpandTimer = -1;
    // 开关切换时重建对应的原生底栏，不能沿用另一种布局的控制器和折叠状态。
    this.appliedVerticalBarStyle = undefined;
    this.requestedMiniBarStyle = undefined;
    this.miniBarAnimationRunning = false;
    this.miniBarCompactControls = false;
    this.scrollers.clear();
    this.verticalBarCollapsed = false;
    this.scrollDistance = 0;
    this.miniBarCollapsed = this.useFloatingTabs();
    this.restoreTabBarOnWindowGrow = false;
    this.lastTabClickIndex = -1;
  }

  private resetTabStyle(): void {
    this.bottomBarScrollDistance = 0;
    this.setBottomBarHidden(false);
    // 旧版仅镜像系统回调；返回主页或换页签不改变圆封面/展开播放器状态。
    if (!this.useVerticalTabs() || !this.verticalBarCollapsed) return;
    this.verticalBarCollapsed = false;
    this.scrollDistance = 0;
    this.syncVerticalBars();
  }
  @Local currentTab: number = 0;
  @Local homeShelfSliding: boolean = false;
  @Local shelfRecordsSliding: boolean = false;
  private tabSlideTimer: number = -1;
  private tabPreloadTimer: number = -1;
  private preloadedTabs: Set<number> = new Set();

  @Computed
  private get tabContentActive(): boolean { return this.contentActive; }

  // 镜像原生 Tabs 已选中的物理索引，换页时同步，供后续属性刷新使用。
  // 不参与状态观测，避免 onChange 再刷新 HdsTabs 整组属性并重建 MiniPlayer。
  private nativeTabIndex: number = 0;
  @Local tabsReady: boolean = false;
  private defaultTabRequest: number = 0;
  private pendingInitialTab: number = -1;
  @Local playerState: PlayerState = AppStorageV2.connect(PlayerState, PLAYER_STATE_KEY, () => new PlayerState())!;
  /** 当前迷你栏样式,折叠态下让 MiniPlayer 只渲染封面 */
  @Local miniBarCollapsed: boolean = PlatformCompat.floatingTabs;
  // 新版普通态为上下双行；紧凑态为当前页签圆按钮 + 完整横向播放器。
  @Local verticalBarCollapsed: boolean = false;
  // 请求状态与呈现状态分离：播控只在原生动画真正开始时换尺寸。
  @Local miniBarCompactControls: boolean = false;
  private miniBarAnimationRunning: boolean = false;
  private requestedMiniBarStyle: HdsBarStyle | undefined = undefined;
  private scrollDistance: number = 0;
  private bottomBarScrollDistance: number = 0;
  @Local bottomBarHidden: boolean = false;
  @Local showMiniChapters: boolean = false;
  @Local miniChapterBook: Book | null = null;
  @Local miniChaptersLoading: boolean = false;
  @Local miniChaptersFailed: boolean = false;
  private miniChapterRequest: number = 0;
  @Local speechState: TextToSpeechState = TextToSpeechService.getInstance().state;
  @Local miniPlayerIdleHidden: boolean = false;
  @Local miniPlayerBarRevision: number = 0;
  private appliedMiniPlayerHideMinutes: number | undefined = undefined;
  private miniPlayerIdleTimer: number = -1;
  private miniPlayerIdleSince: number = 0;
  private miniPlayerIdleBook: string = '';
  private miniPlayerWasBusy: boolean = false;
  private miniPlayerIdleAlive: boolean = false;
  @Local viewportWidth: number = 0;
  @Local viewportHeight: number = 0;
  @Local bottomSafeVp: number = WindowUtils.getBottomSafeVp();
  @Local floatingTabBottomVp: number = WindowUtils.getFloatingTabMarginVp();
  @Local sideSafeVp: number = Math.max(WindowUtils.getLeftSafeVp(), WindowUtils.getRightSafeVp());

  /** 隐藏 Web 宿主的按需挂载门控:引擎首次被调用时置位,据此条件渲染对应 Host */
  private gate: WebEngineGate = WebEngineGate.instance;
  private readonly singleRowTabController: HdsTabsController = new HdsTabsController();
  private readonly verticalTabController: HdsTabsController = new HdsTabsController();

  /** 每种布局持有固定控制器，偏好恢复与点击入口始终访问同一实例。 */
  private get tabController(): HdsTabsController {
    return this.useVerticalTabs() ? this.verticalTabController : this.singleRowTabController;
  }
  private context: common.UIAbilityContext | null = null;
  private switchTabHandler: (e: emitter.EventData) => void = (e) => this.onSwitchTabEvent(e);
  /** 各 Tab 页的滚动控制器,用于双击 Tab 回顶部 */
  private scrollers: Map<number, Scroller> = new Map();
  /** 上一次 Tab 点击时间,用于双击检测 */
  @Local generalSettings: GeneralSettings = GeneralSettings.current;
  private lastTabClickTime: number = 0;
  private lastTabClickIndex: number = -1;
  private viewportUpdateTimerId: number = -1;
  private miniBarExpandTimer: number = -1;
  // 普通字段避免原生回调反向刷新 barFloatingStyle，已生效/已提交的状态不重复播动画。
  private appliedVerticalBarStyle: HdsBarStyle | undefined = undefined;
  // 主题权益核验会触发属性求值，但实际颜色/布局可能完全没变。
  // 保持配置与 Builder 身份，避免 HdsTabs 拆掉再创建迷你播控。
  private cachedFloatingStyle: HdsTabsFloatingStyle | undefined = undefined;
  private cachedFloatingStyleKey: string = '';
  private stableMiniBarBuilder: () => void = (): void => this.miniBarBuilder();
  private cachedTabsAppearance: MainTabsAppearance = new MainTabsAppearance();
  private cachedTabsAppearanceKey: string = '';

  // 原生属性每次重设都会重建 MiniBar，即使传入同一个对象也一样。
  // Computed 在最终外观不变时不通知 HdsTabs，隔离前台权益核验等中间状态。
  @Computed
  private get tabsAppearance(): MainTabsAppearance {
    const value: MainTabsAppearance = new MainTabsAppearance();
    value.style = this.floatingBarStyle();
    value.background = this.tabBackdropVisible ? Color.Transparent : $r('app.color.primary_page_background');
    value.materialSupported = HdsCompat.materialSupported;
    value.surface = value.materialSupported ? Color.Transparent : AppTheme.Surface;
    const key: string = `${this.miniPlayerBarRevision}:${JSON.stringify(value)}`;
    if (key !== this.cachedTabsAppearanceKey) {
      this.cachedTabsAppearance = value;
      this.cachedTabsAppearanceKey = key;
    }
    return this.cachedTabsAppearance;
  }
  private restoreTabBarOnWindowGrow: boolean = false;
  private tabCollapseViewportWidth: number = 0;
  private tabCollapseViewportHeight: number = 0;
  private safeAreaChangeHandler: (topVp: number, bottomVp: number) => void =
    (_topVp: number, bottomVp: number): void => {
      this.sideSafeVp = Math.max(WindowUtils.getLeftSafeVp(), WindowUtils.getRightSafeVp());
      this.floatingTabBottomVp = WindowUtils.getFloatingTabMarginVp();
      if (Math.abs(this.bottomSafeVp - bottomVp) < 0.1) return;
      this.bottomSafeVp = bottomVp;
    };

  aboutToAppear(): void {
    this.miniPlayerIdleAlive = true;
    this.refreshMiniPlayerIdle(true);
    this.schedulePlayerPreview();
    this.onHomeShownHandlerChange((): void => {
      this.refreshMiniPlayerIdle();
      this.schedulePlayerPreview();
      this.resetTabStyle();
      const resume = this.pendingHomeResume;
      this.pendingHomeResume = undefined;
      resume?.();
    });
    this.onBackHandlerChange((): boolean => {
      if (this.cardStore.visible && this.cardBackHandler?.()) return true;
      if (this.showMiniChapters) { this.closeMiniChapters(); return true; }
      if (this.currentTab === 1) return this.shelfBackHandler?.() ?? false;
      if (this.currentTab === 2 && this.generalSettings.recordTabVisible) return this.recordsBackHandler?.() ?? false;
      return this.currentTab === 0 && (this.homeBackHandler?.() ?? false);
    });
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    AudioService.getInstance().bind(this.playerState, this.context);
    WindowUtils.setStatusBarLight(false);
    WindowUtils.addSafeAreaListener(this.safeAreaChangeHandler);
    WindowUtils.refreshAvoidArea();
    this.restoreDefaultTab();
    emitter.on(EVT_SWITCH_TAB, this.switchTabHandler);
    emitter.on(EVT_NAVIGATE_TO_BOOK, this.navigateBookHandler);
  }

  aboutToDisappear(): void {
    this.stopCardBarObserver();
    rankingCardStore.close();
    RankingReaderTransition.clear();
    this.miniPlayerIdleAlive = false;
    this.clearMiniPlayerIdleTimer();
    this.miniChapterRequest++;
    this.defaultTabRequest++;
    this.onHomeShownHandlerChange(undefined);
    this.pendingHomeResume = undefined;
    this.onBackHandlerChange(undefined);
    this.cancelLayoutTimers();
    for (const scroller of this.scrollers.values()) {
      try { this.tabController.unbindScroller(scroller); } catch (_error) { /* 未绑定或已销毁。 */ }
    }
    WindowUtils.removeSafeAreaListener(this.safeAreaChangeHandler);
    emitter.off(EVT_SWITCH_TAB, this.switchTabHandler);
    emitter.off(EVT_NAVIGATE_TO_BOOK, this.navigateBookHandler);
  }

  private clearMiniPlayerIdleTimer(): void {
    if (this.miniPlayerIdleTimer !== -1) clearTimeout(this.miniPlayerIdleTimer);
    this.miniPlayerIdleTimer = -1;
  }

  @Monitor('generalSettings.miniPlayerHideMinutes')
  private onMiniPlayerHidePreferenceChanged(): void {
    this.refreshMiniPlayerIdle(true);
  }

  @Monitor('playerState.currentBook', 'playerState.currentChapter', 'playerState.isPlaying', 'playerState.isLoading',
    'speechState.selected', 'speechState.bookId', 'speechState.playing', 'speechState.loading')
  private onMiniPlayerPlaybackChanged(): void {
    this.refreshMiniPlayerIdle();
    this.schedulePlayerPreview();
  }

  private miniPlayerVisible(): boolean {
    const minutes: number = this.generalSettings.miniPlayerHideMinutes;
    return minutes !== -1 && (minutes === 0 || !this.miniPlayerIdleHidden) &&
      (this.speechState.selected || this.playerState.currentBook !== null);
  }

  private refreshMiniPlayerIdle(reset: boolean = false): void {
    this.clearMiniPlayerIdleTimer();
    if (!this.miniPlayerIdleAlive) return;
    const bookKey: string = this.speechState.selected ? `speech:${this.speechState.bookId}`
      : this.playerState.currentBook?.id ?? '';
    if (bookKey.length === 0) this.appliedVerticalBarStyle = undefined;
    const busy: boolean = this.speechState.selected ? this.speechState.playing || this.speechState.loading
      : this.playerState.isPlaying || this.playerState.isLoading;
    const minutes: number = this.generalSettings.miniPlayerHideMinutes;
    const preferenceChanged: boolean = this.appliedMiniPlayerHideMinutes !== minutes;
    if (preferenceChanged) {
      this.appliedMiniPlayerHideMinutes = minutes;
      // 设置页覆盖主页时，显隐变化仍须让两种原生底栏重新接收配置。
      this.miniPlayerBarRevision++;
    }
    if (minutes === -1) {
      this.miniPlayerIdleHidden = true;
      this.appliedVerticalBarStyle = undefined;
      this.showMiniChapters = false;
      return;
    }
    const wasHidden: boolean = this.miniPlayerIdleHidden;
    if (reset || preferenceChanged || busy || busy !== this.miniPlayerWasBusy || bookKey !== this.miniPlayerIdleBook ||
      bookKey.length === 0 || minutes === 0) {
      this.miniPlayerIdleSince = Date.now();
      this.miniPlayerIdleHidden = false;
    }
    this.miniPlayerIdleBook = bookKey;
    this.miniPlayerWasBusy = busy;
    if (wasHidden && !this.miniPlayerIdleHidden) this.syncVerticalBars();
    if (busy || minutes === 0 || bookKey.length === 0) return;
    const remaining: number = minutes * 60000 - (Date.now() - this.miniPlayerIdleSince);
    if (remaining <= 0) {
      // 仅隐藏主页迷你控件，不清理播放状态、进度、会话或系统桌面歌词。
      this.miniPlayerIdleHidden = true;
      this.appliedVerticalBarStyle = undefined;
      return;
    }
    this.miniPlayerIdleTimer = setTimeout((): void => {
      this.miniPlayerIdleTimer = -1;
      this.refreshMiniPlayerIdle();
    }, remaining);
  }

  private cancelLayoutTimers(): void {
    this.endTabSlide();
    this.cancelTabPreload();
    if (this.miniBarExpandTimer !== -1) clearTimeout(this.miniBarExpandTimer);
    this.miniBarExpandTimer = -1;
    if (this.viewportUpdateTimerId !== -1) {
      clearTimeout(this.viewportUpdateTimerId);
      this.viewportUpdateTimerId = -1;
    }
  }

  private registerTabScroller(logical: number, scroller: Scroller): void {
    const previous = this.scrollers.get(logical);
    if (previous !== undefined && previous !== scroller) {
      try { this.tabController.unbindScroller(previous); } catch (_error) { /* 尚未绑定。 */ }
    }
    this.scrollers.set(logical, scroller);
  }

  private onContentScroll(tab: number, offset: number, state: ScrollState): void {
    if (state !== ScrollState.Scroll || tab !== this.currentTab || Math.abs(offset) < 0.1) return;
    const hideBar = this.generalSettings.hideBottomBarOnScroll;
    if (!hideBar && (!this.useVerticalTabs() || this.viewportWidth >= FLOATING_WIDE_BREAKPOINT)) return;
    if (this.showMiniChapters || this.navStack.size() > 0) return;
    if (hideBar) {
      if (this.bottomBarScrollDistance * offset < 0) this.bottomBarScrollDistance = 0;
      this.bottomBarScrollDistance += offset;
      if (Math.abs(this.bottomBarScrollDistance) >= 24) {
        this.setBottomBarHidden(this.bottomBarScrollDistance > 0);
        this.bottomBarScrollDistance = 0;
      }
      return;
    }
    if (this.scrollDistance * offset < 0) this.scrollDistance = 0;
    this.scrollDistance += offset;
    if (Math.abs(this.scrollDistance) < 24) return;
    const collapsed = this.scrollDistance > 0;
    this.scrollDistance = 0;
    if (collapsed === this.verticalBarCollapsed) return;
    this.verticalBarCollapsed = collapsed;
    this.syncVerticalBars(false);
  }

  @Monitor('generalSettings.hideBottomBarOnScroll')
  private onBottomBarScrollPreferenceChanged(): void {
    this.bottomBarScrollDistance = 0;
    if (!this.generalSettings.hideBottomBarOnScroll) this.setBottomBarHidden(false);
  }

  private setBottomBarHidden(hidden: boolean): void {
    if (this.bottomBarHidden === hidden) return;
    const controller: HdsTabsController = this.tabController;
    if (this.useFloatingTabs()) {
      this.bottomBarHidden = hidden;
      // 悬浮底栏与迷你播放栏由同一原生显隐动画驱动。
      if (hidden) controller.applyHideAnimation(HdsAnimationMode.SCROLL_ANIMATION);
      else controller.applyShowAnimation(HdsAnimationMode.SCROLL_ANIMATION);
      return;
    }
    const offset: number = hidden ? this.bottomTabInset() : 0;
    // API 20–22 的独立播放栏与导航栏同步执行位移和淡入淡出。
    this.getUIContext().animateTo({ duration: AppMotion.Standard, curve: AppCurve.Standard }, (): void => {
      this.bottomBarHidden = hidden;
      controller.setTabBarTranslate({ y: offset });
      controller.setTabBarOpacity(hidden ? 0 : 1);
    });
  }

  private onTabsAppeared(): void {
    this.bottomBarHidden = false;
    this.bottomBarScrollDistance = 0;
    if (this.useFloatingTabs()) {
      this.tabController.applyShowAnimation(HdsAnimationMode.SCROLL_ANIMATION);
    } else {
      this.tabController.setTabBarTranslate({ y: 0 });
      this.tabController.setTabBarOpacity(1);
    }
    this.scheduleTabPreload();
  }

  private handleViewportSizeChange(newValue: SizeOptions): void {
    if (typeof newValue.width !== 'number' || typeof newValue.height !== 'number') return;
    const width: number = newValue.width;
    const height: number = newValue.height;
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) return;
    if (Math.abs(width - this.viewportWidth) < 1 && Math.abs(height - this.viewportHeight) < 1) return;
    const shouldRestoreTabBar: boolean = this.restoreTabBarOnWindowGrow &&
      (width >= this.tabCollapseViewportWidth + TAB_RESTORE_WIDTH_GROWTH ||
        height >= this.tabCollapseViewportHeight + TAB_RESTORE_HEIGHT_GROWTH);
    if (this.viewportUpdateTimerId !== -1) clearTimeout(this.viewportUpdateTimerId);
    this.viewportUpdateTimerId = setTimeout(() => {
      this.viewportUpdateTimerId = -1;
      this.viewportWidth = width;
      this.viewportHeight = height;
      WindowUtils.refreshAvoidArea();
      if (shouldRestoreTabBar) this.restoreExpandedTabBars();
      this.syncVerticalBars();
    }, 0);
  }

  private handleBarStyleChange(miniStyle: HdsBarStyle, tabStyle: HdsBarStyle,
    _miniBarWidth: number, _tabBarWidth: number, mode: HdsTabsBarChangeMode): void {
    // 反向请求已提交时，旧控制器通知不能覆盖新的目标；原生点击始终以用户选择为准。
    if (this.useVerticalTabs() && mode !== HdsTabsBarChangeMode.NORMAL &&
      mode !== HdsTabsBarChangeMode.USER_CLICK && this.requestedMiniBarStyle !== undefined &&
      miniStyle !== this.requestedMiniBarStyle) return;
    this.miniBarCollapsed = miniStyle === HdsBarStyle.COLLAPSE;
    if (this.useVerticalTabs()) {
      this.appliedVerticalBarStyle = miniStyle;
      if (mode !== HdsTabsBarChangeMode.NORMAL) {
        this.requestedMiniBarStyle = miniStyle;
      }
      // 初始化/窗口变化可能没有收展动画；点击和控制器路径由动画回调驱动内容。
      if (mode === HdsTabsBarChangeMode.NORMAL && !this.miniBarAnimationRunning) {
        this.miniBarCompactControls = this.useWideFloatingBars() || miniStyle === HdsBarStyle.EXPAND;
        this.requestedMiniBarStyle = undefined;
      }
      if (!this.useWideFloatingBars() && mode === HdsTabsBarChangeMode.USER_CLICK) {
        this.requestedMiniBarStyle = miniStyle;
        this.verticalBarCollapsed = tabStyle === HdsBarStyle.COLLAPSE;
        this.scrollDistance = 0;
      }
      hilog.info(0x0000, 'MainTabs', 'native mini=%{public}d tab=%{public}d width=%{public}d/%{public}d mode=%{public}d',
        miniStyle, tabStyle, _miniBarWidth, _tabBarWidth, mode);
      return;
    }
    if (tabStyle === HdsBarStyle.EXPAND) {
      this.restoreTabBarOnWindowGrow = false;
      return;
    }
    if (mode === HdsTabsBarChangeMode.USER_CLICK) {
      this.restoreTabBarOnWindowGrow = true;
      this.tabCollapseViewportWidth = this.viewportWidth;
      this.tabCollapseViewportHeight = this.viewportHeight;
    }
  }

  private handleMiniBarAnimationStart(style: HdsBarStyle, targetWidth: number): void {
    if (!this.useVerticalTabs()) return;
    // start.style 是起始态，width 才是终点宽度。只观察宽度，不回写外观配置重建 MiniBar。
    const targetStyle: HdsBarStyle = this.requestedMiniBarStyle ??
      (style === HdsBarStyle.COLLAPSE ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE);
    this.miniBarAnimationRunning = true;
    this.requestedMiniBarStyle = targetStyle;
    this.getUIContext().animateTo({ duration: AppMotion.Slow, curve: AppCurve.Standard }, (): void => {
      this.miniBarCompactControls = this.useWideFloatingBars() || targetStyle === HdsBarStyle.EXPAND;
    });
    hilog.info(0x0000, 'MainTabs', 'animation start style=%{public}d target=%{public}d width=%{public}d',
      style, targetStyle, targetWidth);
  }

  private handleMiniBarAnimationEnd(style: HdsBarStyle): void {
    if (!this.useVerticalTabs()) {
      this.miniBarCollapsed = style === HdsBarStyle.COLLAPSE;
      return;
    }
    // 原生反向动画可能先结束旧一段；仅校准最新目标，不能把播控尺寸跳回旧态。
    const latestStyle: HdsBarStyle | undefined = this.requestedMiniBarStyle ?? this.appliedVerticalBarStyle;
    if (latestStyle !== undefined && style !== latestStyle) return;
    this.miniBarAnimationRunning = false;
    this.requestedMiniBarStyle = undefined;
    this.appliedVerticalBarStyle = style;
    this.miniBarCollapsed = style === HdsBarStyle.COLLAPSE;
    this.miniBarCompactControls = this.useWideFloatingBars() || style === HdsBarStyle.EXPAND;
    hilog.info(0x0000, 'MainTabs', 'animation end style=%{public}d', style);
  }

  private restoreExpandedTabBars(): void {
    this.restoreTabBarOnWindowGrow = false;
    this.tabCollapseViewportWidth = 0;
    this.tabCollapseViewportHeight = 0;
    this.miniBarCollapsed = false;
  }

  private navigateBookHandler: (e: emitter.EventData) => void = (e) => this.onNavigateBookEvent(e);

  private onNavigateBookEvent(e: emitter.EventData): void {
    const data = e.data as Record<string, Object> | undefined;
    if (!data) return;
    const bookId = data['bookId'] as string;
    if (!bookId) return;
    const chapterId = (data['chapterId'] as string) ?? '';
    const progressMs = (data['progressMs'] as number) ?? 0;
    const forceDetail = (data['forceDetail'] as boolean) === true;
    this.navigateToBook(bookId, chapterId, progressMs, forceDetail);
  }

  private navigateToBook(bookId: string, chapterId: string, progressMs: number, forceDetail: boolean): void {
    if (forceDetail) {
      openMainBookDetail(this.navStack, this.parallelNavigation, bookId);
      return;
    }
    if (PlaybackStore.getInstance().isCurrentBook(bookId)) {
      this.navStack.pushPathByName('player', bookId);
      return;
    }
    if (chapterId) {
      const params: Record<string, Object> = {
        'bookId': bookId,
        'chapterId': chapterId,
        'progressMs': progressMs
      };
      this.navStack.pushPathByName('player', params);
      return;
    }
    openMainBookDetail(this.navStack, this.parallelNavigation, bookId);
  }

  private onSwitchTabEvent(e: emitter.EventData): void {
    const data = e.data as Record<string, Object> | undefined;
    if (!data) return;
    const v = data['index'];
    if (typeof v !== 'number') return;
    const idx = v as number;
    if (idx < 0 || idx > 4) return;
    if (!this.tabsReady) {
      this.changeTab(idx);
      return;
    }
    setTimeout(() => {
      this.changeTab(idx);
    }, 60);
  }

  private async restoreDefaultTab(): Promise<void> {
    if (this.tabsReady) return;
    const request = ++this.defaultTabRequest;
    let index: number = 0;
    try {
      index = await PreferenceService.getDefaultTab();
    } catch (_error) {
      // 偏好读取失败时仍可进入首页。
    }
    if (request !== this.defaultTabRequest) return;
    if (this.pendingInitialTab !== -1) index = this.pendingInitialTab;
    index = MainTabPolicy.resolve(index, this.generalSettings);
    this.currentTab = index;
    this.nativeTabIndex = MainTabPolicy.physical(index, this.generalSettings);
    this.pendingInitialTab = -1;
    this.tabsReady = true;
  }

  /**
   * 首屏挂载前保存目标页，挂载后的跳转使用 HdsTabs 原生切换。
   */
  private changeTab(index: number): void {
    if (!Number.isInteger(index) || index < 0 || index > 4) return;
    if (!this.tabsReady) {
      this.pendingInitialTab = index;
      return;
    }
    index = MainTabPolicy.resolve(index, this.generalSettings);
    this.requestTabChange(MainTabPolicy.physical(index, this.generalSettings));
  }

  private requestTabChange(index: number): void {
    const count: number = MainTabPolicy.order(this.generalSettings).length;
    if (!this.tabsReady || !Number.isInteger(index) || index < 0 || index >= count) return;
    if (index === this.nativeTabIndex) return;
    this.tabController.changeIndex(index);
  }

  private shelfRecentGestureUntil: number = 0;

  private judgeTabSwipe(info: GestureInfo): GestureJudgeResult {
    return info.tag === 'main-tab-swipe' && (!this.generalSettings.swipeSwitchTabs ||
      (this.currentTab === 1 && Date.now() < this.shelfRecentGestureUntil)) ?
      GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
  }

  private handleTabSwipe(event: GestureEvent): void {
    if (!this.generalSettings.swipeSwitchTabs ||
      (this.currentTab === 1 && Date.now() < this.shelfRecentGestureUntil)) return;
    if (Math.abs(event.offsetX) < 48 || Math.abs(event.offsetX) <= Math.abs(event.offsetY) * 1.2) return;
    this.requestTabChange(this.nativeTabIndex + (event.offsetX < 0 ? 1 : -1));
  }

  @Monitor('generalSettings.historyEnabled', 'generalSettings.showHomeTab', 'generalSettings.showRecordTab')
  private onTabVisibilityChanged(): void {
    if (!this.tabsReady) return;
    this.resetTabPreparation();
    const logical = MainTabPolicy.resolve(this.currentTab, this.generalSettings);
    this.nativeTabIndex = MainTabPolicy.physical(logical, this.generalSettings);
    this.currentTab = logical;
    this.tabController.changeIndex(this.nativeTabIndex);
    this.lastTabClickIndex = -1;
    this.scheduleTabPreload();
  }

  private buildTabBar(icon: Resource, label: string, role: ThemeIconRole): BottomTabBarStyle {
    // 标签及图标的收展交给原生 HdsTabs，避免样式回调中销毁/重建 Text 引起闪现。
    const customIcon: string | undefined = this.appearance.useLegacyThemeOverrides && !AppTheme.resolve().packaged ?
      this.bottomTabIcons.resolve(role) : undefined;
    const themeIcon: ResourceStr | undefined = customIcon === undefined ? ThemeIcons.resolve(role) : undefined;
    // HdsTabs 会复用符号节点，恢复默认时须显式清除自选图片及其尺寸。
    const symbol: TabBarSymbol = {
      normal: new SymbolGlyphModifier(icon).fontSize(24).width('auto').height('auto')
        .fontColor([$r('sys.color.font_primary')]).backgroundImage('', ImageRepeat.NoRepeat)
        .backgroundImageSize(ImageSize.Auto).backgroundImagePosition(Alignment.Center),
      selected: new SymbolGlyphModifier(icon).fontSize(26).width('auto').height('auto')
        .fontColor([AppColor.Brand]).backgroundImage('', ImageRepeat.NoRepeat)
        .backgroundImageSize(ImageSize.Auto).backgroundImagePosition(Alignment.Center)
    };
    if (customIcon !== undefined) {
      // 原生图片固定为 24vp；用可设尺寸的符号承载原色图片，保留原生标签及收展动画。
      const customSymbol = new SymbolGlyphModifier(icon);
      customSymbol.fontSize(32).width(32).height(32).fontColor([Color.Transparent])
        .backgroundImage(customIcon, ImageRepeat.NoRepeat)
        .backgroundImageSize(ImageSize.Contain)
        .backgroundImagePosition(Alignment.Center);
      symbol.normal = customSymbol;
      symbol.selected = customSymbol;
    }
    const normalColor: ResourceColor = AppTheme.resolve().visual.tabNormalColor ?? AppTheme.TextSecondary;
    const selectedColor: ResourceColor = AppTheme.resolve().visual.tabSelectedColor ?? AppColor.Brand;
    if (AppTheme.resolve().packaged) {
      const normal: ResourceStr | undefined = ThemeIcons.resolve(role);
      const selected: ResourceStr | undefined = AppTheme.resolve().visual.selectedIcons.get(role) ?? normal;
      symbol.normal = new SymbolGlyphModifier(icon).fontSize(24)
        .width(normal ? 28 : 'auto').height(normal ? 28 : 'auto')
        .fontColor([normal ? Color.Transparent : normalColor]).backgroundImage(normal ?? '', ImageRepeat.NoRepeat)
        .backgroundImageSize(ImageSize.Contain).backgroundImagePosition(Alignment.Center);
      symbol.selected = new SymbolGlyphModifier(icon).fontSize(26)
        .width(selected ? 28 : 'auto').height(selected ? 28 : 'auto')
        .fontColor([selected ? Color.Transparent : selectedColor]).backgroundImage(selected ?? '', ImageRepeat.NoRepeat)
        .backgroundImageSize(ImageSize.Contain).backgroundImagePosition(Alignment.Center);
    }
    const tabBar: BottomTabBarStyle = new BottomTabBarStyle(AppTheme.resolve().packaged ? symbol : themeIcon ?? symbol, label);
    return tabBar
      .labelStyle({
        font: { size: 12, weight: FontWeight.Medium },
        selectedColor: selectedColor,
        unselectedColor: normalColor,
        maxLines: 1
      })
      .iconStyle({ selectedColor: selectedColor, unselectedColor: normalColor })
      .layoutMode(LayoutMode.VERTICAL)
      .verticalAlign(VerticalAlign.Center)
      .symmetricExtensible(true);
  }

  /**
   * 迷你栏内容 Builder
   * 新版两种布局均显示完整播控；旧版原生折叠态只显示圆形封面。
   */
  @Builder
  miniBarBuilder(): void {
    if (this.miniPlayerVisible() && this.currentPlaybackBook() !== null) {
      MiniPlayer({
        book: this.currentPlaybackBook(),
        chapterTitle: this.speechState.selected ? this.speechState.error || this.speechState.chapterTitle
          : this.playerState.currentChapter?.title ?? '',
        playing: this.speechState.selected ? this.speechState.playing : this.playerState.isPlaying,
        loading: this.speechState.selected ? this.speechState.loading : this.playerState.isLoading,
        progressPercent: this.playbackProgressPercent(),
        collapsed: !this.useVerticalTabs() && this.miniBarCollapsed,
        verticalStyle: this.useVerticalTabs(),
        compactControls: this.useVerticalTabs() && (this.useWideFloatingBars() || this.miniBarCompactControls),
        dragEnabled: this.allowPlayerDrag,
        onPlayerDragStart: (offsetY: number): void => this.beginPlayerDrag(offsetY),
        onChapters: (): void => { this.openMiniChapters(); },
        onInteract: (): void => this.refreshMiniPlayerIdle(true),
        onTapBody: () => this.navigateToPlayer(),
        onToggle: (): void => this.togglePlayback(),
        onNext: () => this.playNext()
      }).id('main-mini-bar')
        .translate({ y: this.useStackedFloatingBars() && !this.verticalBarCollapsed ?
          FLOATING_STACKED_PLAYER_OFFSET : 0 })
        .onAppear((): void => {
          hilog.info(0x0000, 'MainTabs', 'mini mount');
          this.syncVerticalBars();
        })
        .onDisAppear((): void => {
          // 隐藏/重建时原生可能取消结束回调，不能让下一次挂载一直停在动画中。
          this.miniBarAnimationRunning = false;
          this.requestedMiniBarStyle = undefined;
          this.appliedVerticalBarStyle = undefined;
          hilog.info(0x0000, 'MainTabs', 'mini unmount');
        })
    }
  }

  private syncVerticalBars(defer: boolean = true): void {
    if (this.miniBarExpandTimer !== -1) clearTimeout(this.miniBarExpandTimer);
    this.miniBarExpandTimer = -1;
    if (!this.useVerticalTabs()) return;
    if (!defer) {
      this.applyVerticalBarStyle();
      return;
    }
    // 首次挂载/窗口布局更新只等待本次构建提交，不给每次滚动额外增加 80ms 延迟。
    this.miniBarExpandTimer = setTimeout((): void => {
      this.miniBarExpandTimer = -1;
      this.applyVerticalBarStyle();
    }, 0);
  }

  private applyVerticalBarStyle(): void {
    if (!this.useVerticalTabs() || !this.miniPlayerVisible() ||
      this.currentPlaybackBook() === null) return;
    const style: HdsBarStyle = this.useWideFloatingBars() || this.verticalBarCollapsed ?
      HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE;
    if (this.appliedVerticalBarStyle === style) return;
    try {
      // 反向滚动立即交给原生接续动画，不等待上一段结束；同目标仍去重。
      // 600vp 起原生两栏同时展开；窄容器才使用双行/圆页签的收展动画。
      this.appliedVerticalBarStyle = style;
      this.requestedMiniBarStyle = style;
      this.tabController.applyMiniBarStyle(style);
      hilog.info(0x0000, 'MainTabs', 'scroll collapsed=%{public}s', String(this.verticalBarCollapsed));
    } catch (_error) {
      this.appliedVerticalBarStyle = undefined;
      this.requestedMiniBarStyle = undefined;
    }
  }

  private useStackedFloatingBars(): boolean {
    return this.useFloatingTabs() && this.useVerticalTabs() && !this.useWideFloatingBars();
  }

  private floatingBarStyle(): HdsTabsFloatingStyle | undefined {
    if (!this.useFloatingTabs()) return undefined;
    const style: HdsTabsFloatingStyle = {
      // 旧版沿用系统宽度与侧边距，新版在下方按实际容器宽度配置两层。
      barSideMargin: Math.max(FLOATING_SIDE_MARGIN, (this.viewportWidth - 720) / 2),
      barBottomMargin: this.floatingTabBottomVp,
      gradientMask: { maskColor: this.tabBackdropVisible ? Color.Transparent : $r('app.color.primary_page_bottom_mask'),
        maskHeight: 92 },
      systemMaterialEffect: HdsCompat.adaptiveMaterial,
      // 保留随主题色变化的沉浸光感。
      lightColor: AppColor.Brand,
      // 智感握持:左右手自动跟手
      adaptToHandedness: this.generalSettings.adaptiveHandedness,
      // 迷你栏配置:HdsTabs 会自动管理折叠/展开
      miniBar: this.miniPlayerVisible() ? {
        miniBarBuilder: this.stableMiniBarBuilder,
        miniBarStyle: this.useVerticalTabs() ?
          this.appliedVerticalBarStyle ??
            (this.useWideFloatingBars() ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE) : undefined,
        // 稳定的 MiniPlayer 材质宿主随内容显隐，原生迷你栏持续挂载。
        enableMiniBarBackground: false,
        enableMiniBarClip: !this.useStackedFloatingBars(),
        // 系统切换样式时同步页签状态；新版两种状态都保留全部播控。
        onBarStyleChange: (miniStyle: HdsBarStyle, tabStyle: HdsBarStyle,
          miniBarWidth: number, tabBarWidth: number, mode: HdsTabsBarChangeMode) => {
          this.handleBarStyleChange(miniStyle, tabStyle, miniBarWidth, tabBarWidth, mode);
        },
        onMiniBarAnimationStart: (miniStyle: HdsBarStyle, width: number): void => {
          this.handleMiniBarAnimationStart(miniStyle, width);
        },
        onMiniBarAnimationEnd: (miniStyle: HdsBarStyle): void => {
          this.handleMiniBarAnimationEnd(miniStyle);
        }
      } : undefined
    };
    if (this.useVerticalTabs()) {
      style.barSideMargin = FLOATING_SIDE_MARGIN + this.sideSafeVp;
      // 导航栏按窗口拉伸，不能沿用四页签默认 328vp 的宽度。
      // VERTICAL 仅指定 barWidth；miniBarWidth 留给原生收展布局，为圆页签预留空间。
      if (this.useWideFloatingBars()) {
        // 宽容器中原生页签/迷你栏同时展开，必须分配同一份可用宽度。
        const availableWidth: number = Math.max(1,
          this.viewportWidth - 2 * (FLOATING_SIDE_MARGIN + this.sideSafeVp));
        const barWidth: number = style.miniBar !== undefined ?
          Math.max(1, (availableWidth - FLOATING_BAR_GAP) / 2) : availableWidth;
        style.barWidth = { smallWidth: barWidth, mediumWidth: barWidth, largeWidth: barWidth };
        if (style.miniBar !== undefined) {
          style.miniBar.miniBarWidth = {
            smallWidth: barWidth, mediumWidth: barWidth, largeWidth: barWidth
          };
        }
      } else if (this.viewportWidth > 0) {
        const barWidth: number = Math.max(1,
          this.viewportWidth - 2 * (FLOATING_SIDE_MARGIN + this.sideSafeVp));
        style.barWidth = { smallWidth: barWidth, mediumWidth: barWidth, largeWidth: barWidth };
      }
      if (style.miniBar !== undefined) {
        style.miniBar.barLayoutMode = this.useWideFloatingBars() ? HdsBarLayoutMode.HORIZONTAL : HdsBarLayoutMode.VERTICAL;
      }
    }
    // 这里只比较声明式外观参数；回调绑定当前实例，Builder 自身继续响应播放状态。
    const key: string = `${this.miniPlayerBarRevision}:${JSON.stringify(style)}`;
    if (this.cachedFloatingStyle !== undefined && this.cachedFloatingStyleKey === key) {
      return this.cachedFloatingStyle;
    }
    this.cachedFloatingStyleKey = key;
    this.cachedFloatingStyle = style;
    return style;
  }

  private handleTabBarClick(index: number): void {
    if (this.currentTab === 3 && index === this.nativeTabIndex) this.onCloseTabDetail();
    ReaderHapticService.play('weak');
    const now = Date.now();
    if (index === this.nativeTabIndex &&
      index === this.lastTabClickIndex && now - this.lastTabClickTime < 300) {
      const scroller = this.scrollers.get(MainTabPolicy.logical(index, this.generalSettings));
      if (scroller !== undefined) {
        try { scroller.scrollEdge(Edge.Top); } catch (_error) { /* 页面正在切换。 */ }
      }
    }
    this.lastTabClickTime = now;
    this.lastTabClickIndex = index;
  }

  private handleTabAnimationStart(from: number, to: number): void {
    // 按逻辑页签识别相邻切换：首页↔书架、书架↔记录都在原生横移窗口内开启正文绘制分组。
    if (this.tabSlideTimer !== -1) clearTimeout(this.tabSlideTimer);
    const fromLogical: number = MainTabPolicy.logical(from, this.generalSettings);
    const toLogical: number = MainTabPolicy.logical(to, this.generalSettings);
    const pair = (a: number, b: number): boolean =>
      (fromLogical === a && toLogical === b) || (fromLogical === b && toLogical === a);
    this.homeShelfSliding = pair(0, 1);
    this.shelfRecordsSliding = pair(1, 2);
    const sliding: boolean = this.homeShelfSliding || this.shelfRecordsSliding;
    this.tabSlideTimer = sliding ? setTimeout((): void => {
      this.tabSlideTimer = -1;
      this.homeShelfSliding = false;
      this.shelfRecordsSliding = false;
    }, TAB_SLIDE_DURATION) : -1;
  }

  private endTabSlide(): void {
    if (this.tabSlideTimer !== -1) clearTimeout(this.tabSlideTimer);
    this.tabSlideTimer = -1;
    this.homeShelfSliding = false;
    this.shelfRecordsSliding = false;
  }

  private handleTabChange(index: number): void {
    this.cancelTabPreload();
    const previous: number = this.currentTab;
    this.nativeTabIndex = index;
    this.currentTab = MainTabPolicy.logical(index, this.generalSettings);
    this.preloadedTabs.add(this.currentTab);
    if (previous !== this.currentTab) {
      this.onCloseTabDetail();
      this.resetTabStyle();
    }
    this.scheduleTabPreload();
  }

  private cancelTabPreload(): void {
    if (this.tabPreloadTimer !== -1) clearTimeout(this.tabPreloadTimer);
    this.tabPreloadTimer = -1;
  }

  private resetTabPreparation(): void {
    this.endTabSlide();
    this.cancelTabPreload();
    this.preloadedTabs.clear();
  }

  @Monitor('contentActive')
  private onContentActivityChanged(): void {
    if (this.contentActive) this.scheduleTabPreload();
    else this.cancelTabPreload();
  }

  /** 四个固定页签分次准备节点，预加载子页保持 inactive，不启动书单/统计加载。 */
  private scheduleTabPreload(): void {
    this.cancelTabPreload();
    if (!this.miniPlayerIdleAlive || !this.tabsReady || !this.tabContentActive) return;
    this.preloadedTabs.add(this.currentTab);
    const next: number | undefined = MainTabPolicy.order(this.generalSettings)
      .find((logical: number): boolean => !this.preloadedTabs.has(logical));
    if (next === undefined) return;
    const controller: HdsTabsController = this.tabController;
    const timer = setTimeout((): void => {
      this.getUIContext().postFrameCallback(new MainIdleFrame((): void => {
        if (this.tabPreloadTimer !== timer) return;
        this.preloadTab(controller, next);
      }));
    }, 500);
    this.tabPreloadTimer = timer;
  }

  private preloadTab(controller: HdsTabsController, next: number): void {
    this.tabPreloadTimer = -1;
    if (!this.miniPlayerIdleAlive || !this.tabContentActive || controller !== this.tabController) return;
    try {
      controller.preloadItems([MainTabPolicy.physical(next, this.generalSettings)])
        .then((): void => {
          if (!this.miniPlayerIdleAlive || controller !== this.tabController) return;
          this.preloadedTabs.add(next);
          this.scheduleTabPreload();
        }).catch((): void => { /* 未挂载时留给正常切页创建。 */ });
    } catch (_error) { /* 原生容器已卸载。 */ }
  }

  /** 榜单卡片复用既有阅读/播放入口，默认恢复已保存位置。 */
  private async openRankingReader(book: Book, onReturn: () => void, resourceIndex?: number): Promise<void> {
    try {
      await DataService.upsertCachedBook(book);
      const back = (): void => {
        if (this.cardStore.visible) RankingReaderTransition.beginClose(book.id);
        else onReturn();
      };
      if (book.contentType === 'audio') {
        const chapter: Chapter | undefined = resourceIndex !== undefined && resourceIndex >= 0
          ? book.chapters[resourceIndex] : undefined;
        if (chapter !== undefined) {
          this.navStack.pushPathByName('player', new RankingAudioRouteParams(book.id, chapter.id), back, false);
        } else {
          this.navStack.pushPathByName('player', book.id, back, false);
        }
      } else {
        TextToSpeechService.getInstance().stop();
        const index: number = resourceIndex !== undefined && resourceIndex >= 0 ? resourceIndex : -1;
        this.navStack.pushPathByName(book.contentType === 'comic' ? 'comicReader' : 'reader',
          TextReaderRouteParams.of(book.id, index), false);
      }
      setTimeout((): void => RankingReaderTransition.take(book.id), 80);
    } catch (_error) {
      onReturn();
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.ranking_open_failed') });
    }
  }

  private async jumpToRankingSession(session: ReadingSession, location: SessionLocation): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext();
      if (context === undefined) return;
      const book = await DataService.getBookById(context, location.bookId);
      if (book === null || book === undefined) throw new Error('Book unavailable');
      const index: number = book.chapters.findIndex((chapter: Chapter): boolean =>
        chapter.id === location.chapterId || (location.chapterUrl.length > 0 &&
          (chapter.originSourceValue || chapter.source.value) === location.chapterUrl));
      const back = (): void => RankingReaderTransition.beginClose(book.id);
      if (session.kind === 'audio') {
        if (index < 0) throw new Error('Chapter unavailable');
        await AudioService.getInstance().playChapterAndSeek(book, book.chapters[index], location.position);
        this.navStack.pushPathByName('player',
          new RankingAudioRouteParams(book.id, book.chapters[index].id, location.position), back, false);
      } else {
        if (index < 0 && location.domPos.length === 0) throw new Error('Position unavailable');
        TextToSpeechService.getInstance().stop();
        await TextReadingProgressService.save(context, TextReadingPosition.atChar(book.id,
          index >= 0 ? index : location.chapterIndex, location.domPos, location.position,
          location.pageOffset, location.chapterTitle));
        this.navStack.pushPathByName(book.contentType === 'comic' ? 'comicReader' : 'reader',
          TextReaderRouteParams.of(book.id), false);
      }
      setTimeout((): void => RankingReaderTransition.take(book.id), 80);
    } catch (_error) {
      RankingReaderTransition.beginClose(location.bookId);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.session_jump_failed') });
    }
  }

  @Builder
  private classicHome(): void {
    HomePage({
      navStack: this.navStack,
      visible: this.currentTab === 0,
      active: this.tabContentActive,
      tabSliding: this.homeShelfSliding,
      onImportLocal: (): void => { this.navStack.pushPathByName('import', ''); },
      bottomTabInset: this.bottomTabInset(),
      miniPlayerVisible: this.miniPlayerVisible(),
      onOpenReader: (book: Book, onReturn: () => void, resourceIndex?: number): void => {
        this.openRankingReader(book, onReturn, resourceIndex);
      },
      onOpenHistory: (book: Book): void => {
        this.navStack.pushPathByName('sessionHistory', new RankingHistoryRouteParams(book.id));
      },
      onHistoryJump: (session: ReadingSession, location: SessionLocation): void => {
        this.jumpToRankingSession(session, location);
      },
      onSourceSettings: (sourceUrl: string): void => {
        this.navStack.pushPathByName('ruleSourceLoginPanel', sourceUrl);
      },
      onManageSources: (resume: () => void): void => {
        this.pendingHomeResume = resume;
        this.navStack.pushPath({ name: 'ruleSources' });
      },
      onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
        this.homeBackHandler = handler;
      },
      onBookTap: (id: string) => this.navigateToBook(id, '', 0, false),
      onSearchTap: () => this.navStack.pushPathByName('search', null),
      onBlockMore: (block: HomeBlockSection) => this.openBlockMore(block),
      onCategoryTap: (sourceUrl: string, sourceName: string, title: string, url: string) =>
        this.openCategory(sourceUrl, sourceName, title, url),
      onScrollerReady: (scroller: Scroller) => { this.registerTabScroller(0, scroller); },
      onContentScroll: (offset: number, state: ScrollState): void => this.onContentScroll(0, offset, state)
    })
  }

  @Builder
  private mainTabContents(): void {
        if (this.generalSettings.showHomeTab) {
        TabContent() {
          Stack() {
            this.classicHome()
          }.width('100%').height('100%')
          // 播控转场期间冻结首页内容，保留独立的底栏动画。
          .freeze(this.playerTransitionState.active && !this.playerTransitionState.settling)
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 24 }).tag('main-tab-swipe')
            .onActionEnd((event: GestureEvent): void => this.handleTabSwipe(event)))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeTabSwipe(info))
        }
        .tabBar(this.buildTabBar($r('sys.symbol.house_fill'), AppLocale.text($r('app.string.bottom_tab_icon_home')), ThemeIconRole.Home))
        }

        TabContent() {
          FavoritePage({
            parallelNavigation: this.parallelNavigation,
            onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
              this.shelfBackHandler = handler;
            },
            visible: this.currentTab === 1,
            active: this.tabContentActive,
            tabSliding: this.homeShelfSliding || this.shelfRecordsSliding,
            historyEnabled: this.generalSettings.historyEnabled,
            onRecords: (): void => { if (this.generalSettings.recordTabVisible) this.changeTab(2); },
            onRecentTouch: (active: boolean): void => {
              // 只隔离卡片区域本次手势，其他书房位置仍可横滑切换主 Tab。
              if (active) this.shelfRecentGestureUntil = Number.MAX_SAFE_INTEGER;
              else if (this.shelfRecentGestureUntil === Number.MAX_SAFE_INTEGER) {
                this.shelfRecentGestureUntil = Date.now() + 120;
              }
            },
            bottomTabInset: this.bottomTabInset(),
            miniPlayerVisible: this.miniPlayerVisible(),
            navStack: this.navStack,
            onBookTap: (id: string) => this.navigateToBook(id, '', 0, false),
            onScrollerReady: (scroller: Scroller) => { this.registerTabScroller(1, scroller); },
            onContentScroll: (offset: number, state: ScrollState): void => this.onContentScroll(1, offset, state)
          })
          .renderGroup(false)
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 24 }).tag('main-tab-swipe')
            .onActionEnd((event: GestureEvent): void => this.handleTabSwipe(event)))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeTabSwipe(info))
        }
        .tabBar(this.buildTabBar($r('sys.symbol.bookshelf'), AppLocale.text($r('app.string.hicar_shelf')), ThemeIconRole.Shelf))

        if (this.generalSettings.recordTabVisible) {
        TabContent() {
          ReadingStatsPage({
            parallelNavigation: this.parallelNavigation,
            visible: this.currentTab === 2 && this.tabContentActive,
            tabSliding: this.shelfRecordsSliding,
            onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
              this.recordsBackHandler = handler;
            },
            navStack: this.navStack,
            inTab: true,
            onScrollerReady: (scroller: Scroller) => { this.registerTabScroller(2, scroller); },
            onContentScroll: (offset: number, state: ScrollState): void => this.onContentScroll(2, offset, state)
          })
          .renderGroup(false)
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 24 }).tag('main-tab-swipe')
            .onActionEnd((event: GestureEvent): void => this.handleTabSwipe(event)))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeTabSwipe(info))
        }
        .tabBar(this.buildTabBar($r('sys.symbol.calendar_fill'), AppLocale.text($r('app.string.guide_group_record')), ThemeIconRole.Record))
        }

        TabContent() {
          ProfilePage({
            onOpenMenu: (name: string): void => this.onOpenProfileMenu(name),
            active: this.currentTab === 3 && this.tabContentActive,
            navStack: this.navStack,
            onScrollerReady: (scroller: Scroller) => { this.registerTabScroller(3, scroller); },
            onContentScroll: (offset: number, state: ScrollState): void => this.onContentScroll(3, offset, state)
          })
          .renderGroup(false)
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 24 }).tag('main-tab-swipe')
            .onActionEnd((event: GestureEvent): void => this.handleTabSwipe(event)))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeTabSwipe(info))
        }
        .tabBar(this.buildTabBar($r('sys.symbol.person_fill'), AppLocale.text($r('app.string.bottom_tab_icon_profile')), ThemeIconRole.Profile))
  }

  @Builder
  private floatingTabs(): void {
    HdsTabs({ controller: this.tabController, index: this.nativeTabIndex }) {
      this.mainTabContents()
    }

      .barMode(BarMode.Fixed)
      .barHeight(FLOATING_TAB_HEIGHT)
      .barOverlap(true)
      .barPosition(BarPosition.End)
      .vertical(false)
      // 关闭原生跟手横滑，由偏好决定自定义手势切底部 Tab 或页面内类型。
      .scrollable(false)
      .barFloatingStyle(this.tabsAppearance.style)
      .barBackgroundColor(this.tabsAppearance.surface)
      .barBackgroundBlurStyle(this.tabsAppearance.materialSupported ? BlurStyle.NONE : BlurStyle.COMPONENT_REGULAR)
      .onTabBarClick((index: number): void => this.handleTabBarClick(index))
      .onAnimationStart((from: number, to: number): void => this.handleTabAnimationStart(from, to))
      .onChange((index: number): void => this.handleTabChange(index))
      .onAppear((): void => this.onTabsAppeared())
      // 主 Tab 内容采用原生横向滑动动画，底栏沿用原生选中反馈。
      .animationDuration(TAB_SLIDE_DURATION)
      .width('100%')
      .height('100%')
      .backgroundColor(this.tabsAppearance.background)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  private singleRowTabs(): void {
    if (this.useFloatingTabs()) {
      this.floatingTabs()
    } else {
      HdsTabs({ controller: this.tabController, index: this.nativeTabIndex }) {
        this.mainTabContents()
      }
      .barOverlap(true)
      .barPosition(BarPosition.End)
      .vertical(false)
      .scrollable(false)
      .barHeight(FIXED_TAB_HEIGHT + this.bottomSafeVp)
      .barBackgroundColor(AppTheme.Surface)
      .onTabBarClick((index: number): void => this.handleTabBarClick(index))
      .onAnimationStart((from: number, to: number): void => this.handleTabAnimationStart(from, to))
      .onChange((index: number): void => this.handleTabChange(index))
      .onAppear((): void => this.onTabsAppeared())
      .animationDuration(TAB_SLIDE_DURATION)
      .width('100%')
      .height('100%')
      .backgroundColor(this.tabsAppearance.background)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.tabBackdropVisible) {
        ThemeBackgroundComponent({ scene: this.tabThemeScene(), appScene: this.tabBackgroundScene(),
          warmMid: this.currentTab === 2 ? 0.42 : 0.35, motionActive: this.tabContentActive })
      }
      ReaderFloatingLyrics().zIndex(100).align(Alignment.Center)
      if (this.tabsReady) {
        // 两种模式各自挂载，切换时绑定各自的原生控制器。
        if (this.useVerticalTabs()) {
          this.floatingTabs()
        } else {
          this.singleRowTabs()
        }
      }

      if (this.tabsReady && !this.useFloatingTabs() && this.miniPlayerVisible()) {
        Column() {
          this.miniBarBuilder()
        }
        .height(64)
        .width('92%')
        .constraintSize({ maxWidth: 720 })
        .backgroundColor(AppTheme.Surface)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
        .borderRadius(24)
        .clip(true)
        .opacity(this.systemMiniBarVisible() && !this.bottomBarHidden ? 1 : 0)
        .translate({ y: this.bottomBarHidden ? 128 + this.bottomSafeVp : 0 })
        .margin({ bottom: FIXED_TAB_HEIGHT + FLOATING_BAR_GAP + this.bottomSafeVp })
      }

      if (this.gate.purpose === 'audio') {
        BookSourceAudioWebRuntimeHost()
      } else if (this.gate.purpose === 'import') {
        RuleSourceImportWebHost()
      }
      // 榜单卡片：在 HdsTabs 之后（盖住底栏），但在 Navigation 目的地之前（阅读器会盖住它）。
      if (this.cardStore.visible) {
        RankingBookCard({ book: this.cardStore.book,
          refreshToken: this.cardStore.refreshToken,
          origin: this.cardStore.origin, baseCx: this.cardStore.baseCx, baseCy: this.cardStore.baseCy,
          bottomTabInset: this.cardBottomInset(), topBoundary: this.cardStore.topBoundary,
          hostTop: this.cardStore.hostTop,
          onExit: (): void => { this.cardStore.actions.exit(); },
          onRestoreSource: (): void => { this.cardStore.actions.restoreSource(); },
          onPrepareMatch: (match: RankingMatch): Promise<void> => this.cardStore.actions.prepareMatch(match),
          onOpenReader: (book: Book, onReturn: () => void, resourceIndex?: number): void => {
            this.cardStore.actions.openReader(book, onReturn, resourceIndex);
          },
          onOpenHistory: (book: Book): void => { this.cardStore.actions.openHistory(book); },
          onHistoryJump: (session: ReadingSession, location: SessionLocation): void => {
            this.cardStore.actions.historyJump(session, location);
          },
          onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
            this.cardBackHandler = handler;
          },
          onManageSources: (): void => { this.cardStore.actions.manageSources(); } })
          .zIndex(200)
      }
    }
    .width('100%')
    .height('100%')
    .id('main-page-root')
    .backgroundColor($r('app.color.primary_page_background'))
    .bindSheet($$this.showMiniChapters, this.buildMiniChapterSheet(), {
      height: '90%', detents: ['90%', '60%', SheetSize.LARGE], preferType: SheetType.BOTTOM,
      showClose: false, dragBar: true,
      backgroundColor: AppMaterial.SheetBackground,
      blurStyle: AppMaterial.PlayerSheetBlur, systemMaterial: AppMaterial.PlayerSheet,
      onDisappear: (): void => this.closeMiniChapters()
    })
    .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
      this.handleViewportSizeChange(newValue);
    })
  }

  private closeMiniChapters(): void {
    this.showMiniChapters = false;
    this.miniChapterRequest++;
    this.miniChaptersLoading = false;
  }

  private async openMiniChapters(): Promise<void> {
    const book = this.currentPlaybackBook();
    if (book === null) return;
    const request = ++this.miniChapterRequest;
    this.miniChapterBook = book;
    this.miniChaptersFailed = false;
    this.showMiniChapters = true;
    const needsLoad = book.sourceUrl.length > 0 && (book.tocComplete === false ||
      book.chapters.length === 0 || book.chapterCount > book.chapters.length);
    this.miniChaptersLoading = needsLoad;
    try {
      let loaded = book;
      if (needsLoad) {
        const update = (value: Book): void => {
          if (request === this.miniChapterRequest) this.miniChapterBook = this.copyMiniChapterBook(value);
        };
        loaded = book.contentType === 'text'
          ? await BookSourceService.loadTextBook(book, update)
          : await BookSourceService.loadAudioBook(book, update);
      }
      await PreferenceService.applyTocOrder(loaded);
      if (request !== this.miniChapterRequest) return;
      this.miniChapterBook = this.copyMiniChapterBook(loaded);
      this.miniChaptersFailed = loaded.chapters.length === 0;
    } catch (_error) {
      if (request === this.miniChapterRequest) this.miniChaptersFailed = true;
    } finally {
      if (request === this.miniChapterRequest) this.miniChaptersLoading = false;
    }
  }

  private copyMiniChapterBook(book: Book): Book {
    const value: Book = {
      id: book.id, contentType: book.contentType, title: book.title, author: book.author,
      narrator: book.narrator, cover: book.cover, coverFromDetail: book.coverFromDetail,
      coverFallback: book.coverFallback, category: book.category, intro: book.intro,
      wordCount: book.wordCount, latestChapterTitle: book.latestChapterTitle, updateTime: book.updateTime,
      totalDuration: book.totalDuration, chapterCount: book.chapterCount, rating: book.rating,
      tags: book.tags.slice(), chapters: book.chapters.slice(), tocComplete: book.tocComplete,
      bookUrl: book.bookUrl, sourceUrl: book.sourceUrl, variables: book.variables,
      skipIntro: book.skipIntro, skipOutro: book.skipOutro,
      chaptersDescending: book.chaptersDescending, completed: book.completed
    };
    return value;
  }

  private miniChapterId(): string {
    const book = this.miniChapterBook;
    if (book === null) return '';
    if (book.contentType === 'text') {
      return this.speechState.bookId === book.id ? book.chapters[this.speechState.chapterIndex]?.id ?? '' : '';
    }
    return this.playerState.currentBook?.id === book.id ? this.playerState.currentChapter?.id ?? '' : '';
  }

  private async selectMiniChapter(chapter: Chapter): Promise<void> {
    const book = this.miniChapterBook;
    if (book === null) return;
    const index = book.chapters.findIndex((item: Chapter): boolean => item.id === chapter.id);
    if (index < 0) return;
    this.closeMiniChapters();
    if (book.contentType === 'text') {
      await TextToSpeechService.getInstance().start(book, index, 0);
    } else {
      await AudioService.getInstance().playChapterFromSavedProgress(book, chapter);
    }
  }

  @Builder
  private buildMiniChapterSheet(): void {
    ChapterSheet({
      book: this.miniChapterBook, currentId: this.miniChapterId(),
      headerTitle: this.miniChapterBook?.title ?? '',
      loading: this.miniChaptersLoading, failed: this.miniChaptersFailed,
      onClose: (): void => this.closeMiniChapters(),
      onRetry: (): void => { this.openMiniChapters(); },
      onSelect: (chapter: Chapter): void => { this.selectMiniChapter(chapter); }
    })
  }

  private openBlockMore(block: HomeBlockSection): void {
    if (!block || !block.moreUrl) return;
    const params: Record<string, Object> = {
      'sourceUrl': block.sourceUrl,
      'sourceName': block.sourceName,
      'title': block.title,
      'moreUrl': block.moreUrl
    };
    this.navStack.pushPathByName('blockMore', params);
  }

  /** 分类入口:复用 blockMore 路由展示分类书单 */
  private openCategory(sourceUrl: string, sourceName: string, title: string, url: string): void {
    if (!sourceUrl || !url) return;
    const params: Record<string, Object> = {
      'sourceUrl': sourceUrl,
      'sourceName': sourceName,
      'title': title,
      'moreUrl': url
    };
    this.navStack.pushPathByName('blockMore', params);
  }

  private systemMiniBarVisible(): boolean {
    return !this.playerTransitionState.active || this.playerTransitionState.sourceNodeId !== 'mini-player-bar';
  }

  @Monitor('miniBarCollapsed', 'miniBarCompactControls', 'appearance.verticalBottomTabs', 'viewportWidth')
  private syncMiniPlayerTransitionLayout(): void {
    this.playerTransitionState.miniBarCollapsed = !this.useVerticalTabs() && this.miniBarCollapsed;
    this.playerTransitionState.miniBarVertical = this.useVerticalTabs();
    this.playerTransitionState.miniBarCompactControls =
      this.useVerticalTabs() && (this.useWideFloatingBars() || this.miniBarCompactControls);
  }

  @Monitor('contentActive', 'allowPlayerDrag', 'appearance.verticalBottomTabs', 'miniPlayerIdleHidden',
    'generalSettings.miniPlayerHideMinutes', 'viewportWidth', 'viewportHeight', 'playerTransitionState.active')
  private schedulePlayerPreview(): void {
    this.getUIContext().postFrameCallback(new MainIdleFrame((): void => {
      if (!this.miniPlayerIdleAlive || this.playerTransitionState.active) return;
      const transition = PlayerDragTransition.getInstance();
      const book = this.currentPlaybackBook();
      if (!this.allowPlayerDrag || !this.miniPlayerVisible() || book === null) {
        transition.clearPreparedPreview();
        return;
      }
      // 首页被阅读页/漫画页等路由覆盖期间保留已备好的预览节点：
      // 若在返回时清掉再重建，会与侧滑返回动画同帧争用主线程（重建播放页预览 + 同步解封面）。
      if (!this.contentActive || this.navStack.size() > 0) {
        const previewBookId: string = transition.state.previewBookId;
        if (previewBookId.length > 0 && previewBookId !== book.id) transition.clearPreparedPreview();
        return;
      }
      const origin = transition.capture(this.getUIContext(), false);
      if (origin === undefined) return;
      this.syncMiniPlayerTransitionLayout();
      transition.preparePreview(book.id, origin);
    }));
  }

  private beginPlayerDrag(offsetY: number): void {
    const book = this.currentPlaybackBook();
    const paths = this.navStack.getAllPathName();
    if (!this.allowPlayerDrag || book === null || paths.length > 0) return;
    const transition = PlayerDragTransition.getInstance();
    if (transition.state.active && !transition.state.settling) return;
    // 松手确认后才压栈；短拖取消不进入原生 Navigation，避免 NavBar 残留禁用状态。
    // 双层播放栏不要求拖过整屏的 18%；普通上拖约 58vp 即可展开，大窗口也保持可达。
    const gestureHeight: number = this.useVerticalTabs() ? Math.min(this.viewportHeight, 320) : this.viewportHeight;
    const commit = (): void => {
      this.onOpenMiniPlayer(book.id);
    };
    const collapse = (): void => transition.settleMiniPlayer(this.getUIContext(), false);
    transition.takeOverMiniReturn(book.id);
    if (transition.state.settling && transition.state.previewing) {
      transition.resumePreview(gestureHeight, offsetY, commit, collapse);
      return;
    }
    if (this.useVerticalTabs()) {
      const origin = transition.capture(this.getUIContext(), !transition.hasPreparedCover(book.id));
      if (origin !== undefined) {
        this.syncMiniPlayerTransitionLayout();
        transition.beginPreviewGesture(gestureHeight, offsetY, origin, book.id, commit, collapse);
        return;
      }
    }
    transition.beginGesture(gestureHeight, offsetY, (): void => this.navigateToPlayer());
  }

  private navigateToPlayer(): void {
    const book = this.currentPlaybackBook();
    if (book === null) return;
    const transition = PlayerDragTransition.getInstance();
    transition.takeOverMiniReturn(book.id);
    if (transition.state.settling && transition.state.previewing) {
      transition.resumeTap();
      this.syncMiniPlayerTransitionLayout();
      this.onOpenMiniPlayer(book.id);
      return;
    }
    if (transition.state.active) return;
    if (this.allowPlayerDrag && this.navStack.size() === 0) {
      const origin = transition.capture(this.getUIContext(), !transition.hasPreparedCover(book.id));
      this.syncMiniPlayerTransitionLayout();
      if (origin !== undefined && transition.beginTap(origin)) {
        // 点击与上拖共用底部播控的真实矩形，保留 Navigation 自定义转场。
        this.onOpenMiniPlayer(book.id);
        return;
      }
    }
    const bookId = book.id;
    this.navStack.pushPathByName('player', bookId);
  }

  private playNext(): void {
    if (this.speechState.selected) {
      TextToSpeechService.getInstance().moveChapter(1);
      return;
    }
    if (!this.playerState.currentBook || !this.playerState.currentChapter) return;
    AudioService.getInstance().playNext();
  }

  private currentPlaybackBook(): Book | null {
    if (this.speechState.selected) {
      const book = TextToSpeechService.getInstance().currentBook();
      return book?.id === this.speechState.bookId ? book : null;
    }
    return this.playerState.currentBook;
  }

  private playbackProgressPercent(): number {
    const total = this.speechState.selected ? this.speechState.contentLength :
      (this.playerState.durationMs > 0 ? this.playerState.durationMs : this.playerState.savedDurationMs);
    const position = this.speechState.selected ? this.speechState.charOffset : this.playerState.progressMs;
    return total > 0 ? Math.max(0, Math.min(100, position * 100 / total)) : 0;
  }

  private togglePlayback(): void {
    if (this.speechState.selected) {
      const speech = TextToSpeechService.getInstance();
      if (this.speechState.playing || this.speechState.loading) speech.pause();
      else speech.resume();
    } else {
      AudioService.getInstance().toggle();
    }
  }
}

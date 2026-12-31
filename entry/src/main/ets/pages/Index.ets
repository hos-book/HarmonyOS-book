import { common } from '@kit.AbilityKit';
import { StartupSplash } from '../components/StartupSplash';
import { image } from '@kit.ImageKit';
import { BuilderNode, FrameNode, NodeController, RectShape, UIContext } from '@kit.ArkUI';
import { MainPage } from './MainPage';
import { HiCarPage } from './HiCarPage';
import { HiCarState } from '../model/HiCar';
import { HiCarService } from '../service/HiCarService';
import { WebEngineGate } from '../service/WebEngineGate';
import { WebBookFetchRuntimeHost } from '../service/rulesource/light/WebBookFetchRuntimeHost';
import { PlayerDragState, PlayerDragTransition, PlayerPreviewPass } from '../utils/PlayerDragTransition';
import { PlayerTransitionMiniBar } from '../components/PlayerTransitionMiniBar';
import { PlayerBarSurface } from '../components/PlayerBarSurface';
import { BookDetailPage, DetailBackInterceptor, DetailTitleBarActions, DetailTitleBarState } from './BookDetailPage';
import { PlayerPage, PlayerBackInterceptor, PlayerEntryDecider } from './PlayerPage';
import { PlayerStartParams } from '../model/PlayerState';
import { PlaybackStore } from '../service/PlaybackStore';
import lazy { AudioService } from '../service/AudioService';
import { SettingsPage } from './SettingsPage';
import { ReadingSettingsPage } from './ReadingSettingsPage';
import { VoiceManagementPage } from './VoiceManagementPage';
import { FontManagementPage } from './FontManagementPage';
import { SpeechDisplaySettingsPage } from './SpeechDisplaySettingsPage';
import { DialogueHighlightSettingsPage } from './DialogueHighlightSettingsPage';
import { SpeechSynthesisSettingsPage } from './SpeechSynthesisSettingsPage';
import { RoleSpeechSettingsPage } from './RoleSpeechSettingsPage';
import { RoleSpeechBook } from '../model/RoleSpeech';
import { PluginManagementPage } from './PluginManagementPage';
import { OpenPluginPage } from './OpenPluginPage';
import { QyPanelPage, QyPanelRoute } from './QyPanelPage';
import { OpenPluginDetailPage } from './OpenPluginDetailPage';
import { OpenPluginAccountPage } from './OpenPluginAccountPage';
import { PluginRoute } from '../service/OpenPluginService';
import { ShengqiaoAccountPage } from './ShengqiaoAccountPage';
import { ShengqiaoDebugPage } from './ShengqiaoDebugPage';
import { MembershipPage } from './MembershipPage';
import { ThemeEditorPage } from './ThemeEditorPage';
import { ThemeDraft, ThemeEditorRoute } from '../model/ThemeDocument';
import { ThemePackageService } from '../service/ThemePackageService';
import { MembershipSubscriptionPage } from './MembershipSubscriptionPage';
import { MembershipState } from '../model/MembershipState';
import { AboutPage } from './AboutPage';
import { TechnicalSupportPage } from './TechnicalSupportPage';
import { AccountPage } from './AccountPage';
import { AchievementPage } from './AchievementPage';
import { MedalDetailPage } from './MedalDetailPage';
import { MedalDefinition } from '../model/Medal';
import { GuidePage } from './GuidePage';
import { ImportPage } from './ImportPage';
import { WebArticlePage } from './WebArticlePage';
import { WebArticleRoute } from '../model/WebArticle';
import { BookListPage } from './BookListPage';
import { CloudDrivePage } from './CloudDrivePage';
import { CloudDriveAddPage } from './CloudDriveAddPage';
import { CloudDriveFilesPage } from './CloudDriveFilesPage';
import { CloudDriveRoute } from '../model/CloudDrive';
import { ReadingStatsPage } from './ReadingStatsPage';
import { SessionHistoryPage } from './SessionHistoryPage';
import { UnfavoritedHistoryPage } from './UnfavoritedHistoryPage';
import { PrivacyPage } from './PrivacyPage';
import { CompliancePage } from './CompliancePage';
import { OpenSourcePage } from './OpenSourcePage';
import { BlockMorePage } from './BlockMorePage';
import { DownloadManagerPage } from './DownloadManagerPage';
import { LogManagementPage } from './LogManagementPage';
import { ComicReaderPage } from './ComicReaderPage';
import { ReaderPage } from './ReaderPage';
import { SearchPage } from './SearchPage';
import { RuleSourcePage } from './RuleSourcePage';
import { RuleSourceNoticePage } from './RuleSourceNoticePage';
import { RuleSourceLoginPage } from './RuleSourceLoginPage';
import { RuleSourceEditPage } from './RuleSourceEditPage';
import { RuleSourceDebugPage } from './RuleSourceDebugPage';
import { RuleSourcePanelPage } from './RuleSourcePanelPage';
import { TextReaderRouteParams } from '../model/TextReading';
import { RankingReaderTransition } from '../utils/RankingReaderTransition';
import { ShelfCollectionPage } from './ShelfCollectionPage';
import { ShelfCollectionRoute } from '../model/ShelfCollection';
import { ShelfReaderOpenSurface } from '../components/ShelfReaderOpenSurface';
import { ShelfReaderOpenState, ShelfReaderRouteParams } from '../utils/ShelfReaderTransition';
import { RuleSourceLoginRouteParams } from '../model/RuleSourceLogin';
import { LocalRuleBrowserLoginCoordinator } from '../service/rulesource/LocalRuleBrowserLoginCoordinator';
import { emitter } from '@kit.BasicServicesKit';
import { EVT_WIDGET_ROUTE, KEY_WIDGET_ROUTE, WidgetRoute } from '../entryability/EntryAbility';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { HdsCompat } from '../utils/HdsCompat';
import { AppTheme, AppMotion, AppCurve } from '../theme/Theme';
import { ProfileMenuDestination } from '../components/ProfileMenuDestination';
import { ImmersiveCircleButton } from '../components/ImmersiveCircleButton';
import { WindowUtils } from '../utils/WindowUtils';
import { JianjianCompanionComponent } from '../components/JianjianCompanionComponent';
import { JianjianAiSettingsPage } from './JianjianAiSettingsPage';
import { JianjianAiConfigPage } from './JianjianAiConfigPage';
import { JianjianSettingsPage } from './JianjianSettingsPage';
import { JianjianPromptSettingsPage } from './JianjianPromptSettingsPage';
import { JianjianChatPage } from './JianjianChatPage';
import { JianjianCompanionService } from '../service/JianjianCompanionService';
import { JianjianCareService } from '../service/JianjianCareService';
import { ReadingJourneyService } from '../service/ReadingJourneyService';
import { EVT_USAGE_STATS_UPDATED, StatsService } from '../service/StatsService';
import { JianjianChatRoute, JianjianAiConfigRoute } from '../model/JianjianAi';
import { GeneralSettings } from '../model/GeneralSettings';
import { EVT_JIANJIAN_COMPANION_CHANGED } from '../service/PreferenceService';
import { PlatformCompat } from '../utils/PlatformCompat';
import { ReadingExcerptPage } from './ReadingExcerptPage';
import { ReadingExcerptDetailPage } from './ReadingExcerptDetailPage';
import { ReadingExcerptRoute } from '../model/ReadingExcerptRoute';
import { ReadingExcerpt } from '../model/ReadingExcerpt';
import { AdaptiveLayout } from '../utils/AdaptiveLayout';
import { Book } from '../model/Book';
import { PhysicalBookCover } from '../components/PhysicalBookCover';
import { BookRatingBadge } from '../components/BookRatingBadge';
import { BookMetadataPolicy } from '../utils/BookMetadataPolicy';
import { SearchCache } from '../utils/SearchCache';
import { LocalImportRouteParams } from '../utils/FileOpenRouting';
import { RuleSourceImportQueue } from '../service/rulesource/RuleSourceImportQueue';
import {
  BookOneShotPayload,
  NavigationOneShotRunner,
  OneShotLayoutCallback,
  OneShotRect,
  OneShotTransitionCoordinator,
  OneShotTransitionIds
} from '../utils/OneShotTransition';

interface WidgetRouteEvent {
  target: string;
  bookId: string;
  fileType?: string;
  ts?: number;
}

@Entry
@ComponentV2
struct Index {
  private gate: WebEngineGate = WebEngineGate.instance;
  @Local hiCarState: HiCarState = HiCarService.instance.state;
  private hiCarBackHandler: (() => boolean) | undefined = undefined;
  private manualCarBackHandler: (() => boolean) | undefined = undefined;
  @Local showStartupSplash: boolean = !AppStorage.get<boolean>('startupSplashShown');
  @Local companionEnabled: boolean = GeneralSettings.current.jianjianCompanionEnabled;
  private readonly companionChangedListener: () => void = (): void => {
    this.getUIContext().runScopedTask((): void => {
      this.companionEnabled = GeneralSettings.current.jianjianCompanionEnabled;
      if (this.companionEnabled) this.companionTemporarilyHidden = false;
    });
  };
  @Local companionActive: boolean = true;
  @Local companionRoute: string = '';
  @Local companionQuiet: boolean = false;
  @Local companionTemporarilyHidden: boolean = false;
  @Local navStack: NavPathStack = new NavPathStack();
  @Local profileStack: NavPathStack = new NavPathStack();
  @Local profileVisible: boolean = false;
  @Local profileCentered: boolean = false;
  @Local profileRoot: boolean = false;
  @Local navigationWidth: number = 0;
  @Local parallelNavigation: boolean = false;
  @Local playerRenderGroup: boolean = false;
  @Local playerOpacity: number = 0;
  @Local navigationBackdropColor: ResourceColor = AppTheme.Background;
  @Local searchTransitionProgress: number = 0;
  @Local searchTransitionReady: boolean = false;
  @Local rankingReaderVeil: number = 0;
  @Local rankingReaderOpacity: number = 1;
  @Local playerDragState: PlayerDragState = PlayerDragTransition.getInstance().state;
  @Local playerPreview: PlayerPreviewController | undefined = undefined;
  @Local navigationEnabled: boolean = true;
  @Local homeCoveredByDetail: boolean = false;
  /**
   * 详情页正文滚动控制器。交给详情 NavDestination 的 bindToScrollable，
   * HDS 才能按滚动量在顶栏绘制沉浸渐变模糊（详情页顶栏的光感就靠这一条）。
   */
  @Local detailScroller: Scroller = new Scroller();
  /**
   * 详情页刷新状态。
   * HDS 标题栏内容是一次性渲染的独立子树，详情页把状态写进 DetailTitleBarState
   * 并不会让标题栏里的组件重新 build，所以这里镜像一份 @Local：
   * 桥上的 @Trace 一变就改这个值，Index 重新 build → titleBar 的 stackBuilder 重跑 → 图标刷新。
   */
  @Local titleBarBridge: DetailTitleBarState = DetailTitleBarState.get();
  @Local detailRefreshing: boolean = false;
  @Local detailRefreshBusy: boolean = true;
  @Local detailToolsVisible: boolean = false;
  @Local detailHistoryLabel: Resource | null = null;
  @Local detailTitlePadding: number = 16;
  @Local detailTitleOpacity: number = 0;
  @Local detailDestinationOpacity: number = 1;
  @Local detailStatusBarColor: string = WindowUtils.isDarkMode() ? '#FFFFFFFF' : '#FF000000';
  private detailStatusBarColorListener: () => void = (): void => {
    this.detailStatusBarColor = WindowUtils.isDarkMode() ? '#FFFFFFFF' : '#FF000000';
  };
  @Local detailEntryDeferred: boolean = false;
  private detailEntryHandler: ((complete: boolean) => void) | undefined = undefined;
  private widgetSubscribed: boolean = false;
  @Local companionCarePulse: number = 0;
  @Local goalReached: boolean = false;
  private readingSince: number = 0;
  private readonly checkReadingGoal = (event: emitter.EventData): void => {
    if (!this.careEligible() || !event.data) return;
    const seconds = Number(event.data.seconds);
    const hidden = ReadingJourneyService.hiddenBooks();
    if (!(seconds > 0) || hidden.has(String(event.data.bookId))) return;
    const stats = StatsService.getCachedStatsBundle(7, hidden);
    if (!stats) return;
    const goal = GeneralSettings.current.jianjianGoalMinutes * 60;
    const today = stats.summary.todaySeconds;
    if (today >= goal && today - seconds < goal) this.showCare(true);
  };
  private careTimer: number = -1;
  private careForegroundSince: number = 0;
  private homeBackHandler: (() => boolean) | undefined = undefined;
  private statsBackHandler: (() => boolean) | undefined = undefined;
  private historyBackHandler: (() => boolean) | undefined = undefined;
  private homeShownHandler: (() => void) | undefined = undefined;
  /** 已消费过的路由 ts，避免冷启动时 AppStorage + emitter 两条路径同时触发同一个 push */
  private lastConsumedRouteTs: number = 0;
  private browserLoginOpener: (route: RuleSourceLoginRouteParams) => void = (route: RuleSourceLoginRouteParams): void => {
    this.activeStack().pushPathByName('ruleSourceLogin', route);
  };

  private navigationBackdropFor(destinationName: string): ResourceColor {
    if (destinationName === 'sessionHistory') return $r('app.color.session_journal_paper');
    return AppTheme.Background;
  }

  private applyImageMemoryLimits(): void {
    if (!PlatformCompat.supports(23)) return;
    try {
      const ui = this.getUIContext();
      ui.setImageCacheCount(4);
      ui.setImageRawDataCacheSize(8 * 1024 * 1024);
    } catch (_error) { /* ignore */ }
  }

  aboutToAppear(): void {
    this.applyImageMemoryLimits();
    WindowUtils.addReaderColorListener(this.detailStatusBarColorListener);
    AppStorage.setOrCreate<boolean>('startupSplashShown', true);
    if (this.hiCarState.carWindow) this.showStartupSplash = false;
    this.companionEnabled = GeneralSettings.current.jianjianCompanionEnabled;
    emitter.on(EVT_JIANJIAN_COMPANION_CHANGED, this.companionChangedListener);
    emitter.on(EVT_USAGE_STATS_UPDATED, this.checkReadingGoal);
    // 详情页顶栏（HDS 标题栏内容）不是本组件的常规子树，收不到外部 @ObservedV2 的刷新，
    // 只能由这里在被通知后改自己的 @Local，重跑 titleBar 的 stackBuilder 来刷新。
    this.titleBarBridge.onChanged = (): void => {
      this.detailRefreshing = this.titleBarBridge.refreshing;
      this.detailRefreshBusy = this.titleBarBridge.refreshBusy;
      this.detailToolsVisible = this.titleBarBridge.toolsVisible;
      this.detailHistoryLabel = this.titleBarBridge.historyLabel;
      this.detailTitlePadding = this.titleBarBridge.horizontalPadding;
    };
    // 首页常驻原生 NavBar；只切换布局，不搬移/重建首页和目的页。
    this.navStack.setInterception({
      willShow: (): void => { this.updateNavigationLayout(); },
      didShow: (): void => {
        this.updateNavigationLayout();
        this.syncReaderWindowMode();
      }
    });
    this.profileStack.setInterception({
      willShow: (): void => this.updateNavigationLayout(),
      didShow: (): void => {
        this.profileVisible = this.profileStack.size() > 0;
        this.updateNavigationLayout();
        this.syncReaderWindowMode();
      }
    });
    LocalRuleBrowserLoginCoordinator.bindNavigation(this.browserLoginOpener);

    this.consumePendingWidgetRoute();
    if (!this.widgetSubscribed) {
      emitter.on(EVT_WIDGET_ROUTE, (data) => {
        const ev = data.data as WidgetRouteEvent | undefined;
        if (!ev) return;
        // 同一次卡片点击会走 AppStorage（冷启动） + emitter（热启动）两条路径，
        // 用 ts 去重，避免同一份 want 被压栈两次产生空白页 / 重叠 PlayerPage。
        const ts = ev.ts ?? 0;
        if (ts > 0 && ts === this.lastConsumedRouteTs) return;
        this.lastConsumedRouteTs = ts;
        AppStorage.setOrCreate<WidgetRoute | undefined>(KEY_WIDGET_ROUTE, undefined);
        this.handleWidgetRoute(ev.target, ev.bookId, ev.fileType ?? '');
      });
      this.widgetSubscribed = true;
    }
  }

  aboutToDisappear(): void {
    WindowUtils.removeReaderColorListener(this.detailStatusBarColorListener);
    this.stopNightCare();
    emitter.off(EVT_JIANJIAN_COMPANION_CHANGED, this.companionChangedListener);
    emitter.off(EVT_USAGE_STATS_UPDATED, this.checkReadingGoal);
    LocalRuleBrowserLoginCoordinator.unbindNavigation(this.browserLoginOpener);
    if (this.widgetSubscribed) {
      try {
        emitter.off(EVT_WIDGET_ROUTE);
      } catch (_e) { /* ignore */ }
      this.widgetSubscribed = false;
    }
  }

  onPageShow(): void {
    this.applyImageMemoryLimits();
    this.companionActive = true;
    this.startNightCare();
    const pending = AppStorage.get<WidgetRoute>(KEY_WIDGET_ROUTE);
    if (pending?.target === 'pluginImport') this.consumePendingWidgetRoute();
  }

  onPageHide(): void {
    this.showStartupSplash = false;
    this.companionActive = false;
    this.stopNightCare();
    PlayerDragTransition.getInstance().cancel();
  }

  private startNightCare(): void {
    this.stopNightCare();
    this.careForegroundSince = Date.now();
    this.readingSince = this.careForegroundSince;
    this.careTimer = setInterval((): void => {
      if (this.careEligible() && (this.companionRoute === 'reader' || this.companionRoute === 'comicReader') &&
        Date.now() - this.readingSince >= 45 * 60000) {
        this.readingSince = Date.now();
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.jianjian_long_read'), duration: 5000 });
      } else {
        this.checkNightCare();
      }
    }, 30000);
  }

  private stopNightCare(): void {
    if (this.careTimer !== -1) clearInterval(this.careTimer);
    this.careTimer = -1;
    this.careForegroundSince = 0;
  }

  private careEligible(): boolean {
    return !this.hiCarState.carWindow && this.companionRoute !== 'hicar' &&
      this.companionActive && this.companionEnabled && !this.companionTemporarilyHidden &&
      !this.showStartupSplash &&
      !['ruleSourceLogin', 'jianjianSettings', 'jianjianAiSettings', 'jianjianAiConfig',
        'jianjianPromptSettings'].includes(this.companionRoute);
  }

  private nightCareEligible(): boolean {
    return this.careEligible() && GeneralSettings.current.jianjianNightCareEnabled &&
      this.careForegroundSince > 0 && Date.now() - this.careForegroundSince >= 30000;
  }

  private async checkNightCare(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context || !this.nightCareEligible()) return;
    if (!await JianjianCareService.claim(context, new Date(), (): boolean => this.nightCareEligible())) return;
    this.showCare(false);
  }

  private showCare(goal: boolean): void {
    if (this.companionQuiet) {
      this.getUIContext().getPromptAction().showToast({ message: goal ? $r('app.string.jianjian_goal_hit') :
        $r('app.string.jianjian_night_toast'), duration: 5000 });
    } else {
      this.goalReached = goal;
      this.companionCarePulse++;
    }
  }

  private activeStack(): NavPathStack {
    return this.profileVisible ? this.profileStack : this.navStack;
  }

  private closeTabDetail(): void {
    if (this.parallelNavigation && this.navStack.getAllPathName().includes('detail')) {
      this.navStack.clear(false);
    }
  }

  private openProfileMenu(name: string): void {
    if (this.navigationWidth < 720) {
      this.navStack.pushPathByName(name, '');
      return;
    }
    this.profileStack.clear(false);
    this.profileStack.pushPathByName(name, '', false);
    this.profileVisible = true;
    this.updateNavigationLayout();
  }

  private closeProfileMenu(): void {
    this.getUIContext().animateTo({
      duration: 200,
      curve: Curve.EaseInOut,
      onFinish: (): void => { this.profileStack.clear(false); }
    }, (): void => {
      this.profileVisible = false;
    });
  }

  private updateNavigationLayout(): void {
    const paths: string[] = this.activeStack().getAllPathName();
    if (this.profileVisible && paths.length > 0) {
      this.profileCentered = AdaptiveLayout.navigationUsesColumns(this.navigationWidth, paths);
      this.profileRoot = this.profileCentered && paths.length === 1;
    }
    const route = paths.length > 0 ? paths[paths.length - 1] : '';
    if (route !== this.companionRoute) this.readingSince = Date.now();
    this.companionRoute = route;
    this.companionQuiet = this.companionRoute === 'hicar' || JianjianCompanionService.quietRoute(this.companionRoute);
    this.parallelNavigation = AdaptiveLayout.navigationUsesColumns(
      this.navigationWidth, this.navStack.getAllPathName());
    if (this.parallelNavigation || this.navStack.size() === 0) this.homeCoveredByDetail = false;
  }

  onBackPress(): boolean {
    if (this.hiCarState.carWindow) {
      if (this.hiCarBackHandler?.()) return true;
      HiCarService.instance.minimize();
      return true;
    }
    if (this.playerDragState.previewing && !this.playerDragState.settling) {
      PlayerDragTransition.getInstance().cancel();
      return true;
    }
    if (this.profileVisible || this.navStack.size() > 0) return false;
    if (this.homeBackHandler?.()) return true;
    if (PlatformCompat.desktopWindow) {
      WindowUtils.minimize();
      return true;
    }
    // 根页返回仅移到后台，保留首页状态。
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.moveAbilityToBackground();
      return true;
    } catch (e) {
      console.error(`[Index] moveAbilityToBackground error: ${e}`);
      return false;
    }
  }

  private resolveParam(param: object | null | undefined, key: string): string {
    // 首页搜索等无参入口会传入 null，必须在读取关键词等字段前返回默认值。
    if (param === null || param === undefined || typeof param === 'string') return '';
    const r = param as Record<string, Object>;
    const v = r[key];
    return typeof v === 'string' ? v : '';
  }

  private syncReaderWindowMode(): void {
    // onHidden 也会在退后台触发；阅读路由仍在栈顶时保留系统栏和安全区。
    const paths: string[] = this.activeStack().getAllPathName();
    const route = !this.hiCarState.carWindow && paths.length > 0 ? paths[paths.length - 1] : '';
    WindowUtils.setReaderActive(route === 'reader' || route === 'comicReader', route === 'reader');
  }

  private async openThemePackage(uri: string): Promise<void> {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    if (context) {
      try {
        const draft: ThemeDraft = await ThemePackageService.importUri(context, uri);
        this.navStack.pushPathByName('themeEditor', new ThemeEditorRoute(draft.document.id, draft));
      } catch (_error) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.theme_editor_failed') });
      }
    }
  }

  /** EntryAbility.onCreate 写入路由后,Index 首次挂载时消费一次 */
  private consumePendingWidgetRoute(): void {
    const r = AppStorage.get<WidgetRoute>(KEY_WIDGET_ROUTE);
    if (!r) return;
    AppStorage.setOrCreate<WidgetRoute | undefined>(KEY_WIDGET_ROUTE, undefined);
    this.lastConsumedRouteTs = r.ts ?? 0;
    this.handleWidgetRoute(r.target, r.bookId ?? '', r.fileType ?? '');
  }

  private handleWidgetRoute(target: string, bookId: string, fileType: string = ''): void {
    if (target !== 'home' && target !== 'resume') this.showStartupSplash = false;
    if (target === 'continuationPlayer') {
      const paths = this.navStack.getAllPathName();
      if (paths[paths.length - 1] === 'player') {
        this.navStack.replacePath({ name: 'player', param: bookId }, false);
      } else {
        this.navStack.pushPathByName('player', bookId, false);
      }
      return;
    }
    if (target === 'themeImport') {
      this.openThemePackage(bookId);
      return;
    }
    if (target === 'pluginImport') {
      RuleSourceImportQueue.plugins.open(this.activeStack(), bookId, fileType);
      return;
    }
    if (target === 'fontImport') {
      this.navStack.pushPathByName('fontManagement', new LocalImportRouteParams(bookId, fileType), false);
      return;
    }
    if (target === 'localBookImport') {
      this.navStack.pushPathByName('import', new LocalImportRouteParams(bookId, fileType), false);
      return;
    }
    if (target === 'ruleSourceImport') {
      RuleSourceImportQueue.getInstance().open(this.navStack, bookId);
      return;
    }
    if (target === 'shelfPlayer') {
      const paths = this.navStack.getAllPathName();
      const playback = PlaybackStore.getInstance();
      const current = playback.isCurrentBook(bookId);
      if (current && !playback.isPlayingNow()) AudioService.getInstance().play();
      const params: string | PlayerStartParams = current ? bookId : new PlayerStartParams(bookId);
      if (paths[paths.length - 1] === 'player') {
        this.navStack.replacePath({ name: 'player', param: params }, false);
      } else {
        this.navStack.pushPathByName('player', params, false);
      }
      return;
    }
    if (target === 'resume') {
      // 软拉起:对齐控制中心交互——只把应用拉到前台,
      // 用户停留在哪个页就保留哪个页,不强制跳到 PlayerPage。
      return;
    }
    if (target === 'player') {
      if (bookId && bookId.length > 0) {
        // 外部续播重复到达时不再压入第二份播放页。
        const cur = this.navStack.getAllPathName();
        if (cur && cur.length > 0 && cur[cur.length - 1] === 'player') return;
        // 首页迁入 NavBar 后不能再依赖旧 geometryTransition 自动匹配封面。
        // 等首帧布局，沿用从底部播控展开的效果，并记录当前窗口里的实际起点。
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
          const paths = this.navStack.getAllPathName();
          if (paths.length > 0 && paths[paths.length - 1] === 'player') return;
          if (paths.length === 0) {
            const transition = PlayerDragTransition.getInstance();
            const origin = transition.capture(this.getUIContext());
            if (origin !== undefined && transition.beginTap(origin)) {
              this.openMiniPlayer(bookId);
              return;
            }
          }
          this.navStack.pushPathByName('player', bookId);
        }));
      }
      // 无 bookId 时停在主页,避免黑屏
    } else if (target === 'reader' || target === 'comicReader') {
      if (!bookId) return;
      const paths = this.navStack.getAllPathName();
      const last = paths.length - 1;
      if (last >= 0 && paths[last] === target) {
        this.navStack.replacePath({ name: target, param: TextReaderRouteParams.of(bookId) }, false);
        return;
      }
      this.navStack.pushPathByName(target, TextReaderRouteParams.of(bookId), false);
    } else if (target === 'detail') {
      if (bookId) this.navStack.pushPathByName('detail', bookId, false);
    } else if (target === 'downloads') {
      const cur = this.navStack.getAllPathName();
      if (cur && cur.length > 0 && cur[cur.length - 1] === 'downloads') return;
      this.navStack.pushPathByName('downloads', null, false);
    }
    // target === 'home' 默认停在 Tab,不需要跳转
  }

  @Local collectionRouteActive: boolean = false;
  private collectionBackHandler: (() => boolean) | undefined = undefined;

  private oneShotNavigationTransition(from: NavContentInfo, to: NavContentInfo,
    operation: NavigationOperation): NavigationAnimatedTransition | undefined {
    const mediaPage: string = (operation === NavigationOperation.POP ? to.name : from.name) ?? '';
    const backdropPage: string = (operation === NavigationOperation.POP ? to.name : from.name) ?? '';
    if (backdropPage !== 'player') this.navigationBackdropColor = this.navigationBackdropFor(backdropPage);
    const opensDetail: boolean = operation === NavigationOperation.PUSH && to.name === 'detail';
    const closesDetail: boolean = operation === NavigationOperation.POP && from.name === 'detail';
    if ((opensDetail || closesDetail) &&
      (mediaPage === 'player' || mediaPage === 'reader' || mediaPage === 'comicReader')) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      return this.detailFadeTransition(opensDetail);
    }
    if (operation === NavigationOperation.PUSH && to.name === 'search') {
      OneShotTransitionCoordinator.getInstance().discardPending();
      return this.searchFadeTransition(true);
    }
    if (operation === NavigationOperation.POP && from.name === 'search') {
      return this.searchFadeTransition(false);
    }
    if (operation === NavigationOperation.POP && (to.index === -1 || to.name === 'shelfCollection') &&
      (from.name === 'reader' || from.name === 'comicReader') && from.param instanceof ShelfReaderRouteParams) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      return from.param.opening.navigationTransition(this.getUIContext(), false);
    }
    if (operation === NavigationOperation.POP && to.index === -1 &&
      from.param instanceof TextReaderRouteParams &&
      RankingReaderTransition.canReturn(from.name ?? '', from.param.bookId)) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      return this.rankingReaderReturnTransition(from.param.bookId);
    }
    if (operation === NavigationOperation.PUSH && (to.name === 'reader' || to.name === 'comicReader') &&
      to.param instanceof ShelfReaderRouteParams && to.param.opening.active) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      return to.param.opening.navigationTransition(this.getUIContext());
    }
    if (operation === NavigationOperation.POP && from.name === 'player') {
      const drag = PlayerDragTransition.getInstance();
      const dismissInProgress: boolean = drag.state.dismissing || drag.state.settling;
      if (!dismissInProgress && this.navStack.size() !== 0 && !drag.canReturnTo(to.name ?? '')) {
        return this.playerFadeTransition(false);
      }
      let interrupted = false;
      let finished: boolean = false;
      const animation: NavigationAnimatedTransition = {
        timeout: 1800,
        transition: (proxy: NavigationTransitionProxy): void => {
          this.navigationEnabled = from.param instanceof MiniPlayerRoute;
          this.playerRenderGroup = false;
          this.playerOpacity = 1;
          PlayerEntryDecider.markLeaving();
          // 来源页始终可见，松手时直接读取落点，沿用当前手势位置。
          const origin = dismissInProgress ? drag.captureReturnTarget(this.getUIContext())
            : drag.prepareReturn(this.getUIContext());
          if (origin?.sourceNodeId === 'mini-player-bar') {
            this.navigationEnabled = true;
            drag.startMiniReturn(this.getUIContext(), origin, (takenOver: boolean): void => {
              if (finished) return;
              interrupted = takenOver;
              proxy.finishTransition();
            });
            return;
          }
          this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
            if (finished) return;
            this.getUIContext().animateTo({
              curve: AppCurve.PlayerCollapse,
              onFinish: (): void => {
                if (!finished) proxy.finishTransition();
              }
            }, (): void => {
              if (origin === undefined) this.playerOpacity = 0;
              else drag.collapseToBar(origin, false);
            });
            // 正文先收起，封面落位后再结束导航。
            this.getUIContext().animateTo({ duration: AppMotion.Fast, curve: AppCurve.Accelerate },
              (): void => { this.playerDragState.contentOpacity = 0; });
          }));
        },
        onTransitionEnd: (): void => {
          finished = true;
          if (interrupted) return;
          drag.complete();
          drag.clearReturnTarget();
          this.playerOpacity = 0;
          this.navigationEnabled = true;
        }
      };
      return animation;
    }
    if (operation === NavigationOperation.PUSH && to.name === 'player' && this.playerDragState.active) {
      const drag = PlayerDragTransition.getInstance();
      if (drag.state.previewing && drag.state.settling) drag.resumeTap();
      let expandingMini = false;
      let finished: boolean = false;
      const animation: NavigationAnimatedTransition = {
        timeout: 1400,
        transition: (proxy: NavigationTransitionProxy): void => {
          // 展开期间保留真实首页和播放页手势，详情封面沿用原转场。
          this.navigationEnabled = drag.state.sourceNodeId === 'mini-player-bar';
          this.playerOpacity = 1;
          this.playerRenderGroup = false;
          const prepared = to.param instanceof MiniPlayerRoute ? to.param.page : undefined;
          if (prepared && prepared.cover && prepared.viewport) {
            expandingMini = true;
            drag.startMiniExpansion(this.getUIContext(), prepared.cover, prepared.viewport, (): void => {
              if (!finished) proxy.finishTransition();
            });
            return;
          }
          // 目标封面属于刚创建的子树，必须等布局提交后读取；零尺寸不能作为动画终点。
          this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
            if (finished) return;
            this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
              if (finished) return;
              const viewport = PlayerDragTransition.measure(this.getUIContext(), 'player-drag-surface');
              const cover = PlayerDragTransition.measure(this.getUIContext(), 'player-page-cover');
              if (!viewport.isValid() || !cover.isValid()) {
                this.playerOpacity = 0;
                drag.complete();
                this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
                  if (finished) return;
                  this.getUIContext().animateTo({ duration: AppMotion.Base, curve: AppCurve.Decelerate,
                    onFinish: (): void => { if (!finished) proxy.finishTransition(); }
                  }, (): void => { this.playerOpacity = 1; });
                }));
                return;
              }
              console.info(`[PlayerTransition] target cover=${cover.leftPx},${cover.topPx},` +
                `${cover.widthPx},${cover.heightPx}`);
              if (drag.state.sourceNodeId === 'mini-player-bar') {
                expandingMini = true;
                drag.startMiniExpansion(this.getUIContext(), cover, viewport, (): void => {
                  if (!finished) proxy.finishTransition();
                });
                return;
              }
              this.getUIContext().animateTo({ curve: AppCurve.PlayerExpand,
                onFinish: (): void => {
                  if (finished) return;
                  // 正式封面先提交可见帧，再移除运动封面，避免释放快照与出图之间闪空。
                  this.playerDragState.coverRevealed = true;
                  this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
                    if (finished) return;
                    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
                      if (!finished) proxy.finishTransition();
                    }));
                  }));
                }
              }, (): void => { drag.expandToPlayer(cover, viewport); });
              this.getUIContext().animateTo({ duration: AppMotion.Base,
                delay: this.playerDragState.contentOpacity > 0.1 ? 0 : 60, curve: AppCurve.Decelerate }, (): void => {
                this.playerDragState.contentOpacity = 1;
              });
            }));
          }));
        },
        onTransitionEnd: (success: boolean): void => {
          finished = true;
          if (!expandingMini || !success) drag.complete();
          this.navigationEnabled = true;
          this.playerOpacity = 1;
          this.playerRenderGroup = false;
          if (success) PlayerEntryDecider.markEntered();
          else PlayerEntryDecider.markLeaving();
        }
      };
      return animation;
    }
    const toName = to.name ?? '';
    if (operation === NavigationOperation.PUSH && toName === 'player') {
      PlayerDragTransition.getInstance().clearReturnTarget();
      return this.playerFadeTransition(true);
    }
    if (operation === NavigationOperation.POP && from.name === 'player') {
      return this.playerFadeTransition(false);
    }
    // 全宽播放器已在上方按窗口实际坐标处理。
    if (this.navigationWidth >= 720) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      // 根页进出双栏会改变 NavBar/目的页宽度；不能叠加目的页的百分比平移动画。
      // Navigation 级转场优先于 ProfileMenuDestination，自行完成后只提交最终布局。
      const destinationName: string = from.index === -1 ? (to.name ?? '') : (from.name ?? '');
      if ((from.index === -1 || to.index === -1) &&
        AdaptiveLayout.navigationUsesColumns(this.navigationWidth, [destinationName])) {
        const transition: NavigationAnimatedTransition = {
          transition: (proxy: NavigationTransitionProxy): void => { proxy.finishTransition(); }
        };
        return transition;
      }
      // 同一分栏内的跳转及沉浸页保留原有转场。
      return undefined;
    }
    const coordinator = OneShotTransitionCoordinator.getInstance();
    if (!coordinator.canHandle(from, to, operation)) {
      if (operation === NavigationOperation.PUSH && toName !== 'detail') coordinator.discardPending();
      return undefined;
    }
    const animatedTransition: NavigationAnimatedTransition = {
      timeout: 2400,
      onTransitionEnd: (success: boolean): void => {
        this.navigationEnabled = true;
        if (!success) console.warn('[Index] advanced one-shot transition did not finish successfully');
      },
      transition: (transitionProxy: NavigationTransitionProxy): void => {
        this.navigationEnabled = false;
        coordinator.run(operation, from, to, transitionProxy);
      }
    };
    return animatedTransition;
  }

  /** 正文原地淡白，由满屏详情卡接力收回；卡片恢复完成才结束导航。 */
  private rankingReaderReturnTransition(bookId: string): NavigationAnimatedTransition {
    let finished: boolean = false;
    const animation: NavigationAnimatedTransition = {
      timeout: 1400,
      transition: (proxy: NavigationTransitionProxy): void => {
        this.navigationEnabled = false;
        this.rankingReaderVeil = 0;
        this.rankingReaderOpacity = 1;
        RankingReaderTransition.prepareClose(bookId, (): void => {
          if (!finished) proxy.finishTransition();
        });
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
          if (finished) return;
          this.getUIContext().animateTo({ duration: AppMotion.Fast, curve: AppCurve.Decelerate,
            onFinish: (): void => {
              if (finished) return;
              this.rankingReaderOpacity = 0;
              RankingReaderTransition.beginClose(bookId);
            }
          }, (): void => { this.rankingReaderVeil = 1; });
        }));
      },
      onTransitionEnd: (success: boolean): void => {
        finished = true;
        this.rankingReaderVeil = 0;
        this.rankingReaderOpacity = 1;
        this.navigationEnabled = true;
        if (!success) RankingReaderTransition.cancelClose(bookId);
      }
    };
    return animation;
  }

  @Builder
  private rankingReaderReturnVeil() {
    Column().width('100%').height('100%').backgroundColor(AppTheme.Surface)
      .opacity(this.rankingReaderVeil).zIndex(1)
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
        [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }

  private detailFadeTransition(isPush: boolean): NavigationAnimatedTransition {
    this.detailDestinationOpacity = isPush ? 0 : 1;
    const animation: NavigationAnimatedTransition = {
      transition: (proxy: NavigationTransitionProxy): void => {
        this.navigationEnabled = false;
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
          // 标题和正文先在透明目的页内就位，再由整页透明度完成交接。
          this.detailEntryHandler?.(false);
          this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
            this.getUIContext().animateTo({ duration: isPush ? 300 : 240, curve: Curve.EaseInOut,
              onFinish: (): void => { proxy.finishTransition(); }
            }, (): void => { this.detailDestinationOpacity = isPush ? 1 : 0; });
          }));
        }));
      },
      onTransitionEnd: (): void => {
        this.detailDestinationOpacity = 1;
        this.navigationEnabled = true;
      }
    };
    return animation;
  }

  private searchFadeTransition(isPush: boolean): NavigationAnimatedTransition {
    this.searchTransitionProgress = isPush ? 0 : 1;
    this.searchTransitionReady = false;
    const animation: NavigationAnimatedTransition = {
      transition: (proxy: NavigationTransitionProxy): void => {
        this.navigationEnabled = false;
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
          this.getUIContext().animateTo({ duration: isPush ? 480 : 380,
            curve: Curve.EaseInOut,
            onFinish: (): void => { proxy.finishTransition(); }
          }, (): void => { this.searchTransitionProgress = isPush ? 1 : 0; });
        }));
      },
      onTransitionEnd: (): void => {
        // 出场后保留透明起点，让下一次创建的搜索页直接衔接淡入。
        this.searchTransitionProgress = isPush ? 1 : 0;
        this.searchTransitionReady = isPush;
        this.navigationEnabled = true;
      }
    };
    return animation;
  }

  private playerFadeTransition(isPush: boolean): NavigationAnimatedTransition {
    // 转场创建时准备首帧透明度，让来源页自然衔接播放页。
    this.playerOpacity = isPush ? 0 : 1;
    this.playerRenderGroup = true;
    let finished: boolean = false;
    const animation: NavigationAnimatedTransition = {
      timeout: 1400,
      transition: (proxy: NavigationTransitionProxy): void => {
        this.navigationEnabled = false;
        // 无可见来源时保留原有淡入淡出，不凭空添加新的滑动方向。
        console.info(`[PlayerTransition] ${isPush ? 'open' : 'close'} without visible source`);
        this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
          if (finished) return;
          this.getUIContext().animateTo({ duration: 400, curve: Curve.EaseInOut,
            onFinish: (): void => { if (!finished) proxy.finishTransition(); }
          }, (): void => { this.playerOpacity = isPush ? 1 : 0; });
        }));
      },
      onTransitionEnd: (success: boolean): void => {
        finished = true;
        // 出场后保留透明起点，让下次打开的播放页从首帧接续淡入。
        this.playerOpacity = isPush ? 1 : 0;
        this.playerRenderGroup = false;
        this.navigationEnabled = true;
        if (isPush && success) PlayerEntryDecider.markEntered();
      }
    };
    return animation;
  }

  /**
   * 详情页标题栏承载返回、换源、分组、阅听记录与刷新。
   * 只能放在这里——按钮要在 HDS 标题栏内部才既不被模糊盖住、又能点得动，
   * 而按钮的刷新状态/动作由详情页通过 DetailTitleBarState 单例同步（组件自己订阅 @Trace）。
   */
  @Builder
  detailTitleBarContent(stack: NavPathStack) {
    Row() {
      DetailTitleBarActions({
        onBack: (): void => {
          if (!DetailBackInterceptor.consume()) stack.pop();
        },
        refreshing: this.detailRefreshing,
        refreshBusy: this.detailRefreshBusy,
        toolsVisible: this.detailToolsVisible,
        historyLabel: this.detailHistoryLabel,
        horizontalPadding: this.detailTitlePadding
      })
    }
    .width('100%')
    // HDS 标题栏独立于正文子树，必须显式参与同一段退场动画。
    .opacity(this.detailTitleOpacity)
    .hitTestBehavior(this.detailTitleOpacity > 0 ? HitTestMode.Transparent : HitTestMode.None)
  }

  @Builder
  routerMap(name: string, param: object) {
    this.buildRoute(name, param, this.navStack)
  }

  @Builder
  profileRouterMap(name: string, param: object) {
    this.buildRoute(name, param, this.profileStack)
  }

  @Builder
  buildRoute(name: string, param: object, stack: NavPathStack) {
    if (name === 'shelfCollection' && param instanceof ShelfCollectionRoute) {
      NavDestination() {
        ShelfCollectionPage({ route: param, navStack: stack, active: this.collectionRouteActive,
          onBackHandlerChange: (handler: (() => boolean) | undefined): void => { this.collectionBackHandler = handler; } })
      }.hideTitleBar(true).mode(NavDestinationMode.DIALOG).backgroundColor(Color.Transparent)
        .onBackPressed((): boolean => this.collectionBackHandler?.() ?? false)
        .onShown((): void => { this.collectionRouteActive = true; })
        .onHidden((): void => { this.collectionRouteActive = false; })
        .systemTransition(NavigationSystemTransitionType.NONE)
    } else if (name === 'detail') {
      HdsNavDestination() {
        DetailPageWrapper({
          navStack: stack,
          bookId: param as Object as string,
          contentScroller: this.detailScroller,
          allowCoverTransition: this.navigationWidth < 720,
          onEntryHandlerChange: (handler: ((complete: boolean) => void) | undefined): void => {
            this.detailEntryHandler = handler;
          },
          onContentOpacityChange: (value: number): void => { this.detailTitleOpacity = value; },
          onTransitionStarted: (isPush: boolean, coversHomeImmediately: boolean): void => {
            this.detailEntryDeferred = isPush;
            if (isPush) this.detailTitleOpacity = 0;
            this.homeCoveredByDetail = isPush && coversHomeImmediately && !this.parallelNavigation;
          },
          onSurfaceExpanded: (): void => {
            this.homeCoveredByDetail = !this.parallelNavigation;
          },
          onTransitionFinished: (): void => {
            this.detailEntryDeferred = false;
            this.navigationEnabled = true;
          }
        })
      }
      // 顶栏不能用 hideTitleBar 关掉：HDS 标题栏是详情页唯一能出「沉浸光感」的载体。
      // 详情页属于 NavDestination，AppMaterial / systemMaterial 在这类页面里根本不绘制，
      // 只有 HDS 的 scrollEffect（IMMERSIVE_GRADIENT_BLUR）会随正文上滑在顶部画渐变模糊。
      //
      // 返回/收藏按钮必须放在标题栏内容里，不能由 BookDetailPage 自己画：
      // 实测 dumpLayout，TitleBar 的 zIndex=2 高于 NavDestinationContent，且会阻塞兄弟节点，
      // 页面自己画的顶栏会被模糊盖成灰影、并且完全点不动。
      // 按钮状态（收藏态）通过 DetailTitleBarState 这个 @ObservedV2 单例从详情页同步过来。
      .titleBar({
        avoidLayoutSafeArea: true,
        content: {
          stackBuilder: (): void => { this.detailTitleBarContent(stack) }
        },
        style: {
          scrollEffectOpts: {
            scrollEffectType: HdsCompat.scrollEffect
          },
          // 初态与滚动态都保持透明背景：模糊由系统按滚动量叠加，背景色会盖住效果。
          originalStyle: {
            backgroundStyle: { backgroundColor: Color.Transparent }
          },
          scrollEffectStyle: {
            backgroundStyle: { backgroundColor: Color.Transparent }
          },
          thermoCtrl: true
        }
      })
      .titleMode(HdsNavDestinationTitleMode.MINI)
      .hideBackButton(true)
      .bindToScrollable([this.detailScroller])
      .systemBarStyle(
        { statusBarContentColor: this.detailStatusBarColor },
        { statusBarContentColor: this.detailStatusBarColor }
      )
      .backgroundColor(Color.Transparent)
      .opacity(this.detailDestinationOpacity)
      // 目录/换源弹层打开时，返回键先关弹层而不是退整页
      .onBackPressed((): boolean => DetailBackInterceptor.consume())
      .onShown((): void => {
        this.detailEntryHandler?.(true);
        if (!this.detailEntryDeferred) {
          this.detailTitleOpacity = 1;
          this.homeCoveredByDetail = !this.parallelNavigation;
        }
      })
      .onHidden((): void => { this.detailTitleOpacity = 0; })
      // 所有详情转场只由根 Navigation 接管，无封面时由 wrapper 降级淡入。
      // 不再叠加 NavDestination.customTransition，否则整页淡入会和封面动画同时运行。
      .systemTransition(NavigationSystemTransitionType.NONE)
    } else if (name === 'player') {
      NavDestination() {
        if (param instanceof MiniPlayerRoute && param.page) {
          NodeContainer(param.page).width('100%').height('100%')
        } else {
          PlayerPageWrapper({ navStack: stack, param: param instanceof MiniPlayerRoute ? param.bookId : param,
            deferEntry: this.playerDragState.active })
        }
      }
      // 所有入口都在原页面上展开，下拉时直接透出原页面及其滚动位置。
      .mode(NavDestinationMode.DIALOG)
      .hideTitleBar(true)
      .onWillAppear((): void => {
        // 挂载前准备首帧；淡入时整页合成，保持封面与深色遮罩的层次。
        this.playerOpacity = this.playerDragState.active ? 1 : 0;
        this.playerRenderGroup = !this.playerDragState.active;
      })
      .onShown((): void => {
        this.playerOpacity = 1;
        this.playerRenderGroup = false;
      })
      // 播放页统一由根 Navigation 调度，避免叠加默认转场和共享元素自动配对。
      .systemTransition(NavigationSystemTransitionType.NONE)
      // 抽屉(章节/定时/跳过)打开时,右滑/返回先关抽屉而不是退整页
      .onBackPressed((): boolean => {
        if (PlayerDragTransition.getInstance().cancel()) return true;
        if (PlayerBackInterceptor.consume()) return true;
        PlayerDragTransition.getInstance().finishMiniExpansion();
        PlayerEntryDecider.markLeaving();
        stack.pop();
        return true;
      })
      .backgroundColor(this.playerDragState.active ? Color.Transparent : '#000000')
      .hitTestBehavior(this.playerDragState.returningToMini ? HitTestMode.None : HitTestMode.Default)
      .renderGroup(this.playerRenderGroup)
      .opacity(this.playerDragState.active ? 1 : this.playerOpacity)
    } else if (name === 'comicReader') {
      NavDestination() {
        Stack() {
          ComicReaderPageWrapper({ navStack: stack,
            companionActive: this.careEligible() && this.companionRoute === 'comicReader',
            params: param instanceof TextReaderRouteParams ? param : new TextReaderRouteParams() })
          this.rankingReaderReturnVeil()
        }.width('100%').height('100%')
      }.hideTitleBar(true)
      .backgroundColor(param instanceof ShelfReaderRouteParams ? Color.Transparent : '#121212')
      .opacity(this.rankingReaderOpacity)
      .onShown((): void => { this.syncReaderWindowMode(); WindowUtils.setReaderStatusBarLight(true); })
      .onHidden((): void => { this.syncReaderWindowMode(); })
      .systemTransition(param instanceof ShelfReaderRouteParams || (param instanceof TextReaderRouteParams &&
        RankingReaderTransition.canReturn('comicReader', param.bookId)) ?
        NavigationSystemTransitionType.NONE : NavigationSystemTransitionType.SLIDE_RIGHT)
    } else if (name === 'reader') {
      NavDestination() {
        Stack() {
          ReaderPageWrapper({ navStack: stack, param: param as Object,
            companionActive: this.careEligible() && this.companionRoute === 'reader' })
          this.rankingReaderReturnVeil()
        }.width('100%').height('100%')
      }
      .hideTitleBar(true)
      .backgroundColor(param instanceof ShelfReaderRouteParams ? Color.Transparent : '#F5F2EA')
      .opacity(this.rankingReaderOpacity)
      .onShown((): void => this.syncReaderWindowMode())
      .onHidden((): void => this.syncReaderWindowMode())
      .systemTransition(param instanceof ShelfReaderRouteParams || (param instanceof TextReaderRouteParams &&
        RankingReaderTransition.canReturn('reader', param.bookId)) ?
        NavigationSystemTransitionType.NONE : NavigationSystemTransitionType.SLIDE_RIGHT)
    } else if (name === 'search') {
      SearchPage({ navStack: stack, initialKeyword: this.resolveParam(param, 'keyword'),
        searchTransitionProgress: this.searchTransitionProgress, entryTransitionReady: this.searchTransitionReady })
    } else if (name === 'achievements') {
      AchievementPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
    } else if (name === 'medalDetail' && param instanceof MedalDefinition) {
      MedalDetailPage({ navStack: stack, medal: param })
    } else if (name === 'account') {
      AccountPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
    } else if (name === 'settings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot,
        pageBackground: $r('app.color.primary_page_background'), useThemeBackground: false }) {
        SettingsPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
      }
    } else if (name === 'jianjianSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        JianjianSettingsPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot,
          active: this.companionActive && this.companionRoute === 'jianjianSettings' })
      }
    } else if (name === 'jianjianPromptSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        JianjianPromptSettingsPage({ navStack: stack })
      }
    } else if (name === 'jianjianAiSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        JianjianAiSettingsPage({ navStack: stack,
          active: this.companionActive && this.companionRoute === 'jianjianAiSettings' })
      }
    } else if (name === 'jianjianAiConfig') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        JianjianAiConfigPage({ navStack: stack,
          configId: param instanceof JianjianAiConfigRoute ? param.configId : 0,
          active: this.companionActive && this.companionRoute === 'jianjianAiConfig' })
      }
    } else if (name === 'jianjianChat') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        JianjianChatPage({ navStack: stack,
          route: param instanceof JianjianChatRoute ? param : new JianjianChatRoute(),
          active: this.companionActive && this.companionRoute === 'jianjianChat' })
      }
    } else if (name === 'readingExcerpts') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        ReadingExcerptPage({ navStack: stack,
          route: param instanceof ReadingExcerptRoute ? param : new ReadingExcerptRoute() })
      }
    } else if (name === 'readingExcerptDetail') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        ReadingExcerptDetailPage({ navStack: stack,
          excerpt: param instanceof ReadingExcerpt ? param : new ReadingExcerpt() })
      }
    } else if (name === 'readingSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        ReadingSettingsPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
      }
    } else if (name === 'speechDisplaySettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        SpeechDisplaySettingsPage({ navStack: stack })
      }
    } else if (name === 'dialogueHighlightSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        DialogueHighlightSettingsPage({ navStack: stack })
      }
    } else if (name === 'speechSynthesisSettings') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        SpeechSynthesisSettingsPage({ navStack: stack })
      }
    } else if (name === 'roleSpeechSettings') {
      RoleSpeechSettingsPage({ navStack: stack,
        book: param instanceof RoleSpeechBook ? param : new RoleSpeechBook() })
    } else if (name === 'qyPanel' && param instanceof QyPanelRoute) {
      ProfileMenuDestination({ pageBackground: AppTheme.SettingsBackground,
        onPageShown: (): void => param.onVisibility(true), onPageHidden: (): void => param.onVisibility(false),
        onBackRequested: (): boolean => param.onBack() }) {
        QyPanelPage({ navStack: stack, route: param })
      }
    } else if (name === 'openPluginDetail' && typeof param === 'string') {
      ProfileMenuDestination({ pageBackground: AppTheme.SettingsBackground }) {
        OpenPluginDetailPage({ navStack: stack, pluginId: param })
      }
    } else if (name === 'openPluginAccount' && typeof param === 'string') {
      ProfileMenuDestination({ pageBackground: AppTheme.SettingsBackground }) {
        OpenPluginAccountPage({ navStack: stack, pluginId: param })
      }
    } else if (name === 'openPlugin' && param instanceof PluginRoute) {
      ProfileMenuDestination({ pageBackground: AppTheme.SettingsBackground }) {
        OpenPluginPage({ navStack: stack, route: param })
      }
    } else if (name === 'aiModelSettings' || name === 'pluginManagement') {
      PluginManagementPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
    } else if (name === 'shengqiaoAccount') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        ShengqiaoAccountPage({ navStack: stack })
      }
    } else if (name === 'shengqiaoDebug') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        ShengqiaoDebugPage({ navStack: stack })
      }
    } else if (name === 'fontManagement') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        FontManagementPage({ navStack: stack, importFileUri: this.resolveParam(param, 'uri') })
      }
    } else if (name === 'voiceManagement') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        VoiceManagementPage({ navStack: stack })
      }
    } else if (name === 'membershipSubscription') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        if (MembershipState.featureEnabled) {
          MembershipSubscriptionPage({ navStack: stack })
        } else {
          MembershipPage({ navStack: stack })
        }
      }
    } else if (name === 'themeEditor') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        ThemeEditorPage({ navStack: stack, themeId: param instanceof ThemeEditorRoute ? param.themeId : 'default',
          importedDraft: param instanceof ThemeEditorRoute ? param.draft : undefined })
      }
    } else if (name === 'membership' || name === 'appBackground') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        MembershipPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot, initialTab: name === 'appBackground' ? 1 : 0 })
      }
    } else if (name === 'ruleSources') {
      // RuleSourcePage 自带 ProfileMenuDestination：页内多级视图需拦截侧滑返回
      RuleSourcePage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
    } else if (name === 'ruleSourceNotice') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        RuleSourceNoticePage({ navStack: stack })
      }
    } else if (name === 'ruleSourceLogin') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        RuleSourceLoginPage({
          navStack: stack,
          route: param instanceof RuleSourceLoginRouteParams ?
            param : new RuleSourceLoginRouteParams()
        })
      }
    } else if (name === 'RuleSourceEditPage') {
      RuleSourceEditPage({
        navStack: stack,
        sourceUrl: param ? String((param as Record<string, string>).sourceUrl) : ''
      })
    } else if (name === 'RuleSourceDebugPage') {
      RuleSourceDebugPage({
        navStack: stack,
        sourceUrl: param ? String((param as Record<string, string>).sourceUrl) : ''
      })
    } else if (name === 'ruleSourceExplore' || name === 'ruleSourceLoginPanel') {
      RuleSourcePanelPage({ navStack: stack, sourceUrl: String(param), login: name === 'ruleSourceLoginPanel' })
    } else if (name === 'logs') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        LogManagementPage({ navStack: stack })
      }
    } else if (name === 'downloads') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: $r('sys.color.background_secondary') }) {
        DownloadManagerPage({ navStack: stack })
      }
    } else if (name === 'about') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        AboutPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot })
      }
    } else if (name === 'technicalSupport') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        TechnicalSupportPage({ navStack: stack })
      }
    } else if (name === 'guide') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        GuidePage({ navStack: stack })
      }
    } else if (name === 'guideDetail') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        GuidePage({ navStack: stack, topicId: String(param) })
      }
    } else if (name === 'cloudDrives') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        CloudDrivePage({ navStack: stack })
      }
    } else if (name === 'cloudDriveAdd') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        CloudDriveAddPage({ navStack: stack, mountId: typeof param === 'string' ? param : '' })
      }
    } else if (name === 'cloudDriveFiles') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        CloudDriveFilesPage({ navStack: stack, route: param instanceof CloudDriveRoute ? param : new CloudDriveRoute() })
      }
    } else if (name === 'bookListImport' || name === 'bookListExport') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot, pageBackground: AppTheme.SettingsBackground }) {
        BookListPage({ navStack: stack, profileRoot: stack === this.profileStack && this.profileRoot, exporting: name === 'bookListExport' })
      }
    } else if (name === 'import') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        ImportPage({
          profileRoot: stack === this.profileStack && this.profileRoot,
          navStack: stack,
          importFileUri: param ? this.resolveParam(param, 'uri') : '',
          importFileType: param ? this.resolveParam(param, 'fileType') : ''
        })
      }
    } else if (name === 'webArticle') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        WebArticlePage({
          navStack: stack,
          initialUrl: param instanceof WebArticleRoute ? param.url : this.resolveParam(param, 'url')
        })
      }
    } else if (name === 'stats') {
      NavDestination() {
        ReadingStatsPage({ navStack: stack,
          onBackHandlerChange: (handler: (() => boolean) | undefined): void => { this.statsBackHandler = handler; } })
      }
      .onBackPressed((): boolean => this.statsBackHandler?.() ?? false)
      .hideTitleBar(true)
      .backgroundColor($r('sys.color.background_primary'))
      .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    } else if (name === 'sessionHistory') {
      SessionHistoryPage({ navStack: stack, bookIds: this.resolveParam(param, 'bookIds') })
    } else if (name === 'unfavoriteHistory') {
      NavDestination() {
        UnfavoritedHistoryPage({ navStack: stack,
          onBackHandlerChange: (handler: (() => boolean) | undefined): void => { this.historyBackHandler = handler; } })
      }
      .onBackPressed((): boolean => this.historyBackHandler?.() ?? false)
      .hideTitleBar(true)
      .backgroundColor($r('sys.color.background_primary'))
      .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    } else if (name === 'hicar') {
      NavDestination() {
        HiCarPage({ onExit: (): void => { stack.pop(); },
          onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
            this.manualCarBackHandler = handler;
          } })
      }.hideTitleBar(true).backgroundColor('#10151D')
        .onBackPressed((): boolean => this.manualCarBackHandler?.() ?? false)
    } else if (name === 'privacy') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        PrivacyPage({ navStack: stack })
      }
    } else if (name === 'compliance') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        CompliancePage({ navStack: stack })
      }
    } else if (name === 'openSource') {
      ProfileMenuDestination({ centeredRoot: stack === this.profileStack && this.profileRoot }) {
        OpenSourcePage({ navStack: stack })
      }
    } else if (name === 'blockMore') {
      BlockMorePageWrapper({ navStack: stack, param: param })
    }
  }

  @Monitor('playerDragState.previewBookId')
  private preparePlayerNode(): void {
    const bookId = this.playerDragState.previewBookId;
    this.playerPreview = bookId.length > 0 ? new PlayerPreviewController(this.navStack, bookId) : undefined;
  }

  @Monitor('hiCarState.carWindow')
  private dismissStartupForCarWindow(): void {
    if (this.hiCarState.carWindow) this.showStartupSplash = false;
  }

  private openMiniPlayer(bookId: string): void {
    const preview = this.playerPreview;
    const node = preview?.bookId === bookId ? preview.takePage() : undefined;
    this.navStack.pushPathByName('player', new MiniPlayerRoute(bookId, node));
  }

  private updatePlayerPreviewTarget(preview: PlayerPreviewController): void {
    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
      this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
        const drag = PlayerDragTransition.getInstance();
        if (this.playerPreview !== preview || !preview.page) return;
        const cover = PlayerDragTransition.measure(this.getUIContext(), 'player-preview-cover');
        const viewport = PlayerDragTransition.measure(this.getUIContext(), 'player-preview-surface');
        if (cover.isValid() && viewport.isValid()) {
          preview.page.cover = cover;
          preview.page.viewport = viewport;
          drag.setPreviewTarget(cover, viewport);
        }
      }));
    }));
  }

  build() {
    Stack() {
    if (this.hiCarState.carWindow) {
      HiCarPage({ onExit: (): void => HiCarService.instance.minimize(),
        onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
          this.hiCarBackHandler = handler;
        } })
    } else {
    Navigation(this.navStack) {
      MainPage({
        onOpenProfileMenu: (name: string): void => this.openProfileMenu(name),
        parallelNavigation: this.parallelNavigation,
        onCloseTabDetail: (): void => this.closeTabDetail(),
        navStack: this.navStack,
        contentActive: this.companionActive && (this.parallelNavigation || this.companionRoute.length === 0),
        allowPlayerDrag: this.navigationWidth < 720,
        onOpenMiniPlayer: (bookId: string): void => this.openMiniPlayer(bookId),
        onHomeShownHandlerChange: (handler: (() => void) | undefined): void => {
          this.homeShownHandler = handler;
        },
        onBackHandlerChange: (handler: (() => boolean) | undefined): void => {
          this.homeBackHandler = handler;
        }
      })
        .visibility(this.homeCoveredByDetail && !this.parallelNavigation ? Visibility.Hidden : Visibility.Visible)
    }
    .backgroundColor(this.navigationBackdropColor)
    .enabled(this.navigationEnabled)
    .onTouch((event: TouchEvent): void => {
      // 根节点保持挂载，HDS 迷你栏重建/手势竞争时也能收到触摸结束。
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        PlayerDragTransition.getInstance().releaseTouch(event.type === TouchType.Cancel);
      }
    })
    .navDestination(this.routerMap)
    .customNavContentTransition((from: NavContentInfo, to: NavContentInfo,
      operation: NavigationOperation): NavigationAnimatedTransition | undefined => {
      return this.oneShotNavigationTransition(from, to, operation);
    })
    .hideTitleBar(true)
    .mode(this.parallelNavigation ? NavigationMode.Split : NavigationMode.Stack)
    // 模式由路由和实际容器宽度决定，避免模式切换动画与页面转场争用布局。
    .enableModeChangeAnimation(false)
    .navBarWidth('42%')
    .navBarWidthRange([320, 440])
    .minContentWidth(400)
    .onNavBarStateChange((visible: boolean): void => {
      if (visible) {
        this.homeCoveredByDetail = false;
        this.homeShownHandler?.();
      }
    })
    .onSizeChange((_oldSize: SizeOptions, size: SizeOptions): void => {
      this.navigationWidth = Number(size.width);
      this.updateNavigationLayout();
    })
    .width('100%')
    .height('100%')
    .id(OneShotTransitionIds.ROOT_NAVIGATION)
    if (this.playerPreview) {
      ForEach([this.playerPreview], (preview: PlayerPreviewController): void => {
        NodeContainer(preview)
          .width('100%').height('100%')
          .zIndex(this.playerDragState.previewing ? 0 : -1)
          .visibility(this.playerDragState.previewing ||
            (this.playerDragState.previewPass === PlayerPreviewPass.Drawing && !this.playerDragState.active)
            ? Visibility.Visible : Visibility.Hidden)
          .enabled(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no-hide-descendants')
          .onAppear((): void => this.updatePlayerPreviewTarget(preview))
          .onSizeChange((): void => this.updatePlayerPreviewTarget(preview))
      }, (preview: PlayerPreviewController): string => preview.bookId)
    }
    }
    // Keep the rendering transport active when the home NavDestination is hidden.
    if (this.gate.purpose === 'fetch') {
      WebBookFetchRuntimeHost()
    }
    if (this.companionEnabled && !this.hiCarState.carWindow) {
      JianjianCompanionComponent({ active: this.companionActive && !this.companionQuiet && !this.companionTemporarilyHidden,
        carePulse: this.companionCarePulse, goalReached: this.goalReached,
        onOpen: (): void => { this.navStack.pushPathByName('jianjianChat', ''); },
        onNavigate: (route: string): void => { this.navStack.pushPathByName(route, ''); },
        onHide: (): void => {
          this.companionTemporarilyHidden = true;
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.jianjian_hidden_hint') });
        } })
        .visibility(this.companionQuiet || this.companionTemporarilyHidden ? Visibility.Hidden : Visibility.Visible)
        // 通用属性生成的全屏包装节点也必须透传，组件内部 Stack 的设置不会覆盖它。
        .hitTestBehavior(HitTestMode.Transparent)
    }
    if (this.profileVisible && !this.hiCarState.carWindow) {
      Stack() {
        Column()
          .width('100%').height('100%').backgroundColor('#66000000')
          .onClick((): void => this.closeProfileMenu())
        Stack({ alignContent: Alignment.TopEnd }) {
          Navigation(this.profileStack) {
          }
          .mode(NavigationMode.Stack)
          .hideTitleBar(true)
          .navDestination(this.profileRouterMap)
          .width('100%').height('100%')
          if (this.profileCentered) {
            ImmersiveCircleButton({ icon: $r('sys.symbol.xmark'), label: $r('app.string.common_close'),
              diameter: 32, iconSize: 16, useMaterial: false,
              onPress: (): void => this.closeProfileMenu() })
              .margin({ top: this.profileRoot ? 12 : 4, right: 16 })
          }
        }
        .width(this.profileCentered ? '86%' : '100%')
        .constraintSize({ maxWidth: this.profileCentered ? 680 : '100%' })
        .height(this.profileCentered ? '88%' : '100%')
        .backgroundColor(AppTheme.SettingsBackground)
        .borderRadius(this.profileCentered ? 24 : 0).clip(true)
        .hitTestBehavior(HitTestMode.Default)
      }.width('100%').height('100%')
      .transition(TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseInOut }))
    }
    if (this.showStartupSplash && !this.hiCarState.carWindow) {
      StartupSplash({
        onFinished: (): void => { this.showStartupSplash = false; }
      })
        .zIndex(10)
    }
    }.width('100%').height('100%')
  }
}

@ComponentV2
struct DetailPageWrapper {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param allowCoverTransition: boolean = true;
  @Param bookId: string = '';
  /** 由详情 NavDestination 的 bindToScrollable 共用，用来驱动顶栏沉浸渐变模糊。 */
  @Param contentScroller: Scroller = new Scroller();
  @Event onTransitionStarted: (isPush: boolean, coversHomeImmediately: boolean) => void = () => {};
  @Event onEntryHandlerChange: (handler: ((complete: boolean) => void) | undefined) => void = () => {};
  @Event onSurfaceExpanded: () => void = () => {};
  @Event onTransitionFinished: () => void = () => {};
  @Event onContentOpacityChange: (value: number) => void = () => {};
  @Local detailOpacity: number = 0;
  @Local coverHidden: boolean = false;
  @Local previewVisible: boolean = false;
  @Local previewX: number = 0;
  @Local previewY: number = 0;
  @Local previewBaseWidth: number = 1;
  @Local previewBaseHeight: number = 1;
  @Local previewScale: number = 1;
  @Local rowCoverBook: Book | undefined = undefined;
  @Local rowImageReady: boolean = false;
  @Local entryReady: boolean = false;
  @Local cardActive: boolean = false;
  @Local cardInset: number = 0;
  @Local cardHero: number = 1;
  @Local cardActions: number = 1;
  @Local cardCatalog: number = 1;
  @Local cardIntro: number = 1;
  private viewportWidth: number = 0;
  private viewportHeight: number = 0;
  private cardLeft: number = 0;
  private cardTop: number = 0;
  private cardWidth: number = 0;
  private cardHeight: number = 0;
  private targetRight: number = 0;
  private targetBottom: number = 0;
  private targetCenterY: number = 0;

  private payload: BookOneShotPayload | undefined = undefined;
  private snapshot: image.PixelMap | undefined = undefined;
  private running: boolean = false;
  private disposed: boolean = false;
  private watchdog: number = -1;
  private navigationRunner: NavigationOneShotRunner =
    (isPush: boolean, proxy: NavigationTransitionProxy): void => this.runTransition(isPush, proxy);

  aboutToAppear(): void {
    OneShotTransitionCoordinator.getInstance().register(this.bookId, this.navigationRunner);
    this.onEntryHandlerChange((complete: boolean): void => this.prepareDirectEntry(complete));
    if (!this.allowCoverTransition) {
      OneShotTransitionCoordinator.getInstance().discardPending();
      this.onTransitionStarted(true, true);
      this.setContentOpacity(1);
      this.entryReady = true;
      return;
    }
    const payload = OneShotTransitionCoordinator.getInstance().claim(this.bookId);
    if (payload === undefined ||
      (payload.snapshot === undefined && payload.sourceNodeId !== OneShotTransitionIds.STELLAR_COVER)) {
      this.onTransitionStarted(true, false);
      this.setContentOpacity(0);
      return;
    }
    this.payload = payload;
    this.onTransitionStarted(true, false);
    this.snapshot = payload.snapshot;
    this.setContentOpacity(0);
    this.coverHidden = true;
    this.previewVisible = false;
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.running = false;
    this.onEntryHandlerChange(undefined);
    this.clearWatchdog();
    this.onTransitionFinished();
    this.restoreSource();
    OneShotTransitionCoordinator.getInstance().unregister(this.bookId);
    OneShotTransitionCoordinator.releaseSnapshot(this.snapshot);
    this.snapshot = undefined;
  }

  private prepareDirectEntry(complete: boolean): void {
    if (this.running || (this.payload?.cardBook && !this.entryReady)) return;
    this.setContentOpacity(1);
    if (complete) {
      this.entryReady = true;
      this.onTransitionFinished();
    }
  }

  private clearWatchdog(): void {
    if (this.watchdog >= 0) clearTimeout(this.watchdog);
    this.watchdog = -1;
  }

  private setContentOpacity(value: number): void {
    this.detailOpacity = value;
    this.onContentOpacityChange(value);
  }

  private restoreSource(): void {
    const state = OneShotTransitionCoordinator.getInstance().coverState;
    if (state.hiddenSourceId === this.payload?.sourceNodeId) state.hiddenSourceId = '';
  }

  private measureRect(id: string): OneShotRect | undefined {
    return OneShotRect.measure(this.getUIContext(), id);
  }

  private applyRect(rect: OneShotRect, viewport: OneShotRect, scale: number = 1): void {
    const ui = this.getUIContext();
    this.previewX = ui.px2vp(rect.leftPx - viewport.leftPx + rect.widthPx * (1 - scale) / 2);
    this.previewY = ui.px2vp(rect.topPx - viewport.topPx + rect.heightPx * (1 - scale) / 2);
    this.previewScale = ui.px2vp(rect.widthPx) * scale / this.previewBaseWidth;
  }

  private afterLayout(action: () => void): void {
    // 用连续帧确认布局已提交，不等 onIdle：目录加载繁忙时可能连续多帧没有空闲时间。
    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
      if (this.disposed || !this.running) return;
      this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
        if (!this.disposed && this.running) action();
      }));
    }));
  }

  private finish(proxy: NavigationTransitionProxy, isPush: boolean): void {
    if (!this.running) return;
    this.running = false;
    this.clearWatchdog();
    this.onTransitionFinished();
    this.restoreSource();
    this.coverHidden = false;
    this.previewVisible = false;
    this.cardActive = false;
    this.setContentOpacity(isPush ? 1 : 0);
    if (isPush) this.onSurfaceExpanded();
    proxy.finishTransition();
    if (isPush) this.entryReady = true;
  }

  private runTransition(isPush: boolean, proxy: NavigationTransitionProxy): void {
    if (this.running || this.disposed) {
      this.onTransitionFinished();
      proxy.finishTransition();
      return;
    }
    this.running = true;
    this.onTransitionStarted(isPush, false);
    // 早于 Navigation 的 timeout 清理，布局未就绪/旋转/离屏也不能留下透明页面。
    this.watchdog = setTimeout((): void => this.finish(proxy, isPush), isPush ? 1800 : 1200);
    this.afterLayout((): void => this.prepareTransition(isPush, proxy));
  }

  private prepareTransition(isPush: boolean, proxy: NavigationTransitionProxy): void {
    const payload = this.payload;
    const viewport = this.measureRect(OneShotTransitionIds.DETAIL_SURFACE);
    const target = this.measureRect(OneShotTransitionIds.detailCover(this.bookId));
    if (payload === undefined || viewport === undefined || target === undefined) {
      this.fadeFallback(isPush, proxy);
      return;
    }
    if (isPush) payload.viewportRect = viewport;
    const stellar = payload.sourceNodeId === OneShotTransitionIds.STELLAR_COVER;
    const source = isPush || stellar ? payload.sourceRect : this.measureRect(payload.sourceNodeId);
    if (source === undefined || source.topPx + source.heightPx <= viewport.topPx ||
      source.topPx >= viewport.topPx + viewport.heightPx ||
      source.leftPx + source.widthPx <= viewport.leftPx || source.leftPx >= viewport.leftPx + viewport.widthPx ||
      (!isPush && (Math.abs(viewport.widthPx - payload.viewportRect.widthPx) > 2 ||
      Math.abs(viewport.heightPx - payload.viewportRect.heightPx) > 2))) {
      this.fadeFallback(isPush, proxy);
      return;
    }
    const useRowCover = stellar || payload.sourceNodeId.startsWith('home-row-') ||
      payload.sourceNodeId.startsWith('search-row-') ||
      (isPush && payload.sourceNodeId.startsWith('record-cover-'));
    this.rowCoverBook = useRowCover ?
      (isPush && !stellar ? payload.cardBook : SearchCache.get(this.bookId) ?? payload.cardBook) : undefined;
    this.rowImageReady = !this.rowCoverBook?.cover.startsWith('http');
    if (!isPush) {
      // 返回使用当前详情图片，避免详情刷新封面后倒退成进入前的截图。
      try {
        const snapshot = this.getUIContext().getComponentSnapshot().getSync(OneShotTransitionIds.detailCover(this.bookId));
        OneShotTransitionCoordinator.releaseSnapshot(this.snapshot);
        this.snapshot = snapshot;
      } catch (_error) {
        this.fadeFallback(false, proxy);
        return;
      }
    }
    console.info(`[OneShot] ${isPush ? 'push' : 'pop'} book=${this.bookId} source=${payload.sourceNodeId}` +
      ` rect=${source.leftPx},${source.topPx},${source.widthPx},${source.heightPx}`);
    const origin: OneShotRect = isPush ? source : target;
    this.previewBaseWidth = this.getUIContext().px2vp(origin.widthPx);
    this.previewBaseHeight = this.getUIContext().px2vp(origin.heightPx);
    this.applyRect(origin, viewport);
    if (payload.cardBook) this.prepareCard(isPush, source, target, viewport);
    this.previewVisible = true;
    // 返回时在同一帧用运动封面接替详情原封面，再启动位移。
    if (!isPush) this.coverHidden = true;
    this.afterLayout((): void => {
      if (isPush) this.coverHidden = true;
      OneShotTransitionCoordinator.getInstance().coverState.hiddenSourceId = payload.sourceNodeId;
      if (this.cardActive) {
        this.animateCard(isPush, source, target, viewport, proxy);
        return;
      }
      this.getUIContext().animateTo({ duration: isPush ? 320 : 260, curve: Curve.EaseInOut },
        (): void => { this.setContentOpacity(isPush ? 1 : 0); });
      this.getUIContext().animateTo({
        duration: isPush ? 420 : 350,
        curve: Curve.FastOutSlowIn,
        expectedFrameRateRange: { min: 60, max: 120, expected: 120 },
        onFinish: (): void => {
          if (!this.running || this.disposed) return;
          if (isPush) this.handoffCover(proxy);
          else {
            this.restoreSource();
            this.afterLayout((): void => this.finish(proxy, false));
          }
        }
      }, (): void => {
        // 整个书体共用一个缩放值，书脊、纸页与封面图保持原比例。
        this.applyRect(isPush ? target : source, viewport);
      });
    });
  }

  private prepareCard(isPush: boolean, source: OneShotRect, target: OneShotRect, viewport: OneShotRect): void {
    const ui = this.getUIContext();
    this.viewportWidth = ui.px2vp(viewport.widthPx);
    this.viewportHeight = ui.px2vp(viewport.heightPx);
    this.cardLeft = ui.px2vp(source.leftPx - viewport.leftPx) - 6;
    this.cardTop = ui.px2vp(source.topPx - viewport.topPx) - 6;
    this.cardWidth = ui.px2vp(source.widthPx) + 12;
    this.cardHeight = ui.px2vp(source.heightPx) + 12;
    this.targetRight = ui.px2vp(target.leftPx + target.widthPx - viewport.leftPx);
    this.targetBottom = ui.px2vp(target.topPx + target.heightPx - viewport.topPx);
    this.targetCenterY = ui.px2vp(target.centerYPx() - viewport.topPx);
    this.cardActive = true;
    this.cardInset = isPush ? 1 : 0;
    this.cardHero = isPush ? 0 : 1;
    this.cardActions = this.cardHero;
    this.cardCatalog = this.cardHero;
    this.cardIntro = this.cardHero;
  }

  // 打开与返回共用 380ms 时间线，返回先收起正文再露出来源页。
  private cardPhase(isPush: boolean, start: number, end: number, update: (value: number) => void,
    onFinish?: () => void): void {
    this.getUIContext().animateTo({
      delay: isPush ? start : 380 - end,
      duration: end - start,
      curve: Curve.EaseInOut,
      onFinish: onFinish
    }, (): void => update(isPush ? 1 : 0));
  }

  private animateCard(isPush: boolean, source: OneShotRect, target: OneShotRect,
    viewport: OneShotRect, proxy: NavigationTransitionProxy): void {
    this.cardPhase(isPush, 0, 68, (value: number): void => { this.detailOpacity = value; });
    this.cardPhase(isPush, 80, 230, (value: number): void => { this.cardInset = 1 - value; });
    this.cardPhase(isPush, 145, 291, (value: number): void => { this.cardHero = value; });
    this.cardPhase(isPush, 215, 338, (value: number): void => { this.onContentOpacityChange(value); });
    this.cardPhase(isPush, 220, 329, (value: number): void => { this.cardActions = value; });
    this.cardPhase(isPush, 238, 352, (value: number): void => { this.cardCatalog = value; });
    this.cardPhase(isPush, 257, 380, (value: number): void => { this.cardIntro = value; }, (): void => {
      if (isPush && this.running && !this.disposed) this.handoffCover(proxy);
    });
    const press = (): void => this.applyRect(source, viewport, 0.97);
    const ui = this.getUIContext();
    if (isPush) {
      ui.keyframeAnimateTo({}, [
        { duration: 80, curve: Curve.EaseInOut, event: press },
        { duration: 240, curve: Curve.FastOutSlowIn, event: (): void => this.applyRect(target, viewport) }
      ]);
    } else {
      ui.keyframeAnimateTo({
        onFinish: (): void => {
          if (!this.running || this.disposed) return;
          this.restoreSource();
          this.afterLayout((): void => this.finish(proxy, false));
        }
      }, [
        { duration: 300, curve: Curve.EaseInOut, event: press },
        { duration: 80, curve: Curve.EaseInOut, event: (): void => this.applyRect(source, viewport) }
      ]);
    }
  }

  private handoffCover(proxy: NavigationTransitionProxy): void {
    this.coverHidden = false;
    // 详情封面完成绘制后直接交接，运动封面保持完整清晰。
    this.afterLayout((): void => this.finish(proxy, true));
  }

  private fadeFallback(isPush: boolean, proxy: NavigationTransitionProxy): void {
    this.coverHidden = false;
    this.previewVisible = false;
    this.restoreSource();
    this.getUIContext().animateTo({
      duration: 200,
      curve: Curve.EaseOut,
      onFinish: (): void => this.finish(proxy, isPush)
    }, (): void => {
      this.setContentOpacity(isPush ? 1 : 0);
    });
  }

  @Builder
  private buildRowTransitionCover() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      // 按运动中的实际尺寸绘制书体，纸页、圆角与图片裁切和详情保持连续。
      PhysicalBookCover({ url: this.rowCoverBook!.cover, title: this.rowCoverBook!.title,
        author: this.rowCoverBook!.author, localPlaceholder: this.rowCoverBook!.id.startsWith('import_'),
        imgWidth: this.previewBaseWidth * this.previewScale,
        imgHeight: this.previewBaseHeight * this.previewScale, useFixedHeight: true, eagerLoad: true,
        onImageReady: (): void => { this.rowImageReady = true; } })
      if (this.payload?.sourceNodeId.startsWith('home-row-')) {
        BookRatingBadge({ rating: BookMetadataPolicy.rating(this.rowCoverBook!.rating, this.rowCoverBook!.category),
          coverWidth: this.previewBaseWidth * this.previewScale })
          .opacity(1 - this.cardHero)
      }
      // 用起点画面覆盖占位图，等真实封面绘制完成再交接。
      if (!this.rowImageReady && this.snapshot !== undefined) {
        Image(this.snapshot)
          .syncLoad(true)
          .width('100%').height('100%')
          .objectFit(ImageFit.Fill)
      }
    }
    .width(this.previewBaseWidth * this.previewScale)
    .height(this.previewBaseHeight * this.previewScale)
    .translate({ x: this.previewX, y: this.previewY })
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.cardActive) {
        Column().width('100%').height('100%').backgroundColor(AppTheme.Background)
          .opacity(0.48 * (1 - this.cardInset)).hitTestBehavior(HitTestMode.None)
      }
      // 内层固定为窗口尺寸，外层从书卡位置展开，文字保持正式字号与排版。
      Stack({ alignContent: Alignment.TopStart }) {
        BookDetailPage({ navStack: this.navStack, bookId: this.bookId,
          contentScroller: this.contentScroller, cardBook: this.payload?.cardBook,
          recordEntryCover: this.payload?.sourceNodeId.startsWith('record-cover-') ? this.snapshot : undefined,
          transitionCoverHidden: this.coverHidden, deferEntry: !this.entryReady,
          coverExpansion: this.payload !== undefined,
          heroReveal: this.cardHero, infoReveal: this.cardActions,
          bodyReveal: this.cardCatalog, introReveal: this.cardIntro,
          identityShiftX: this.cardActive ? this.previewX + this.previewBaseWidth * this.previewScale - this.targetRight : 0,
          identityShiftY: this.cardActive ? this.previewY + this.previewBaseHeight * this.previewScale / 2 - this.targetCenterY : 0,
          bodyShiftY: this.cardActive ? this.previewY + this.previewBaseHeight * this.previewScale - this.targetBottom : 0 })
          .width(this.cardActive ? this.viewportWidth : '100%')
          .height(this.cardActive ? this.viewportHeight : '100%')
          .translate({ x: -this.cardLeft * this.cardInset, y: -this.cardTop * this.cardInset })
          .opacity(this.detailOpacity)
      }
      .width(this.cardActive ? this.viewportWidth + (this.cardWidth - this.viewportWidth) * this.cardInset : '100%')
      .height(this.cardActive ? this.viewportHeight + (this.cardHeight - this.viewportHeight) * this.cardInset : '100%')
      .translate({ x: this.cardLeft * this.cardInset, y: this.cardTop * this.cardInset })
      .borderRadius(12 * this.cardInset)
      .renderFit(RenderFit.TOP_LEFT)
      .clip(this.cardActive)
      if (this.previewVisible) {
        if (this.rowCoverBook !== undefined) {
          this.buildRowTransitionCover()
        } else if (this.snapshot !== undefined) {
          Image(this.snapshot)
            .syncLoad(true)
            .width(this.previewBaseWidth).height(this.previewBaseHeight)
            .objectFit(ImageFit.Contain).autoResize(true)
            .interpolation(ImageInterpolation.Medium)
            .scale({ x: this.previewScale, y: this.previewScale, centerX: '0%', centerY: '0%' })
            .translate({ x: this.previewX, y: this.previewY })
            .hitTestBehavior(HitTestMode.None)
        }
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .id(OneShotTransitionIds.DETAIL_SURFACE)
  }
}

class MiniPlayerRoute {
  readonly bookId: string;
  readonly page: PreparedPlayerNode | undefined;

  constructor(bookId: string, page: PreparedPlayerNode | undefined) {
    this.bookId = bookId;
    this.page = page;
  }
}

@ObservedV2
class PlayerMount {
  @Trace previewOnly: boolean = true;
  readonly navStack: NavPathStack;
  readonly bookId: string;

  constructor(stack: NavPathStack, bookId: string) {
    this.navStack = stack;
    this.bookId = bookId;
  }
}

@Builder
function preparedPlayer(mount: PlayerMount) {
  PlayerPageWrapper({ navStack: mount.navStack, param: mount.bookId, deferEntry: true, mount: mount })
}

// 页面节点只构建一次。预览宿主交出节点后，生命周期由播放路由持有。
class PreparedPlayerNode extends NodeController {
  readonly mount: PlayerMount;
  readonly content: BuilderNode<[PlayerMount]>;
  cover: OneShotRect | undefined = undefined;
  viewport: OneShotRect | undefined = undefined;

  constructor(context: UIContext, stack: NavPathStack, bookId: string) {
    super();
    this.mount = new PlayerMount(stack, bookId);
    this.content = new BuilderNode<[PlayerMount]>(context);
    this.content.build(wrapBuilder<[PlayerMount]>(preparedPlayer), this.mount);
  }

  makeNode(_context: UIContext): FrameNode | null {
    return this.content.getFrameNode();
  }

  aboutToDisappear(): void {
    this.content.dispose();
  }
}

class PlayerPreviewController extends NodeController {
  private readonly stack: NavPathStack;
  readonly bookId: string;
  page: PreparedPlayerNode | undefined = undefined;

  constructor(stack: NavPathStack, bookId: string) {
    super();
    this.stack = stack;
    this.bookId = bookId;
  }

  makeNode(context: UIContext): FrameNode | null {
    if (!this.page && PlayerDragTransition.getInstance().state.previewBookId === this.bookId) {
      this.page = new PreparedPlayerNode(context, this.stack, this.bookId);
    }
    return this.page?.content.getFrameNode() ?? null;
  }

  takePage(): PreparedPlayerNode | undefined {
    const page = this.page;
    if (page) {
      this.page = undefined;
      this.rebuild();
      page.mount.previewOnly = false;
    }
    return page;
  }

  aboutToDisappear(): void {
    this.page?.content.dispose();
  }
}

@ComponentV2
struct PlayerPageWrapper {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param param: Object = '';
  @Param deferEntry: boolean = false;
  @Param mount: PlayerMount | undefined = undefined;
  private get previewOnly(): boolean {
    return this.mount?.previewOnly ?? false;
  }
  @Local dragState: PlayerDragState = PlayerDragTransition.getInstance().state;
  private draggingDismiss: boolean = false;

  private usesTransitionFrame(): boolean {
    return this.previewOnly || this.dragState.active;
  }

  private usesMiniFrame(): boolean {
    return this.usesTransitionFrame() && this.dragState.sourceNodeId === 'mini-player-bar' &&
      this.dragState.miniBarWidth > 0 && this.dragState.miniBarHeight > 0;
  }

  private usesExpansionBounds(): boolean {
    if (this.previewOnly && !this.dragState.active) {
      return this.dragState.previewPass === PlayerPreviewPass.Drawing;
    }
    return this.usesMiniFrame() && this.dragState.settling &&
      !this.dragState.previewing && !this.dragState.returningToMini;
  }

  private panelClip(): RectShape | undefined {
    if (!this.usesTransitionFrame() || this.usesExpansionBounds()) return undefined;
    return new RectShape({ width: this.dragState.frameWidth, height: this.dragState.frameHeight,
      radius: this.dragState.radius });
  }

  private readyCoverSource(source: string): ResourceStr {
    if (source.startsWith('/')) return `file://${source}`;
    if (source.startsWith('file://') || source.startsWith('http')) return source;
    return $rawfile(source);
  }

  @Builder
  private decodedTransitionCover(source: string, size: number) {
    // 仅接收播放页已解码成功的同源同尺寸图片，同步复用缓存，截图留在底层作兜底。
    Image(this.readyCoverSource(source))
      .width('100%').height('100%').objectFit(ImageFit.Cover)
      .sourceSize({ width: size, height: size })
      .syncLoad(true)
      .interpolation(ImageInterpolation.Medium)
      .draggable(false)
      .opacity(this.dragState.coverImageOpacity)
      .transition(TransitionEffect.IDENTITY)
      .onComplete((event) => {
        if (event?.loadingStatus !== 1 || !this.dragState.active ||
          this.dragState.coverSource !== source || this.dragState.coverDecodeSize !== size ||
          this.dragState.coverImageOpacity === 1) return;
        this.getUIContext().animateTo({ duration: 80, curve: Curve.Linear }, (): void => {
          this.dragState.coverImageOpacity = 1;
        });
      })
  }

  private resolveBookId(): string {
    if (this.param instanceof PlayerStartParams) return this.param.bookId;
    if (typeof this.param === 'string') return this.param as string;
    const r = this.param as Record<string, Object>;
    return (r['bookId'] as string) ?? '';
  }

  private resolveChapterId(): string {
    if (this.param instanceof PlayerStartParams) return this.param.chapterId;
    if (typeof this.param === 'string') return '';
    const r = this.param as Record<string, Object>;
    return (r['chapterId'] as string) ?? '';
  }

  private resolveProgressMs(): number {
    if (this.param instanceof PlayerStartParams) return 0;
    if (typeof this.param === 'string') return 0;
    const r = this.param as Record<string, Object>;
    const v = r['progressMs'];
    return typeof v === 'number' ? v : 0;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.usesMiniFrame()) {
          // 材质宿主只按原生栏尺寸布局，外层裁剪统一控制运动圆角。
          PlayerBarSurface({ surfaceWidth: this.dragState.miniBarWidth,
            surfaceHeight: this.dragState.miniBarHeight, surfaceRadius: 0 })
            .width(this.dragState.miniBarWidth).height(this.dragState.miniBarHeight)
            .scale({ x: this.dragState.frameWidth / this.dragState.miniBarWidth,
              y: this.dragState.frameHeight / this.dragState.miniBarHeight, centerX: 0, centerY: 0 })
            .opacity(this.dragState.compactOpacity)
            .hitTestBehavior(HitTestMode.None)
        }
        PlayerPage({
          navStack: this.navStack,
          bookId: this.resolveBookId(),
          deferEntry: this.deferEntry,
          previewOnly: this.previewOnly,
          resumeChapterId: this.resolveChapterId(),
          resumeProgressMs: this.resolveProgressMs(),
          startFromDetail: this.param instanceof PlayerStartParams
        })
          .width(this.usesTransitionFrame() ? this.dragState.viewportWidth : '100%')
          .height(this.usesTransitionFrame() ? this.dragState.viewportHeight : '100%')
          .translate({ x: this.usesTransitionFrame() ? -this.dragState.frameX : 0,
            y: this.usesTransitionFrame() ? -this.dragState.frameY : 0 })
          .opacity(this.usesTransitionFrame() ? this.dragState.contentOpacity : 1)
        if (this.usesMiniFrame()) {
          PlayerTransitionMiniBar()
            .width(this.dragState.miniBarWidth)
            .height(this.dragState.miniBarHeight)
            .position({ x: 0, y: 0 })
            .opacity(this.dragState.compactOpacity)
            .hitTestBehavior(HitTestMode.None)
        }
        if (this.usesTransitionFrame() && (this.dragState.snapshot !== undefined || this.dragState.coverSource.length > 0)) {
          Stack() {
            if (this.dragState.snapshot !== undefined) {
              Image(this.dragState.snapshot)
                .width('100%').height('100%').objectFit(ImageFit.Cover)
                .syncLoad(true)
            }
            if (this.dragState.coverSource.length > 0) {
              this.decodedTransitionCover(this.dragState.coverSource, this.dragState.coverDecodeSize)
            }
          }
            .width(this.usesMiniFrame() ? this.dragState.viewportWidth : this.dragState.coverWidth)
            .height(this.usesMiniFrame() ? this.dragState.viewportWidth : this.dragState.coverHeight)
            .position({ x: 0, y: 0 })
            .scale({ x: this.usesMiniFrame() ? this.dragState.coverWidth / this.dragState.viewportWidth : 1,
              y: this.usesMiniFrame() ? this.dragState.coverHeight / this.dragState.viewportWidth : 1,
              centerX: 0, centerY: 0 })
            .translate({ x: this.dragState.coverX - this.dragState.frameX,
              y: this.dragState.coverY - this.dragState.frameY })
            .borderRadius(this.usesMiniFrame() ?
              this.dragState.coverRadius * this.dragState.viewportWidth / this.dragState.coverWidth :
              this.dragState.coverRadius)
            .clip(true)
            .transition(TransitionEffect.IDENTITY)
            .hitTestBehavior(HitTestMode.None)
        }
      }
      // 自动展开由系统插值外框尺寸和圆角，正文保持视口尺寸；跟手与收起沿用实时裁剪。
      .width(this.usesMiniFrame() && !this.usesExpansionBounds() ? this.dragState.viewportWidth :
        this.usesTransitionFrame() ? this.dragState.frameWidth : '100%')
      .height(this.usesMiniFrame() && !this.usesExpansionBounds() ? this.dragState.viewportHeight :
        this.usesTransitionFrame() ? this.dragState.frameHeight : '100%')
      .translate({ x: this.usesTransitionFrame() ? this.dragState.frameX : 0,
        y: this.usesTransitionFrame() ? this.dragState.frameY : 0 })
      .scale({ x: 1 + 0.015 * this.dragState.barStretch, y: 1 - 0.01 * this.dragState.barStretch,
        centerX: this.dragState.frameWidth / 2, centerY: this.dragState.frameHeight / 2 })
      // HDS 底栏会采样上层背景，退场时不能留下随胶囊收缩的纯黑底板。
      .backgroundColor(this.usesTransitionFrame() ? Color.Transparent : '#000000')
      .borderRadius(this.usesExpansionBounds() ? this.dragState.radius : 0)
      .clipShape(this.panelClip())
      .clip(this.usesExpansionBounds())
    }
    .width('100%')
    .height('100%')
    .id(this.previewOnly ? 'player-preview-surface' : 'player-drag-surface')
    .backdropBlur((this.dragState.dismissing || this.dragState.returningToMini) ? 16 * this.dragState.contentOpacity : 0)
    .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 8 })
      .onActionStart((event: GestureEvent): void => {
        this.draggingDismiss = !this.previewOnly && (!this.dragState.active || this.dragState.settling) &&
          event.offsetY > 0;
        if (!this.draggingDismiss) return;
        const drag = PlayerDragTransition.getInstance();
        drag.beginDismissGesture(this.getUIContext(), event.offsetY,
          (): void => { this.navStack.pop(); },
          (finish: () => void): void => {
            if (this.dragState.sourceNodeId === 'mini-player-bar') {
              drag.settleMiniPlayer(this.getUIContext(), true);
              return;
            }
            this.getUIContext().animateTo({ curve: AppCurve.GestureSettle, onFinish: finish },
              (): void => drag.restoreDismiss());
          });
      })
      .onActionUpdate((event: GestureEvent): void => {
        if (this.draggingDismiss) PlayerDragTransition.getInstance().update(event.offsetY);
      })
      .onActionEnd((event: GestureEvent): void => {
        if (this.draggingDismiss) PlayerDragTransition.getInstance().end(event.offsetY, event.velocityY);
        this.draggingDismiss = false;
      })
      .onActionCancel((): void => {
        if (this.draggingDismiss) PlayerDragTransition.getInstance().cancel();
        this.draggingDismiss = false;
      }))
  }
}

@ComponentV2
struct BlockMorePageWrapper {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param param: Object = '';

  private str(key: string): string {
    if (typeof this.param === 'string') return '';
    const r = this.param as Record<string, Object>;
    const v = r[key];
    return typeof v === 'string' ? v : '';
  }

  build() {
    BlockMorePage({
      navStack: this.navStack,
      sourceUrl: this.str('sourceUrl'),
      sourceName: this.str('sourceName'),
      title: this.str('title'),
      moreUrl: this.str('moreUrl'),
      keyword: this.str('keyword')
    })
  }
}

@ComponentV2
struct ComicReaderPageWrapper {
  @Param companionActive: boolean = false;
  @Param navStack: NavPathStack = new NavPathStack();
  @Param params: TextReaderRouteParams = new TextReaderRouteParams();
  private inactiveOpening: ShelfReaderOpenState = new ShelfReaderOpenState();

  private openingState(): ShelfReaderOpenState {
    return this.params instanceof ShelfReaderRouteParams ? this.params.opening : this.inactiveOpening;
  }

  build() {
    ShelfReaderOpenSurface({ motion: this.openingState() }) {
      ComicReaderPage({ navStack: this.navStack, params: this.params, companionActive: this.companionActive })
    }
  }
}

@ComponentV2
struct ReaderPageWrapper {
  @Param companionActive: boolean = false;
  @Param navStack: NavPathStack = new NavPathStack();
  @Param param: Object = new TextReaderRouteParams();
  private inactiveOpening: ShelfReaderOpenState = new ShelfReaderOpenState();

  private openingState(): ShelfReaderOpenState {
    return this.param instanceof ShelfReaderRouteParams ? this.param.opening : this.inactiveOpening;
  }

  private resolveBookId(): string {
    if (this.param instanceof TextReaderRouteParams) return this.param.bookId;
    const value = this.param as Record<string, Object>;
    const bookId = value['bookId'];
    return typeof bookId === 'string' ? bookId : '';
  }

  private resolveResourceIndex(): number {
    if (this.param instanceof TextReaderRouteParams) return this.param.resourceIndex;
    const value = this.param as Record<string, Object>;
    const index = value['resourceIndex'];
    return typeof index === 'number' ? index : -1;
  }

  private resolveDomPos(): string {
    if (this.param instanceof TextReaderRouteParams) return this.param.domPos;
    const value = this.param as Record<string, Object>;
    const domPos = value['domPos'];
    return typeof domPos === 'string' ? domPos : '';
  }

  build() {
    ShelfReaderOpenSurface({ motion: this.openingState() }) {
      ReaderPage({
        companionActive: this.companionActive,
        navStack: this.navStack,
        bookId: this.resolveBookId(),
        targetResourceIndex: this.resolveResourceIndex(),
        targetDomPos: this.resolveDomPos()
      })
    }
  }
}

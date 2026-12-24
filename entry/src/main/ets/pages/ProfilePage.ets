import { ImmersiveCircleButton } from '../components/ImmersiveCircleButton';
import { AdaptiveLayout } from '../utils/AdaptiveLayout';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { MedalService } from '../service/MedalService';
import { HdsCompat } from '../utils/HdsCompat';
import { AppColor, AppRadius, AppSpace, AppFont, AppTheme, AppTitleBar } from '../theme/Theme';
import { CoverTheme } from '../theme/CoverTheme';
import { ThemeBackgroundComponent } from '../components/ThemeBackgroundComponent';
import { ThemeAvatarArtwork } from '../components/ThemeSceneArtwork';
import { WinterArtwork } from '../components/WinterArtwork';
import { AppBackgroundScene } from '../model/AppBackground';
import { ThemeButtonRole } from '../model/AppThemeVisual';
import { AppBackgroundService } from '../service/AppBackgroundService';
import { AppAppearance } from '../model/AppAppearance';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { WindowUtils } from '../utils/WindowUtils';
import { AuthService } from '../service/AuthService';
import { pasteboard } from '@kit.BasicServicesKit';
import { CommunityGroupService } from '../service/CommunityGroupService';
import { AccountAvatar } from '../components/AccountAvatar';
import { MembershipSubscriptionPage, MEMBERSHIP_BACKGROUND_TOP } from './MembershipSubscriptionPage';
import { MembershipState } from '../model/MembershipState';
import { MembershipBadge } from '../components/MembershipBadge';
import { MembershipService } from '../service/MembershipService';
import { VipFeatureBadge } from '../components/VipFeatureBadge';

class ProfileItem {
  icon: Resource;
  label: ResourceStr;
  id: string;
  iconBg: ResourceColor;
  subtitle: ResourceStr;

  constructor(icon: Resource, label: ResourceStr, id: string, iconBg: ResourceColor, subtitle: ResourceStr = '') {
    this.icon = icon;
    this.label = label;
    this.id = id;
    this.iconBg = iconBg;
    this.subtitle = subtitle;
  }
}

const MEDAL_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.medal'), $r('app.string.achievement_title'),
  'achievements', Color.Transparent);
const THEME_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.book'), $r('app.string.membership_title'),
  'membership', Color.Transparent);
const TRANSFER_ITEMS: ProfileItem[] = [
  new ProfileItem($r('sys.symbol.doc_text_badge_arrow_up'), $r('app.string.profile_local_import'), 'import', '#34C759'),
  new ProfileItem($r('sys.symbol.doc_text_badge_arrow_up'), $r('app.string.booklist_import'), 'bookListImport', '#69977A'),
  new ProfileItem($r('sys.symbol.doc_text'), $r('app.string.booklist_export'), 'bookListExport', '#4E8FC6')
];
const READING_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.book'), $r('app.string.reading_settings_title'),
  'readingSettings', '#4E8FC6');
const JIANJIAN_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.person_fill'), $r('app.string.jianjian_settings_title'),
  'jianjianSettings', '#D47D96');
const LAB_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.bookshelf'), $r('app.string.rule_source_title'),
  'ruleSources', '#C98B4B');
const MODEL_ITEM: ProfileItem = new ProfileItem($r('sys.symbol.square_grid_2x2'), $r('app.string.plugin_management'),
  'pluginManagement', '#69977A');
const SUPPORT_ITEMS: ProfileItem[] = [
  new ProfileItem($r('sys.symbol.qrcode'), $r('app.string.profile_wechat_title'), 'wechat', '#07C160',
    $r('app.string.profile_wechat_desc')),
  new ProfileItem($r('sys.symbol.person_2'), $r('app.string.profile_community_group'), 'community', '#D68F5A'),
  new ProfileItem($r('sys.symbol.info_circle'), $r('app.string.localized_about_page_002'), 'about', '#0A59F7')
];
const TILE_GAP: number = 10;
const ROW_INDENT: number = AppSpace.Md;
const MINI_TITLE_BAR_HEIGHT: number = 56;

@ComponentV2
export struct ProfilePage {
  @Local appearance: AppAppearance = AppAppearance.current;
  @Local appBackgrounds: AppBackgroundService = AppBackgroundService.instance;
  @Param navStack: NavPathStack = new NavPathStack();
  @Event onOpenMenu: (name: string) => void = () => {};
  @Param active: boolean = true;
  @Event onScrollerReady: (scroller: Scroller) => void = () => {};
  @Event onContentScroll: (offset: number, state: ScrollState) => void = () => {};
  @Local medalService: MedalService = MedalService.instance;
  @Local auth: AuthService = AuthService.instance;
  @Local membership: MembershipState = MembershipState.current;
  @Local showMembership: boolean = false;
  @Local compact: boolean = false;
  @Local profileHeight: number = 0;
  @Local accountHeight: number = 96;

  private scrollScroller: Scroller = new Scroller();
  private readonly profileTitleBarBuilder: CustomBuilder = (): void => this.buildProfileTitleBar();
  private alive: boolean = false;
  private servicesStarted: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.onScrollerReady(this.scrollScroller);
    this.startServices();
  }

  aboutToDisappear(): void { this.alive = false; }

  @Monitor('active')
  private startServices(): void {
    if (!this.alive || !this.active || this.servicesStarted) return;
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.servicesStarted = true;
      this.auth.restore(context);
      this.medalService.init(context).catch((error: Error): void => {
        console.warn(`[ProfilePage] medals unavailable: ${error.message}`);
      });
    }
  }

  private hasAppBackground(): boolean {
    if (AppTheme.resolve().packaged) return AppTheme.pageBackground('profile').mode !== 'theme';
    if (!this.appearance.useLegacyThemeOverrides) return false;
    return this.appBackgrounds.revision >= 0 &&
      this.appBackgrounds.resolve(AppBackgroundScene.Profile).preset !== 'theme';
  }

  private async openJianjianSettings(): Promise<void> {
    const entitled = await MembershipService.instance.hasCurrentEntitlement();
    if (this.alive) {
      if (entitled) {
        this.onOpenMenu('jianjianSettings');
      } else {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.membership_feature_required') });
        this.showMembership = true;
      }
    }
  }

  private onItemTap(id: string): void {
    if (id === 'jianjianSettings') {
      this.openJianjianSettings();
    } else if (id === 'hicar') {
      this.navStack.pushPathByName('hicar', '');
    } else if (id === 'wechat') {
      this.copyWechatName();
    } else if (id === 'community') {
      this.openCommunityGroup();
    } else {
      this.onOpenMenu(id);
    }
  }

  private copyWechatName(): void {
    try {
      const name = this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.profile_wechat_name').id);
      if (!name) return;
      pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, name)).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.profile_wechat_copied') });
      }).catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.profile_wechat_copy_failed') });
      });
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.profile_wechat_copy_failed') });
    }
  }

  private async openCommunityGroup(): Promise<void> {
    const opened = await CommunityGroupService.open(this.getUIContext().getHostContext());
    if (!opened) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.community_group_open_failed'),
        duration: 2000
      });
    }
  }

  @LocalBuilder
  private buildProfileTitleBar() {
    Row({ space: AppSpace.Sm }) {
      Text($r('app.string.bottom_tab_icon_profile')).fontSize(AppTitleBar.TabTitle).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.TextPrimary).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      ImmersiveCircleButton({ icon: $r('sys.symbol.gearshape'),
        themeButtonRole: ThemeButtonRole.ProfileSettings,
        label: $r('app.string.reader_settings'), diameter: AppTitleBar.ButtonSize, iconSize: AppTitleBar.IconSize,
        iconColor: AppTheme.IconPrimary,
        onPress: (): void => this.onItemTap('settings') })
        .id('profile-settings').flexShrink(0)
    }.width('100%').height(MINI_TITLE_BAR_HEIGHT)
      .padding({ left: AppSpace.Md, right: AppSpace.Md })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ThemeBackgroundComponent({ appScene: AppBackgroundScene.Profile })

      HdsNavigation() {
        Scroll(this.scrollScroller) {
          Column({ space: AppSpace.Md }) {
            this.buildAccountCard()
            this.buildMenu()
          }
          .width('100%')
          .padding({
            left: AppSpace.Md,
            right: AppSpace.Md,
            top: AppTheme.sceneTop('profile', this.profileHeight,
              WindowUtils.getStatusBarHeightVp() + MINI_TITLE_BAR_HEIGHT + AppSpace.Sm),
            bottom: WindowUtils.getFloatingTabBottomVp()
          })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
          this.compact = AdaptiveLayout.isCompact(Number(current.width), Number(current.height));
          this.profileHeight = Number(current.height);
        })
        .onDidScroll((_x: number, y: number, state: ScrollState): void => this.onContentScroll(y, state))
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor(Color.Transparent)
        .align(Alignment.Top)
      }
      .mode(NavigationMode.Stack)
      .titleBar({
        avoidLayoutSafeArea: true,
        content: {
          stackBuilder: this.profileTitleBarBuilder
        },
        style: {
          scrollEffectOpts: {
            scrollEffectType: HdsCompat.scrollEffect
          },
          originalStyle: {
            backgroundStyle: {
              backgroundColor: Color.Transparent
            },
            contentStyle: {
              titleStyle: {
                mainTitleColor: AppTheme.TextPrimary
              }
            }
          },
          scrollEffectStyle: {
            backgroundStyle: {
              backgroundColor: Color.Transparent
            },
            contentStyle: {
              titleStyle: {
                mainTitleColor: AppTheme.TextPrimary
              }
            }
          },
          systemMaterialEffect: HdsCompat.material
        }
      })
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(true)
      .bindToScrollable([this.scrollScroller])
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

  }

  @Computed
  get winterAccount(): boolean {
    return this.appearance.themeBundleId === 'winter-fleece';
  }

  @Computed
  get accountArtwork(): ResourceStr | undefined {
    const theme = AppTheme.resolve(this.appearance.themeBundleId);
    return this.hasAppBackground() && !theme.packaged ? undefined : theme.visual.background.profileCardImage;
  }

  @Builder
  buildAccountCard() {
    Column() {
      if (this.winterAccount && this.accountArtwork) {
        WinterArtwork({ scene: 'profile', artHeight: this.accountHeight,
          source: this.accountArtwork })
          .position({ x: 0, y: 0 })
      }
      Stack({ alignContent: Alignment.End }) {
        Row({ space: 14 }) {
          if (AppTheme.pageBackground('profile').mode === 'layered') {
            ThemeAvatarArtwork({ backdrop: AppTheme.pageBackground('profile') }) {
              AccountAvatar({ uri: this.auth.avatarUri, avatarSize: 56 })
            }
          } else {
            AccountAvatar({ uri: this.auth.avatarUri, avatarSize: 56 })
          }
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(this.auth.isLoggedIn ? (this.auth.nickName || $r('app.string.hw_auth_account_title')) :
                $r('app.string.hw_auth_login_title'))
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.auth.isLoggedIn ? this.membership.nameColor : AppTheme.TextPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
              if (this.membership.displayActive) {
                MembershipBadge({ productId: this.membership.displayProductId, badgeHeight: 24, compact: true,
                  showLabel: false }).flexShrink(0)
              }
            }.width('100%').alignItems(VerticalAlign.Center)
            if (this.membership.displayActive) {
              Row({ space: 4 }) {
                if (this.auth.isLoggedIn && this.medalService.ready && this.medalService.accountId === this.auth.openID) {
                  Text($r('app.string.profile_usage_level', this.medalService.usageLevel()))
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#B88935')
                    .maxLines(1)
                    .flexShrink(0)
                  Text(this.medalService.usageLevelName())
                    .fontSize(12)
                    .fontColor('#B88935')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                }
              }.alignItems(VerticalAlign.Center).constraintSize({ maxWidth: '100%' })
            }
            if (!this.auth.isLoggedIn) {
              Text($r('app.string.hw_auth_login_desc'))
                .fontSize(AppFont.Caption)
                .fontColor(AppTheme.TextTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .constraintSize({ minHeight: 56 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Start)

          if (AppTheme.pageBackground('profile').layerAccount) {
            Image(AppTheme.pageBackground('profile').layerAccount).width('24%').height(78).objectFit(ImageFit.Contain)
              .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: AppSpace.Sm, right: ROW_INDENT, top: 14, bottom: 14 })
        if (this.auth.logging || this.auth.restoring) {
          InfinityLoadingIndicator({ indicatorSize: 24 })
            .margin({ right: ROW_INDENT })
            .accessibilityText($r('app.string.hw_auth_processing'))
        }
      }
      .width('100%')
      .enabled(!this.auth.logging && !this.auth.restoring)
      .onClick(() => {
        this.onOpenMenu('account');
      })
      if (MembershipState.featureEnabled) {
        Divider().strokeWidth(0.5)
          .color(this.menuDivider())
          .margin({ left: 20, right: 20 })
        Row({ space: 12 }) {
        Text($r('app.string.membership_entry_desc')).fontSize(AppFont.Body)
          .fontColor(AppTheme.TextSecondary).layoutWeight(1).maxLines(2)
        Button($r('app.string.membership_subscription_title'))
          .height(32).fontSize(13).padding({ left: 14, right: 14 }).flexShrink(0).backgroundColor('#D5B887').fontColor('#55432C')
          .fontWeight(FontWeight.Medium).onClick((): void => { this.showMembership = true; })
        }.width('100%').padding({ left: 20, right: 20, top: 10, bottom: 10 })
      }
    }.width('100%')
    // 自选背景仅降低底色不透明度，前景内容与跟随主题时的卡片外观独立保留。
    .backgroundColor(this.hasAppBackground() ? $r('app.color.profile_background_surface') : AppTheme.Surface)
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      this.accountHeight = Number(size.height);
    })
    .backgroundImage(this.accountArtwork)
    .backgroundImageSize(this.winterAccount ? { width: '100%', height: '100%' } : ImageSize.Cover)
    .backgroundImagePosition(Alignment.Center)
    .borderRadius(AppRadius.Lg).clip(true)
    .bindSheet($$this.showMembership, this.membershipSheet(), {
      height: '90%', detents: ['90%', '45%', SheetSize.LARGE], preferType: SheetType.BOTTOM, showClose: false, dragBar: true,
      backgroundColor: MEMBERSHIP_BACKGROUND_TOP
    })
  }

  @Builder
  membershipSheet() {
    MembershipSubscriptionPage({ navStack: this.navStack, inSheet: true,
      onClose: (): void => { this.showMembership = false; } })
  }

  private menuSurface(): ResourceColor {
    return this.hasAppBackground() ? $r('app.color.profile_background_surface') :
      (AppTheme.resolve(this.appearance.themeBundleId).visual.colors.profileMenuSurface ?? AppTheme.Surface);
  }

  private featureIconColor(tint: ResourceColor): ResourceColor {
    return AppTheme.BrandedProfileIcons || AppTheme.resolve().packaged ? AppColor.Brand : tint;
  }

  private menuDivider(): ResourceColor {
    return this.hasAppBackground() ? $r('app.color.profile_background_divider') : AppTheme.Divider;
  }

  @Builder
  buildMenu() {
    Column({ space: TILE_GAP }) {
      this.buildShortcutRow(TRANSFER_ITEMS)

      Row({ space: TILE_GAP }) {
        this.buildFeature(MEDAL_ITEM, $r('app.color.profile_medal_ink'))
        this.buildFeature(THEME_ITEM, $r('app.color.profile_theme_ink'))
      }.width('100%')

      Column() {
        this.buildToolRow(READING_ITEM, JIANJIAN_ITEM)
        Row({ space: 24 }) {
          Divider().strokeWidth(0.5).color(this.menuDivider()).layoutWeight(1)
          Divider().strokeWidth(0.5).color(this.menuDivider()).layoutWeight(1)
        }.width('100%').padding({ left: 12, right: 12 })
        this.buildToolRow(LAB_ITEM, MODEL_ITEM)
      }
      .width('100%').padding({ top: 5, bottom: 5 })
      .backgroundColor(this.menuSurface()).borderRadius(20)

      Text($r('app.string.localized_profile_page_001'))
        .fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary).margin({ left: 5, top: 8 })
      Column() {
        ForEach(SUPPORT_ITEMS, (item: ProfileItem, index: number) => {
          if (index > 0) {
            Divider().strokeWidth(0.5).color(this.menuDivider()).margin({ left: 56, right: ROW_INDENT })
          }
          this.buildSupport(item)
        }, (item: ProfileItem) => item.id)
      }.width('100%').backgroundColor(this.menuSurface()).borderRadius(AppRadius.Lg)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildIcon(item: ProfileItem, size: number = 28) {
    Stack() {
      SymbolGlyph(item.icon).fontSize(`${Math.round(size * 0.64)}vp`).fontColor([Color.White])
    }
    .width(size).height(size).borderRadius(size / 4).backgroundColor(item.iconBg)
    .flexShrink(0).accessibilityLevel('no')
  }

  @Builder
  buildFeature(item: ProfileItem, ink: ResourceColor) {
    Row({ space: 4 }) {
      Text(item.label).fontSize(this.compact ? 14 : 15).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
        .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (item.id === 'membership') {
        Image(CoverTheme.placeholder(this.appearance.themeBundleId))
          .width(this.compact ? 31 : 36).height(this.compact ? 41 : 48)
          .objectFit(ImageFit.Contain).borderRadius(2).rotate({ angle: 8 }).accessibilityLevel('no')
      } else if (item.id === 'achievements' && this.auth.isLoggedIn && this.medalService.ready &&
        this.medalService.accountId === this.auth.openID && this.medalService.selectedMedalId !== '') {
        Image(this.medalService.selected()?.badge)
          .width(this.compact ? 42 : 52).height(this.compact ? 42 : 52).objectFit(ImageFit.Contain)
          .accessibilityText(this.medalService.selected()?.name ?? $r('app.string.account_medal_list'))
      } else {
        Stack() {
          SymbolGlyph(item.icon)
            .fontSize(this.compact ? '36vp' : '42vp')
            .fontColor([this.featureIconColor(ink)]).accessibilityLevel('no')
        }.width(this.compact ? 36 : 42).height(this.compact ? 36 : 42)
      }
    }
    .layoutWeight(1).height(72)
    .padding({ left: this.compact ? 10 : 14, right: this.compact ? 8 : 12 })
    .backgroundColor(this.menuSurface()).borderRadius(20)
    .onClick(() => this.onItemTap(item.id)).id(`profile-${item.id}`)
  }

  @Builder
  buildShortcutRow(items: ProfileItem[]) {
    Row() {
      ForEach(items, (item: ProfileItem, index: number) => {
        if (index > 0) {
          Divider().vertical(true).height(24).strokeWidth(0.5).color(this.menuDivider())
        }
        Row({ space: this.compact ? 4 : 7 }) {
          this.buildIcon(item, 24)
          Text(item.label).fontSize(this.compact ? 13 : 14).fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TextPrimary)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        }
        .layoutWeight(1).constraintSize({ minHeight: 56 }).justifyContent(FlexAlign.Center)
        .onClick(() => this.onItemTap(item.id)).id(`profile-${item.id}`)
      }, (item: ProfileItem) => item.id)
    }.width('100%').backgroundColor(this.menuSurface()).borderRadius(AppRadius.Lg)
  }

  @Builder
  buildToolRow(left: ProfileItem, right: ProfileItem) {
    Row() {
      this.buildTool(left)
      Divider().vertical(true).height(25).strokeWidth(0.5).color(this.menuDivider())
      this.buildTool(right)
    }.width('100%')
  }

  @Builder
  buildTool(item: ProfileItem) {
    Row({ space: this.compact ? 6 : 9 }) {
      this.buildIcon(item)
      Row({ space: 4 }) {
        Text(item.label).fontSize(this.compact ? 13 : 14).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TextPrimary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        if (item.id === 'jianjianSettings') {
          VipFeatureBadge()
        }
      }.layoutWeight(1)
    }
    .layoutWeight(1).constraintSize({ minHeight: 56 }).padding({ left: this.compact ? 8 : 13, right: 5 })
    .onClick(() => this.onItemTap(item.id)).id(`profile-${item.id}`)
  }

  @Builder
  buildSupport(item: ProfileItem) {
    Row({ space: AppSpace.Sm }) {
      this.buildIcon(item)
      Column({ space: 2 }) {
        Text(item.label).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary)
        if (item.subtitle !== '') {
          Text(item.subtitle).fontSize(AppFont.Caption).fontColor(AppTheme.TextTertiary)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(18).fontColor([AppTheme.TextTertiary])
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
    .width('100%').padding({ left: ROW_INDENT, right: ROW_INDENT, top: 13, bottom: 13 })
    .onClick(() => this.onItemTap(item.id)).id(`profile-${item.id}`)
  }
}

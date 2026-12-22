import { AccountAvatar } from '../components/AccountAvatar';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { MEDALS, MedalAward, MedalDefinition } from '../model/Medal';
import { MedalService } from '../service/MedalService';
import { AuthService } from '../service/AuthService';
import { ProfileMenuDestination } from '../components/ProfileMenuDestination';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { AppTheme, AppColor, AppFont, AppRadius, AppSpace } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';
import { ReadingJourneyService, ReadingJourneySummary } from '../service/ReadingJourneyService';
import { StatsService } from '../service/StatsService';
import { ReadingExcerptService } from '../service/text/ReadingExcerptService';
import { ReadingExcerptSummary } from '../model/ReadingExcerpt';
import { ReadingPaper } from '../theme/ReadingPaper';

@ComponentV2
export struct AchievementPage {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param profileRoot: boolean = false;
  @Local headerHeight: number = WindowUtils.getStatusBarHeightVp() + 56;
  @Local auth: AuthService = AuthService.instance;
  @Local medalService: MedalService = MedalService.instance;
  @Local medalBusy: boolean = false;
  @Local journey: ReadingJourneySummary = new ReadingJourneySummary();
  @Local excerptSummary: ReadingExcerptSummary = new ReadingExcerptSummary();
  @Local journeyReady: boolean = false;
  @Local journeyFailed: boolean = false;
  @Local expanded: boolean = false;
  private alive: boolean = false;
  private readonly medals: MedalDefinition[] = MEDALS;

  private awardDateLabel(id: string): ResourceStr {
    const award = this.medalService.awards.find((value: MedalAward): boolean => value.medalId === id);
    if (award === undefined) return $r('app.string.medal_locked');
    if (award.historical || award.unlockedAt <= 0) return $r('app.string.medal_historical_date');
    const date = new Date(award.unlockedAt);
    const formatted = `${date.getFullYear()}.${String(date.getMonth() + 1).padStart(2, '0')}.${String(date.getDate()).padStart(2, '0')}`;
    return $r('app.string.medal_obtained_date', formatted);
  }

  private async loadMedals(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context || this.medalBusy) return;
    this.medalBusy = true;
    try {
      await this.medalService.init(context);
      await this.medalService.refreshUnlocks(true);
    } catch (_error) {
      this.toast($r('app.string.medal_load_failed'));
    } finally {
      this.medalBusy = false;
    }
  }

  aboutToAppear(): void {
    this.alive = true;
    const context = this.getUIContext().getHostContext();
    if (context) this.auth.restore(context);
    this.loadMedals();
    this.loadJourney();
  }

  aboutToDisappear(): void { this.alive = false; }

  private async loadJourney(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    this.journeyFailed = false;
    try {
      await StatsService.init(context);
      const stats = await StatsService.getStatsBundle(7, ReadingJourneyService.hiddenBooks());
      const excerpts = await ReadingExcerptService.summary(context);
      if (!this.alive) return;
      this.journey = ReadingJourneyService.summarize(stats);
      this.excerptSummary = excerpts;
      this.journeyReady = true;
    } catch (_error) { if (this.alive) this.journeyFailed = true; }
  }

  private nextMedal(): MedalDefinition | undefined {
    return this.medals.find((medal: MedalDefinition): boolean => !this.medalService.isUnlocked(medal.id));
  }

  @Builder
  private galleryHeader() {
    Column({ space: 8 }) {
      AccountAvatar({ uri: this.auth.avatarUri, avatarSize: 64 })
      Row({ space: 6 }) {
        Text(this.auth.nickName || $r('app.string.hw_auth_account_title'))
          .fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppTheme.TextPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '80%' })
        ForEach(this.medals.filter((m: MedalDefinition) => m.id === this.medalService.selectedMedalId),
          (m: MedalDefinition) => {
            Image(m.badge).width(24).height(24).objectFit(ImageFit.Contain)
          }, (m: MedalDefinition) => m.id)
      }
      Text($r('app.string.medal_summary', this.medalService.awards.length, this.medals.length,
        (Math.floor(this.medalService.totalSeconds / 360) / 10).toFixed(1)))
        .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
      if (this.medalService.newAwardCount > 0) {
        Text($r('app.string.medal_new_awards', this.medalService.newAwardCount))
          .fontSize(AppFont.Caption).fontColor(AppColor.Brand)
      }
    }.width('100%').padding({ top: 14, bottom: 12 })
  }

  @Builder
  private nextMilestone(medal: MedalDefinition) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text($r('app.string.journey_next')).fontSize(12).fontColor(AppTheme.TextSecondary)
        Text(medal.name).fontSize(13).fontColor(AppTheme.TextPrimary).layoutWeight(1).textAlign(TextAlign.End)
      }.width('100%')
      Progress({ value: Math.min(this.medalService.totalSeconds, medal.hours * 3600), total: medal.hours * 3600,
        type: ProgressType.Linear }).color(AppColor.Brand).backgroundColor(AppColor.BrandSoft).height(4).width('100%')
      Text($r('app.string.journey_progress', (this.medalService.totalSeconds / 3600).toFixed(1), medal.hours))
        .fontSize(12).fontColor(AppTheme.TextSecondary).width('100%')
      Text($r('app.string.journey_own_pace')).fontSize(12).fontColor(AppTheme.TextTertiary)
    }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 12 })
  }

  @Builder
  private footprint(title: ResourceStr, description: ResourceStr, reached: boolean, icon: Resource) {
    Row({ space: 14 }) {
      SymbolGlyph(icon).fontSize(25).fontColor([reached ? AppColor.Brand : AppTheme.TextTertiary]).width(36)
      Column({ space: 5 }) {
        Text(title).fontSize(15).fontColor(AppTheme.TextPrimary)
        Text(description).fontSize(12).lineHeight(21).fontColor(AppTheme.TextSecondary)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (reached) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(15).fontColor([AppColor.Brand]) }
    }.width('100%').padding({ top: 10, bottom: 10 })
  }

  @Builder
  private dailyFootprints() {
    Column({ space: 8 }) {
      Text($r('app.string.journey_footprints')).fontSize(18).fontWeight(FontWeight.Medium).fontColor(AppTheme.TextPrimary)
      Text($r('app.string.journey_footprints_scope')).fontSize(12).lineHeight(21).fontColor(AppTheme.TextSecondary)
      if (this.journeyReady) {
        this.footprint($r('app.string.journey_footprint_first'), this.journey.firstDay ?
          $r('app.string.journey_footprint_first_date', this.journey.firstDay) : $r('app.string.journey_first_page'),
          this.journey.activeDays > 0, $r('sys.symbol.book'))
        this.footprint($r('app.string.journey_footprint_excerpt'), this.excerptSummary.count > 0 ?
          $r('app.string.journey_footprint_excerpt_date', ReadingPaper.date(this.excerptSummary.firstAt)) :
          $r('app.string.journey_footprint_excerpt_hint'), this.excerptSummary.count > 0, $r('sys.symbol.bookmark'))
        this.footprint($r('app.string.journey_footprint_days', 7),
          $r('app.string.journey_footprint_days_progress', this.journey.activeDays, 7),
          this.journey.activeDays >= 7, $r('sys.symbol.calendar'))
        this.footprint($r('app.string.journey_footprint_days', 30),
          $r('app.string.journey_footprint_days_progress', this.journey.activeDays, 30),
          this.journey.activeDays >= 30, $r('sys.symbol.medal'))
      } else if (this.journeyFailed) {
        Button($r('app.string.common_retry')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
          .onClick((): void => { this.loadJourney(); })
      } else { InfinityLoadingIndicator({ indicatorSize: 24 }) }
    }.width('100%').padding(20).alignItems(HorizontalAlign.Start)
  }

  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message });
  }

  build() {
    ProfileMenuDestination({ pageBackground: AppTheme.SettingsBackground, centeredRoot: this.profileRoot }) {
      Stack({ alignContent: Alignment.Top }) {
        Column().width('100%').height(350)
          .linearGradient({ angle: 180, colors: [['#4098BEFF', 0], ['#0098BEFF', 1]] })
          .hitTestBehavior(HitTestMode.None)
        // 两个方向均使用原生弹簧反馈；横向内容与视口等宽，仅作边界回弹。
        Scroll() {
          Scroll() {
            Column({ space: AppSpace.Lg }) {
              if (this.auth.isLoggedIn) {
                if (this.medalService.ready) { this.galleryHeader() }
                this.medalGallery()
                if (this.medalService.ready && this.nextMedal()) { this.nextMilestone(this.nextMedal()!) }
              } else {
                Column({ space: AppSpace.Md }) {
                  Text($r('app.string.achievement_login_hint'))
                    .fontSize(AppFont.Body)
                    .fontColor(AppTheme.TextSecondary)
                  Button($r('app.string.hw_auth_login_title'))
                    .fontColor(AppColor.OnBrand)
                    .backgroundColor(AppColor.Brand)
                    .enabled(!this.auth.logging && !this.auth.restoring)
                    .onClick(() => this.navStack.pushPathByName('account', ''))
                }
                .width('100%')
                .padding(AppSpace.Lg)
                .backgroundColor(SecondaryPageTheme.surface())
                .borderRadius(AppRadius.Lg)
              }
              this.dailyFootprints()
            }
            .width('100%')
            .padding({ left: AppSpace.Md, right: AppSpace.Md, top: this.headerHeight + AppSpace.Sm,
              bottom: WindowUtils.getBottomSafeVp() + AppSpace.Xl })
          }
          .width('100%')
          .height('100%')
          .scrollable(ScrollDirection.Vertical)
          .align(Alignment.TopStart)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        }
        .width('100%')
        .height('100%')
        .scrollable(ScrollDirection.Horizontal)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        FrostedPageHeader({ onHeightChange: (height: number): void => { this.headerHeight = height; } }) {
          Row({ space: AppSpace.Sm }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(24).fontColor([AppTheme.TextPrimary]).width(44).height(44)
              .onClick(() => this.navStack.pop()).accessibilityText($r('app.string.account_back'))
            .visibility(this.profileRoot ? Visibility.None : Visibility.Visible)
            Text($r('app.string.achievement_title')).fontSize(AppFont.Title)
              .fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
          }.width('100%')
            .constraintSize({ minHeight: this.profileRoot ? 56 : 0 }).padding({ top: (this.profileRoot ? 0 : WindowUtils.getStatusBarHeightVp()) + AppSpace.Sm,
              left: this.profileRoot ? 20 : AppSpace.Sm, right: this.profileRoot ? 60 : AppSpace.Md, bottom: AppSpace.Sm })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
  }

  @Builder
  private medalGallery() {
    Column({ space: 14 }) {
      if (this.medalService.failed) {
        Button($r('app.string.medal_load_failed')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
          .enabled(!this.medalBusy).onClick(() => this.loadMedals())
      } else if (this.medalService.ready) {
        Text($r('app.string.gallery_medals')).fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppColor.Brand)
        Row().width(48).height(3).borderRadius(2).backgroundColor(AppColor.Brand)
        GridRow({ columns: 3, gutter: { x: 8, y: 18 } }) {
          ForEach(this.expanded ? this.medals : this.medals.slice(0, 6), (item: MedalDefinition) => {
            GridCol() {
              Column({ space: 5 }) {
                Image(item.image).width('90%').constraintSize({ maxWidth: 110 }).aspectRatio(1)
                  .objectFit(ImageFit.Contain).interpolation(ImageInterpolation.Medium)
                  .grayscale(this.medalService.isUnlocked(item.id) ? 0 : 1)
                  .opacity(this.medalService.isUnlocked(item.id) ? 1 : 0.4)
                Text(item.name).fontSize(13).fontColor(AppTheme.TextPrimary).textAlign(TextAlign.Center)
                Text(this.medalService.selectedMedalId === item.id ?
                  $r('app.string.medal_wearing') : this.awardDateLabel(item.id))
                  .fontSize(11).textAlign(TextAlign.Center)
                  .fontColor(this.medalService.selectedMedalId === item.id ? AppColor.Brand : AppTheme.TextSecondary)
              }.width('100%').enabled(!this.medalBusy)
              .onClick((): void => { this.navStack.pushPathByName('medalDetail', item); })
            }
          }, (item: MedalDefinition) => item.id)
        }.width('100%')
        Row({ space: 4 }) {
          Text(this.expanded ? $r('app.string.gallery_less') : $r('app.string.gallery_more'))
            .fontSize(14).fontColor(AppTheme.TextSecondary)
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(14).fontColor([AppTheme.TextSecondary])
        }.height(44).padding({ left: 20, right: 20 })
        .onClick((): void => { this.expanded = !this.expanded; })
      } else {
        InfinityLoadingIndicator({ indicatorSize: 24 })
      }
    }.width('100%').constraintSize({ maxWidth: 620 })
  }
}

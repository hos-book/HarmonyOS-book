import { AccountAvatar } from '../components/AccountAvatar';
import { MedalStage } from '../components/MedalStage';
import { ProfileMenuDestination } from '../components/ProfileMenuDestination';
import { MedalAward, MedalDefinition } from '../model/Medal';
import { AuthService } from '../service/AuthService';
import { MedalService } from '../service/MedalService';
import { ReadingJourneyService } from '../service/ReadingJourneyService';
import { AppTheme, AppFont } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';
import { common, sendableContextManager } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { ReadingExcerptShareService, ReadingPaperShareContent } from '../service/text/ReadingExcerptShareService';
import { ReadingPaper } from '../theme/ReadingPaper';

@ComponentV2
export struct MedalDetailPage {
  @Require @Param navStack: NavPathStack;
  @Require @Param medal: MedalDefinition;
  @Local viewport: number = 0;
  @Local auth: AuthService = AuthService.instance;
  @Local medalService: MedalService = MedalService.instance;
  @Local medalBusy: boolean = false;
  private alive: boolean = true;
  private shareController: systemShare.ShareController | undefined = undefined;
  private dismissShare = (): void => {
    if (this.shareController) this.shareController.off('dismiss', this.dismissShare);
    this.shareController = undefined;
    if (this.alive) this.medalBusy = false;
  };

  aboutToDisappear(): void {
    this.alive = false;
    this.dismissShare();
  }

  private unlocked(): boolean {
    return this.medalService.isUnlocked(this.medal.id);
  }

  private wearing(): boolean {
    return this.medalService.selectedMedalId === this.medal.id;
  }

  private remaining(): Resource {
    const minutes = Math.ceil((this.medal.hours * 3600 - this.medalService.totalSeconds) / 60);
    return $r('app.string.medal_remaining', this.medal.hours, Math.floor(minutes / 60), minutes % 60);
  }

  private async toggleMedal(): Promise<void> {
    const wearing = this.wearing();
    this.medalBusy = true;
    try {
      await this.medalService.equipMedal(wearing ? '' : this.medal.id);
      this.toast(wearing ? $r('app.string.medal_unequipped') : $r('app.string.medal_equipped'));
    } catch (_error) {
      this.toast($r('app.string.medal_save_failed'));
    } finally {
      this.medalBusy = false;
    }
  }

  private awardDateLabel(id: string): ResourceStr {
    const award = this.medalService.awards.find((value: MedalAward): boolean => value.medalId === id);
    if (award === undefined) return $r('app.string.medal_locked');
    if (award.historical || award.unlockedAt <= 0) return $r('app.string.medal_historical_date');
    const date = new Date(award.unlockedAt);
    const formatted = `${date.getFullYear()}.${String(date.getMonth() + 1).padStart(2, '0')}.${String(date.getDate()).padStart(2, '0')}`;
    return $r('app.string.medal_obtained_date', formatted);
  }

  private async shareMedal(): Promise<void> {
    const medal = this.medal;
    const award = this.medalService.awards.find((item: MedalAward): boolean => item.medalId === medal.id);
    const host = this.getUIContext().getHostContext();
    if (!host || !award || this.medalBusy) return;
    const context: common.UIAbilityContext = sendableContextManager.convertToUIAbilityContext(
      sendableContextManager.convertFromContext(host));
    const card = new ReadingPaperShareContent();
    card.heading = context.resourceManager.getStringSync($r('app.string.journey_share_heading').id);
    card.date = award.historical || award.unlockedAt <= 0 ?
      context.resourceManager.getStringSync($r('app.string.medal_historical_date').id) : ReadingPaper.date(award.unlockedAt);
    card.title = context.resourceManager.getStringSync(medal.name.id);
    card.author = context.resourceManager.getStringSync($r('app.string.journey_medal_hours').id, medal.hours);
    card.text = context.resourceManager.getStringSync(ReadingJourneyService.medalStory(medal.hours).id);
    card.art = medal.image;
    this.medalBusy = true;
    try {
      const paths = await ReadingExcerptShareService.paperCards(context, card, (): boolean => !this.alive);
      if (!this.alive) return;
      this.shareController = ReadingExcerptShareService.imageController(paths, card.title);
      this.shareController.on('dismiss', this.dismissShare);
      await this.shareController.show(context, { selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL });
    } catch (_error) {
      this.dismissShare();
      if (this.alive) this.toast($r('app.string.reader_excerpt_share_failed'));
    }
  }

  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message });
  }

  @Builder
  private details() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        AccountAvatar({ uri: this.auth.avatarUri, avatarSize: 30 })
        Text(this.auth.nickName || $r('app.string.hw_auth_account_title'))
          .fontSize(14).fontColor('#CCDCF4').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.constraintSize({ maxWidth: '80%' })
      MedalStage({ medal: this.medal, unlocked: this.unlocked() })
      Text(this.medal.name).fontSize(25).fontWeight(FontWeight.Bold).fontColor(Color.White)
        .textAlign(TextAlign.Center)
      Text(ReadingJourneyService.medalStory(this.medal.hours)).fontSize(16).lineHeight(26)
        .fontColor('#B8CBE2').textAlign(TextAlign.Center).padding({ left: 20, right: 20 })
    }.width('100%')
    Column({ space: 10 }) {
      if (this.unlocked()) {
        Text($r('app.string.journey_medal_hours', this.medal.hours)).fontSize(14).fontColor('#B8CBE2')
        Text(this.awardDateLabel(this.medal.id)).fontSize(14).fontColor('#B8CBE2')
        Row({ space: 14 }) {
          Button(this.wearing() ? $r('app.string.medal_unequip') : $r('app.string.medal_equip'))
            .layoutWeight(1).height(46).backgroundColor('#173258').fontColor('#DAE8FF')
            .onClick((): void => { this.toggleMedal(); })
          Button($r('app.string.gallery_share')).layoutWeight(1).height(46)
            .backgroundColor('#3277EF').fontColor(Color.White).onClick((): void => { this.shareMedal(); })
        }.width('100%').margin({ top: 32 }).enabled(this.auth.isLoggedIn && !this.medalBusy)
      } else {
        Text(this.remaining()).fontSize(15).lineHeight(24).fontColor('#CCDDF3').textAlign(TextAlign.Center)
      }
    }.width('100%').constraintSize({ maxWidth: 520 }).padding({ left: 18, right: 18, top: 36 })
  }

  build() {
    ProfileMenuDestination({ pageBackground: '#02132D' }) {
      Column() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
            .width(44).height(44).accessibilityText($r('app.string.account_back'))
            .onClick((): void => { this.navStack.pop(); })
          Text($r('app.string.gallery_detail')).fontSize(AppFont.Title).fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TextPrimary)
        }.width('100%').padding({ left: 8, top: WindowUtils.getStatusBarHeightVp() + 6, bottom: 6 })
        .backgroundColor(AppTheme.SettingsBackground)
        Stack({ alignContent: Alignment.Top }) {
          Row().width('100%').height(440)
            .radialGradient({ center: ['50%', '0%'], radius: 310,
              colors: [['#A24D8AFF', 0], ['#402364D2', 0.48], ['#002364D2', 1]] })
            .scale({ x: 0.65, y: 1 })
          Scroll() {
            Column() {
              this.details()
            }.width('100%').constraintSize({ minHeight: this.viewport })
            .justifyContent(FlexAlign.SpaceBetween)
            .padding({ top: 22, bottom: WindowUtils.getBottomSafeVp() + 20 })
          }.width('100%').height('100%').scrollBar(BarState.Off)
          .onAreaChange((_old: Area, area: Area): void => { this.viewport = Number(area.height); })
        }.width('100%').layoutWeight(1)
        .linearGradient({ angle: 180, colors: [['#052451', 0], ['#02132D', 0.65], ['#010D23', 1]] })
      }.width('100%').height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
  }
}

import { emitter } from '@kit.BasicServicesKit';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { GeneralSettings } from '../model/GeneralSettings';
import { ShelfCollectionData, ShelfRecentBook } from '../model/ShelfCollection';
import { DataService } from '../service/DataService';
import { JianjianCompanionService } from '../service/JianjianCompanionService';
import { PreferenceService } from '../service/PreferenceService';
import { ReadingJourneyService } from '../service/ReadingJourneyService';
import { EVT_USAGE_STATS_UPDATED, StatsService } from '../service/StatsService';
import { TextReadingProgressService } from '../service/text/TextReadingProgressService';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppRadius, AppTheme } from '../theme/Theme';
import { JianjianAvatarComponent } from './JianjianAvatarComponent';

@ComponentV2
export struct JianjianRoomComponent {
  @Param active: boolean = true;
  @Param navStack: NavPathStack = new NavPathStack();
  @Param chatEnabled: boolean = false;
  @Local settings: GeneralSettings = GeneralSettings.current;
  @Local visible: boolean = false;
  @Local previewWidth: number = 252;
  @Local expression: number = -1;
  @Local phrase: ResourceStr = $r('app.string.jianjian_reply_company');
  @Local day: string = ReadingJourneyService.day(new Date());
  @Local today: number = 0;
  @Local week: number = 0;
  @Local total: number = 0;
  @Local recent: ShelfRecentBook[] = [];
  private poseTimer: number = -1;

  @Computed
  private get previewHeight(): number {
    return this.settings.jianjianLibrarian ? Math.min(294, this.previewWidth * 7 / 6) : 210;
  }

  aboutToAppear(): void {
    this.refresh();
    emitter.on(EVT_USAGE_STATS_UPDATED, this.refreshStats);
  }

  aboutToDisappear(): void {
    emitter.off(EVT_USAGE_STATS_UPDATED, this.refreshStats);
    clearTimeout(this.poseTimer);
  }

  @Monitor('active')
  private async refresh(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!this.active || !context) return;
    this.day = ReadingJourneyService.day(new Date());
    await StatsService.init(context);
    this.refreshStats();
    if (!this.settings.historyEnabled) return;
    const records = await PreferenceService.getHistory();
    const positions = await TextReadingProgressService.getAll(context, true);
    const books = (await DataService.getBooks(context)).filter((book: Book): boolean =>
      !BookPresentation.isHidden(book.id));
    this.recent = ShelfCollectionData.recent(books, records, positions);
  }

  private readonly refreshStats = (): void => {
    if (!this.active) return;
    const stats = StatsService.getCachedStatsBundle(7, ReadingJourneyService.hiddenBooks());
    if (!stats) return;
    this.day = ReadingJourneyService.day(new Date());
    this.today = Math.floor(stats.summary.todaySeconds / 60);
    this.week = Math.floor(stats.summary.weekSeconds / 60);
    this.total = Math.floor(stats.summary.totalSeconds / 60);
    if (this.expression < 0) this.phrase = ReadingJourneyService.greeting(ReadingJourneyService.summarize(stats));
  };

  private react(expression: number, phrase: ResourceStr): void {
    clearTimeout(this.poseTimer);
    this.expression = expression;
    this.phrase = phrase;
    this.poseTimer = setTimeout((): void => {
      this.expression = -1;
      this.refreshStats();
    }, 4200);
  }

  private touch(y: number): void {
    const reply = JianjianCompanionService.touch(y, this.expression);
    this.react(reply.expression, reply.greeting);
    PreferenceService.growJianjianBond();
  }

  private checkIn(): void {
    this.day = ReadingJourneyService.day(new Date());
    if (this.settings.jianjianCheckIn === this.day) return;
    PreferenceService.growJianjianBond(this.day);
    this.react(18, $r('app.string.jianjian_reply_heart'));
  }

  private mood(): Resource {
    if (this.expression === 11) return $r('app.string.jianjian_mood_shy');
    if (this.expression === 13) return $r('app.string.jianjian_mood_pout');
    if (this.expression === 12 || this.expression === 17) return $r('app.string.jianjian_mood_read');
    return this.expression >= 0 || this.today >= this.settings.jianjianGoalMinutes ?
      $r('app.string.jianjian_mood_happy') : $r('app.string.jianjian_mood_soft');
  }

  @Builder
  private choice(label: Resource, librarian: boolean) {
    Button(label).layoutWeight(1).height(38).fontSize(AppFont.Body)
      .backgroundColor(this.settings.jianjianLibrarian === librarian ? AppColor.Brand : Color.Transparent)
      .fontColor(this.settings.jianjianLibrarian === librarian ? AppColor.OnBrand : AppTheme.TextSecondary)
      .onClick((): void => {
        if (this.settings.jianjianLibrarian === librarian) return;
        PreferenceService.setJianjianLibrarian(librarian);
        this.react(7, librarian ? $r('app.string.jianjian_lib_read') : $r('app.string.jianjian_cat_paw'));
      })
  }

  @Builder
  private action(label: Resource, y: number) {
    Button(label).layoutWeight(1).height(36).fontSize(AppFont.Body)
      .backgroundColor(AppColor.BrandSoft).fontColor(AppColor.Brand)
      .onClick((): void => this.touch(y))
  }

  @Builder
  private goal(minutes: number) {
    Button($r('app.string.jianjian_minutes', minutes)).layoutWeight(1).height(34).fontSize(AppFont.Caption)
      .padding({ left: 4, right: 4 })
      .backgroundColor(this.settings.jianjianGoalMinutes === minutes ? AppColor.Brand : AppColor.BrandSoft)
      .fontColor(this.settings.jianjianGoalMinutes === minutes ? AppColor.OnBrand : AppColor.Brand)
      .onClick((): void => { PreferenceService.setJianjianGoal(minutes); })
  }

  @Builder
  private activity() {
    Column({ space: 12 }) {
      Row() {
        Text($r('app.string.jianjian_goal')).fontColor(AppTheme.TextPrimary)
          .fontSize(AppFont.BodyL).fontWeight(FontWeight.Medium).layoutWeight(1)
        Button($r('app.string.jianjian_stats_link'), { buttonStyle: ButtonStyleMode.TEXTUAL })
          .fontSize(AppFont.Body).height(36).padding({ left: 8, right: 0 }).fontColor(AppColor.Brand)
          .onClick((): void => { this.navStack.pushPathByName('stats', ''); })
      }.width('100%')
      Row({ space: 6 }) {
        this.goal(15)
        this.goal(30)
        this.goal(45)
        this.goal(60)
      }.width('100%')
      Text($r('app.string.jianjian_goal_progress', this.today, this.settings.jianjianGoalMinutes))
        .fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary)
      Progress({ value: Math.min(this.today, this.settings.jianjianGoalMinutes),
        total: this.settings.jianjianGoalMinutes, type: ProgressType.Linear })
        .color(AppColor.Brand).backgroundColor(AppColor.BrandSoft).width('100%')
      if (this.today >= this.settings.jianjianGoalMinutes) {
        Text($r('app.string.jianjian_goal_hit')).fontSize(AppFont.Body).fontColor(AppColor.Brand)
      }
      Text($r('app.string.jianjian_week_total', this.week, this.total))
        .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
      if (this.settings.historyEnabled && this.recent.length > 0) {
        Divider().color(AppTheme.Divider).strokeWidth(0.5)
        Text($r('app.string.jianjian_recent')).fontSize(AppFont.BodyL)
          .fontWeight(FontWeight.Medium).fontColor(AppTheme.TextPrimary)
        ForEach(this.recent, (item: ShelfRecentBook) => {
          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text(item.book.title).fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              if (item.chapterTitle) {
                Text(item.chapterTitle).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            Text(Math.floor(item.progress) + '%').fontSize(AppFont.Body).fontColor(AppColor.Brand)
          }.width('100%')
        }, (item: ShelfRecentBook): string => item.book.id + ':' + item.updatedAt)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
      .backgroundColor(SecondaryPageTheme.surface()).borderRadius(AppRadius.Lg)
  }

  build() {
    Column({ space: 18 }) {
      Column({ space: 12 }) {
        Text($r('app.string.jianjian_choose')).fontSize(AppFont.BodyL).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TextPrimary).width('100%')
        Row() {
          this.choice($r('app.string.jianjian_cat_name'), false)
          this.choice($r('app.string.jianjian_librarian_name'), true)
        }.width('100%').padding(4).backgroundColor(AppColor.BrandSoft).borderRadius(24)
        Row({ space: 10 }) {
          Text(this.mood()).fontSize(AppFont.Body).fontColor(AppColor.Brand)
          Text($r('app.string.jianjian_bond', this.settings.jianjianBond + Math.floor(this.total / 10)))
            .fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary).layoutWeight(1)
          Button(this.settings.jianjianCheckIn === this.day ? $r('app.string.jianjian_checked') :
            $r('app.string.jianjian_check_in')).fontSize(AppFont.Caption).height(34)
            .backgroundColor(AppColor.BrandSoft).fontColor(AppColor.Brand)
            .onClick((): void => this.checkIn())
        }.width('100%')
        Row() {
          Stack() {
            JianjianAvatarComponent({ avatarHeight: this.previewHeight, running: this.visible && this.active,
              reacting: this.expression >= 0, reactionIndex: this.expression })
          }.width(this.previewHeight * 6 / 7).height(this.previewHeight)
            .onVisibleAreaChange([0], (visible: boolean): void => { this.visible = visible; })
            .onClick((event: ClickEvent): void => this.touch(event.y / this.previewHeight))
        }.width('100%').justifyContent(FlexAlign.Center)
          .onSizeChange((_old: SizeOptions, size: SizeOptions): void => { this.previewWidth = Number(size.width); })
        Text(this.phrase).fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary)
          .textAlign(TextAlign.Center).lineHeight(21).constraintSize({ minHeight: 42 })
        Row({ space: 8 }) {
          this.action($r('app.string.jianjian_pet'), 0.2)
          this.action($r('app.string.jianjian_poke'), 0.45)
          this.action(this.settings.jianjianLibrarian ? $r('app.string.jianjian_read') :
            $r('app.string.jianjian_paw'), 0.8)
        }.width('100%')
        if (this.chatEnabled) {
          Button($r('app.string.jianjian_open_chat')).width('100%').height(42)
            .backgroundColor(AppColor.Brand).fontColor(AppColor.OnBrand)
            .onClick((): void => { this.navStack.pushPathByName('jianjianChat', ''); })
        }
      }.width('100%').padding(16).backgroundColor(SecondaryPageTheme.surface()).borderRadius(AppRadius.Lg)
      this.activity()
    }.width('100%')
  }
}

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppLocale } from '../utils/AppLocale';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { WindowUtils } from '../utils/WindowUtils';
import { WebArticleHost } from '../components/WebArticleHost';
import { WebArticleRuntime } from '../service/webarticle/WebArticleRuntime';
import { WebArticleImportService } from '../service/webarticle/WebArticleImportService';
import { TextReaderRouteParams } from '../model/TextReading';

/** 网页阅读模式入口：输入或粘贴链接，抽取正文与配图后排入阅读器。 */
@ComponentV2
export struct WebArticlePage {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param initialUrl: string = '';
  @Local url: string = '';
  @Local busy: boolean = false;
  @Local phase: string = '';
  @Local error: string = '';
  @Local alive: boolean = false;
  private started: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    if (this.initialUrl.length > 0) this.url = this.initialUrl;
    if (this.url.length > 0 && !this.started) {
      this.started = true;
      setTimeout((): void => { this.start(); }, 0);
    }
  }

  aboutToDisappear(): void {
    this.alive = false;
    if (this.busy) WebArticleRuntime.get().cancel();
  }

  private async start(): Promise<void> {
    if (this.busy) return;
    const url = WebArticlePage.normalize(this.url);
    if (url.length === 0) {
      this.error = AppLocale.text($r('app.string.web_article_url_invalid'));
      return;
    }
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    if (context === undefined) return;
    this.url = url;
    this.busy = true;
    this.error = '';
    this.phase = AppLocale.text($r('app.string.web_article_phase_open'));
    try {
      const document = await WebArticleRuntime.get().extract(context, url, (text: string): void => {
        if (this.alive) this.phase = text;
      });
      if (!this.alive) return;
      this.phase = AppLocale.text($r('app.string.web_article_phase_save'));
      const bookId = await WebArticleImportService.importDocument(context, document, (text: string): void => {
        if (this.alive) this.phase = text;
      });
      this.busy = false;
      if (!this.alive) return;
      this.navStack.replacePath({ name: 'reader', param: TextReaderRouteParams.of(bookId) }, false);
    } catch (error) {
      this.busy = false;
      this.phase = '';
      if (this.alive) this.error = error instanceof Error ? error.message : String(error);
    }
  }

  private paste(): void {
    try {
      const text = pasteboard.getSystemPasteboard().getDataSync().getPrimaryText().trim();
      if (text.length === 0) {
        this.toast($r('app.string.web_article_paste_empty'));
        return;
      }
      this.url = text;
      this.error = '';
    } catch (_error) {
      this.toast($r('app.string.web_article_paste_empty'));
    }
  }

  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private static normalize(value: string): string {
    const text = value.trim();
    if (text.startsWith('http://') || text.startsWith('https://')) return text;
    return '';
  }

  build() {
    Stack() {
      WebArticleHost()
      Column() {
        this.buildHeader()
        Scroll() {
          Row() {
            Column({ space: AppSpace.Lg }) {
              Text($r('app.string.web_article_intro'))
                .fontSize(AppFont.Body)
                .fontColor(AppTheme.TextSecondary)
                .lineHeight(22)
                .width('100%')
              this.buildInput()
              if (this.busy) {
                this.buildProgress()
              }
              if (this.error.length > 0) {
                Text(this.error)
                  .fontSize(AppFont.Body)
                  .fontColor($r('sys.color.warning'))
                  .lineHeight(20)
                  .width('100%')
              }
              this.buildAction()
              Text($r('app.string.web_article_note'))
                .fontSize(AppFont.Caption)
                .fontColor(AppTheme.TextTertiary)
                .lineHeight(18)
                .width('100%')
            }
            .width('100%')
            .constraintSize({ maxWidth: 720 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({
            left: AppSpace.Md, right: AppSpace.Md,
            bottom: WindowUtils.getBottomSafeVp() + AppSpace.Xl
          })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(SecondaryPageTheme.background($r('sys.color.background_primary')))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  buildHeader() {
    Row({ space: AppSpace.Sm }) {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(24)
        .fontColor([AppTheme.TextPrimary])
        .onClick((): void => {
          if (this.busy) WebArticleRuntime.get().cancel();
          this.navStack.pop();
        })
      Text($r('app.string.web_article_title'))
        .fontSize(AppFont.Title)
        .fontColor(AppTheme.TextPrimary)
        .fontWeight(FontWeight.Bold)
    }
    .width('100%')
    .padding({
      top: WindowUtils.getStatusBarHeightVp() + AppSpace.Sm,
      left: AppSpace.Md, right: AppSpace.Md, bottom: AppSpace.Md
    })
  }

  @Builder
  buildInput() {
    Row({ space: AppSpace.Sm }) {
      TextInput({ text: this.url, placeholder: $r('app.string.web_article_url_hint') })
        .layoutWeight(1)
        .height(48)
        .fontSize(AppFont.Body)
        .padding({ left: AppSpace.Sm, right: AppSpace.Sm })
        .caretColor(AppColor.Brand)
        .selectedBackgroundColor(AppColor.BrandSoft)
        .fontColor(AppTheme.TextPrimary)
        .backgroundColor(SecondaryPageTheme.surface($r('sys.color.comp_background_secondary')))
        .borderRadius(AppRadius.Xs)
        .enabled(!this.busy)
        .onChange((value: string): void => { this.url = value; })
      Button($r('app.string.web_article_paste'))
        .height(48)
        .fontSize(AppFont.Body)
        .fontColor(AppTheme.TextPrimary)
        .backgroundColor(SecondaryPageTheme.surface($r('sys.color.comp_background_secondary')))
        .borderRadius(AppRadius.Xs)
        .enabled(!this.busy)
        .onClick((): void => this.paste())
    }
    .width('100%')
  }

  @Builder
  buildProgress() {
    Row({ space: AppSpace.Sm }) {
      LoadingProgress().width(22).height(22).color(AppColor.Brand)
      Text(this.phase)
        .fontSize(AppFont.Body)
        .fontColor(AppTheme.TextSecondary)
        .layoutWeight(1)
      Button($r('app.string.web_article_cancel'))
        .height(32)
        .fontSize(AppFont.Caption)
        .fontColor(AppTheme.TextPrimary)
        .backgroundColor(SecondaryPageTheme.surface($r('sys.color.comp_background_secondary')))
        .borderRadius(AppRadius.Pill)
        .onClick((): void => { WebArticleRuntime.get().cancel(); })
    }
    .width('100%')
  }

  @Builder
  buildAction() {
    Button($r('app.string.web_article_start'))
      .width('100%')
      .height(48)
      .fontSize(AppFont.BodyL)
      .fontWeight(FontWeight.Medium)
      .fontColor(AppColor.OnBrand)
      .backgroundColor(AppColor.Brand)
      .borderRadius(AppRadius.Pill)
      .enabled(!this.busy)
      .onClick((): void => { this.start(); })
  }
}

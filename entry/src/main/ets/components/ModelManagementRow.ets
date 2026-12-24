import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
export struct ModelGroup {
  @Require @Param title: Resource;
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {}

  build() {
    Column() {
      Text(this.title).fontSize(AppFont.Body).fontWeight(FontWeight.Medium).fontColor(AppTheme.TextSecondary)
        .width('100%').padding({ left: AppSpace.Sm, top: AppSpace.Md, bottom: AppSpace.Xs })
      Column() {
        this.content()
      }.width('100%').borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface())
    }.width('100%')
  }
}

@ComponentV2
export struct ModelManagementRow {
  @Require @Param itemId: string;
  @Require @Param label: Resource;
  @Require @Param description: Resource;
  @Param metadata: ResourceStr = '';
  @Param summary: ResourceStr = '';
  @Param extension: boolean = false;
  @Param inline: boolean = false;
  @Param blocked: boolean = false;
  @Param switching: boolean = false;
  @Param removable: boolean = true;
  @Param showSwitch: boolean = false;
  @Param active: boolean = false;
  @Param processing: boolean = false;
  @Param cancellable: boolean = false;
  @Param status: ResourceStr = '';
  @Param importLabel: Resource = $r('app.string.comic_plugin_replace');
  @Event onImport: () => void = () => {};
  @Event onRemove: () => void = () => {};
  @Event onCancel: () => void = () => {};
  @Event onActive: (active: boolean) => void = () => {};
  @BuilderParam content: (close: () => void) => void = this.empty;
  @Local showDetails: boolean = false;
  @Local expanded: boolean = false;

  @Builder
  empty() {}

  private open(): void {
    if (this.inline) this.expanded = !this.expanded;
    else this.showDetails = true;
  }

  @Builder
  actions() {
    Row({ space: AppSpace.Sm }) {
      Button(this.importLabel).layoutWeight(1).height(42).fontSize(AppFont.Body)
        .backgroundColor(AppColor.BrandSoft).fontColor(AppColor.Brand)
        .enabled(!this.blocked && !this.processing)
        .onClick((): void => { this.showDetails = false; this.onImport(); })
        .id(`model-management-import-${this.itemId}`)
      Button($r('app.string.comic_plugin_remove')).layoutWeight(1).height(42).fontSize(AppFont.Body)
        .backgroundColor('#16E84040').fontColor('#E84040')
        .enabled(this.removable && !this.blocked && !this.processing)
        .onClick((): void => { this.showDetails = false; this.onRemove(); })
        .id(`model-management-remove-${this.itemId}`)
    }.width('100%')
  }

  @Builder
  details() {
    Scroll() {
      Column({ space: AppSpace.Sm }) {
        Text(this.label).fontSize(AppFont.TitleL).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
          .padding({ right: 40 })
        if (this.metadata) {
          Text(this.metadata).fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary)
        }
        if (this.extension) {
          Text($r('app.string.model_narration_dependency')).fontSize(AppFont.Caption).fontColor(AppColor.Brand)
            .padding({ left: AppSpace.Xs, right: AppSpace.Xs, top: AppSpace.Xxs, bottom: AppSpace.Xxs })
            .borderRadius(AppRadius.Sm).backgroundColor(AppColor.BrandSoft)
        }
        Text(this.description).fontSize(AppFont.Body).lineHeight(22).fontColor(AppTheme.TextSecondary)
        this.content((): void => { this.showDetails = false; })
        this.actions()
      }.width('100%').constraintSize({ maxWidth: 760 }).alignItems(HorizontalAlign.Start)
        .enabled(!this.switching)
        .padding({ left: AppSpace.Lg, right: AppSpace.Lg, top: AppSpace.Md,
          bottom: WindowUtils.getBottomSafeVp() + AppSpace.Lg })
    }.width('100%').scrollBar(BarState.Off)
  }

  build() {
    Column() {
      Row({ space: AppSpace.Sm }) {
        Row({ space: AppSpace.Xs }) {
          if (this.extension) {
            Row().width(5).height(5).borderRadius(3).backgroundColor(AppTheme.TextTertiary)
          }
          Text(this.label).fontSize(this.extension || this.inline ? AppFont.Body : AppFont.BodyL)
            .fontWeight(this.extension ? FontWeight.Regular : FontWeight.Medium)
            .fontColor(AppTheme.TextPrimary).layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.processing || this.summary) {
            Text(this.processing ? this.status : this.summary).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.layoutWeight(1).constraintSize({ minHeight: 48 })
          .onClick((): void => this.open()).id(`model-management-info-${this.itemId}`)
        if (this.processing) {
          InfinityLoadingIndicator({ indicatorSize: 18 })
        } else if (this.showSwitch) {
          Toggle({ type: ToggleType.Switch, isOn: this.active }).selectedColor(AppColor.Brand)
            .width(36).height(22).enabled(!this.blocked)
            .accessibilityText(this.label).onChange((active: boolean): void => this.onActive(active))
            .id(`model-management-toggle-${this.itemId}`)
        }
        if (this.processing && this.cancellable) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor([AppColor.Brand])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.common_cancel')).onClick((): void => this.onCancel())
        } else {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph(this.inline ? (this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')) :
              $r('sys.symbol.chevron_right')).fontSize(this.inline ? 14 : 20).fontColor([AppTheme.TextTertiary])
          }.width(28).height(40).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText(this.label).onClick((): void => this.open())
        }
      }.width('100%').padding({ left: this.inline ? 0 : this.extension ? AppSpace.Xl : AppSpace.Md,
        right: this.inline ? 0 : AppSpace.Xs })
      if (this.inline && this.expanded) {
        Column({ space: AppSpace.Xs }) {
          Text(this.description).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary).width('100%')
          this.actions()
        }.padding({ bottom: AppSpace.Sm })
      }
    }.width('100%').bindSheet($$this.showDetails, this.details(), {
      height: SheetSize.FIT_CONTENT, preferType: SheetType.BOTTOM, dragBar: true, showClose: true,
      backgroundColor: AppTheme.Surface
    })
  }
}

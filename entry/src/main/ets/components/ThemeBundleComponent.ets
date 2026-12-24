import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { ThemeBackgroundComponent } from './ThemeBackgroundComponent';
import { ThemeBackgroundScene } from '../model/AppThemeVisual';
import { ThemeIconComponent } from './ThemeIconComponent';
import { ThemeIconRole } from '../theme/ThemeIcons';
import { AppAppearance } from '../model/AppAppearance';
import { AppThemeBundle } from '../model/AppThemeBundle';
import { PreferenceService } from '../service/PreferenceService';
import { ThemePackageService } from '../service/ThemePackageService';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { ThemeBundles } from '../theme/ThemeBundles';
import { PhysicalBookCover } from './PhysicalBookCover';
import { MembershipState } from '../model/MembershipState';
import { VipFeatureBadge } from './VipFeatureBadge';
import { SettingsHintButton } from './SettingsHintButton';
import { ThemeEditorPreview } from './ThemeEditorPreview';
import { ThemeDraft } from '../model/ThemeDocument';

/** 套装预览只读取候选定义；点击应用后才持久化并通知现有页面。 */
@ComponentV2
export struct ThemeBundleComponent {
  @Event onEdit: (id: string) => void = () => {};
  @Event onMembershipRequired: () => void = () => {};
  @Local appearance: AppAppearance = AppAppearance.current;
  @Local applying: boolean = false;
  @Local applyingId: string = '';
  @Local previewId: string = 'default';
  @Local showPreview: boolean = false;
  @Computed
  private get options(): AppThemeBundle[] { return ThemeBundles.list(); }

  private isCurrent(bundle: AppThemeBundle): boolean {
    return this.appearance.themeBundleId === bundle.id;
  }

  private isTrial(bundle: AppThemeBundle): boolean {
    return this.appearance.trialThemeId === bundle.id;
  }

  private canTrial(bundle: AppThemeBundle): boolean {
    return MembershipState.featureEnabled && bundle.id !== ThemeBundles.DefaultId;
  }

  private trialBundle(bundle: AppThemeBundle): void {
    this.appearance.startThemeTrial(bundle.id, bundle.accent,
      bundle.custom ? this.appearance.savedMaterial : bundle.materialStyle);
    this.showPreview = false;
    this.showResult($r('app.string.theme_trial_started'));
  }

  private isCustomized(): boolean {
    const bundle: AppThemeBundle = ThemeBundles.resolve(this.appearance.themeBundleId);
    return this.appearance.accent !== bundle.accent;
  }

  private showResult(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // 页面离开或提示上下文不可用时，不改变已经完成的保存结果。
    }
  }

  private async applyBundle(id: string): Promise<void> {
    if (this.applying) return;
    this.applying = true;
    this.applyingId = id;
    try {
      await PreferenceService.applyThemeBundle(id);
      this.showResult($r('app.string.theme_bundle_changed'));
    } catch (error) {
      if (error instanceof Error && error.message === 'MEMBERSHIP_REQUIRED') {
        this.showPreview = false;
        this.showResult($r('app.string.membership_feature_required'));
        this.onMembershipRequired();
      } else {
        this.showResult($r('app.string.theme_bundle_failed'));
      }
    } finally {
      this.applying = false;
      this.applyingId = '';
    }
  }

  private async deleteBundle(bundle: AppThemeBundle): Promise<void> {
    if (this.applying) return;
    this.applying = true;
    try {
      if (this.appearance.savedThemeBundleId === bundle.id) {
        await PreferenceService.applyThemeBundle(ThemeBundles.DefaultId);
      } else if (this.isTrial(bundle)) {
        this.appearance.endThemeTrial();
      }
      await ThemePackageService.remove(bundle.id);
      this.showPreview = false;
      this.showResult($r('app.string.theme_editor_deleted'));
    } catch (_error) {
      this.showResult($r('app.string.theme_editor_failed'));
    } finally {
      this.applying = false;
    }
  }

  private async exportBundle(bundle: AppThemeBundle): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    this.applying = true;
    try {
      const draft: ThemeDraft = await ThemePackageService.draft(context, bundle.id);
      try {
        if (await ThemePackageService.exportPackage(context, draft)) {
          this.showResult($r('app.string.theme_editor_exported'));
        }
      } finally { await ThemePackageService.discard(draft); }
    } catch (_error) {
      this.showResult($r('app.string.theme_editor_failed'));
    } finally { this.applying = false; }
  }

  private async resetOverrides(): Promise<void> {
    if (this.applying) return;
    this.applying = true;
    this.applyingId = this.appearance.themeBundleId;
    try {
      await PreferenceService.resetThemeBundleOverrides();
      this.showResult($r('app.string.theme_bundle_changed'));
    } catch (_error) {
      this.showResult($r('app.string.theme_bundle_failed'));
    } finally {
      this.applying = false;
      this.applyingId = '';
    }
  }

  @Builder
  private preview(bundle: AppThemeBundle) {
    Stack({ alignContent: Alignment.TopStart }) {
      ThemeBackgroundComponent({ themeBundleId: bundle.id, preview: true, scene: ThemeBackgroundScene.Shelf })
      Column({ space: 12 }) {
        Row() {
          Text($r('app.string.theme_bundle_preview_label'))
            .fontSize(10).fontColor(bundle.visual.colors.textSecondary)
          Blank()
          ThemeIconComponent({ role: ThemeIconRole.Search, symbol: $r('sys.symbol.magnifyingglass'),
            iconSize: 17, tint: bundle.visual.colors.brand, themeBundleId: bundle.id })
          ThemeIconComponent({ role: ThemeIconRole.Filter, symbol: $r('sys.symbol.funnel'),
            iconSize: 17, tint: bundle.visual.colors.brand, themeBundleId: bundle.id }).margin({ left: 12 })
        }.width('100%')
        Column({ space: 4 }) {
          Text($r('app.string.theme_bundle_preview_title')).fontSize(17).fontWeight(FontWeight.Bold)
            .fontColor(bundle.visual.colors.textPrimary).width('100%')
          Text($r('app.string.theme_bundle_preview_subtitle')).fontSize(10)
            .fontColor(bundle.visual.colors.textSecondary).width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
        Row({ space: 16 }) {
          Column({ space: 6 }) {
            PhysicalBookCover({ imgWidth: 66, themeBundleId: bundle.id })
            Text($r('app.string.theme_bundle_preview_book')).fontSize(10)
              .fontColor(bundle.visual.colors.textPrimary).maxLines(1)
          }
          Column({ space: 6 }) {
            PhysicalBookCover({ imgWidth: 66, localPlaceholder: true, themeBundleId: bundle.id })
            Text($r('app.string.theme_bundle_preview_local')).fontSize(10)
              .fontColor(bundle.visual.colors.textPrimary).maxLines(1)
          }
          Blank()
        }.width('100%')
        Row({ space: 6 }) {
          ThemeIconComponent({ role: ThemeIconRole.Shelf, symbol: $r('sys.symbol.bookshelf'),
            iconSize: 14, tint: bundle.visual.colors.brand, themeBundleId: bundle.id })
          Text($r('app.string.theme_bundle_preview_collection')).fontSize(10)
            .fontColor(bundle.visual.colors.brand)
          Blank()
          ThemeIconComponent({ role: ThemeIconRole.Home, symbol: $r('sys.symbol.house_fill'),
            iconSize: 14, tint: bundle.visual.colors.textSecondary, themeBundleId: bundle.id })
          ThemeIconComponent({ role: ThemeIconRole.Record, symbol: $r('sys.symbol.clock'),
            iconSize: 14, tint: bundle.visual.colors.textSecondary, themeBundleId: bundle.id }).margin({ left: 18 })
          ThemeIconComponent({ role: ThemeIconRole.Profile, symbol: $r('sys.symbol.person_fill'),
            iconSize: 14, tint: bundle.visual.colors.textSecondary, themeBundleId: bundle.id }).margin({ left: 18 })
        }.width('100%').margin({ top: 2 })
      }.width('100%').padding(18).alignItems(HorizontalAlign.Start)
    }.width('100%').height(262).borderRadius(AppRadius.Md).clip(true)
    .backgroundColor(bundle.visual.colors.background)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private bundleCard(bundle: AppThemeBundle) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 8 }) {
        Stack() {
          ThemeBackgroundComponent({ themeBundleId: bundle.id, preview: true })
          PhysicalBookCover({ imgWidth: 46, themeBundleId: bundle.id })
        }.width('100%').height(112).borderRadius(AppRadius.Sm).clip(true)
        Text(bundle.name).fontSize(AppFont.Caption).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TextPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.isTrial(bundle) ? $r('app.string.theme_trial_active') :
          this.isCurrent(bundle) ? $r('app.string.theme_bundle_applied') :
          $r('app.string.theme_bundle_preview_label')).fontSize(10)
          .fontColor(this.isCurrent(bundle) ? AppColor.Brand : AppTheme.TextSecondary)
      }.width('100%').padding(6)
    }.width('100%').borderRadius(AppRadius.Md).backgroundColor(SecondaryPageTheme.surface())
    .border({ width: this.isCurrent(bundle) ? 1.5 : 1,
      color: this.isCurrent(bundle) ? AppColor.Brand : AppTheme.Divider })
    .onClick(() => {
      this.previewId = bundle.id;
      this.showPreview = true;
    })
  }

  @Builder
  private previewSheet() {
    Scroll() {
      this.previewCard(ThemeBundles.resolve(this.previewId))
    }.width('100%').height('100%')
    .padding({ top: 18, left: AppSpace.Md, right: AppSpace.Md, bottom: AppSpace.Lg })
    .scrollBar(BarState.Off)
  }

  @Builder
  private previewCard(bundle: AppThemeBundle) {
    Column({ space: AppSpace.Sm }) {
      if (bundle.packaged) {
        ThemeEditorPreview({ bundle: bundle, scene: 'home', night: this.appearance.darkMode })
      } else {
        this.preview(bundle)
      }
      Row({ space: AppSpace.Xs }) {
        Text(bundle.name).fontSize(AppFont.BodyL).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TextPrimary).flexShrink(1)
        SettingsHintButton({ title: bundle.name, message: bundle.description })
        Blank()
        if (this.isCurrent(bundle)) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(14).fontColor([AppColor.Brand])
            Text(this.isTrial(bundle) ? $r('app.string.theme_trial_active') : $r('app.string.theme_bundle_applied'))
              .fontSize(AppFont.Caption).fontColor(AppColor.Brand)
          }
        }
      }.width('100%')
      Row({ space: AppSpace.Sm }) {
        if (this.canTrial(bundle)) {
          Button({ type: ButtonType.Normal }) {
            Text(this.isTrial(bundle) ? $r('app.string.theme_trial_remaining', this.appearance.trialTimeText) :
              $r('app.string.theme_trial_action'))
              .fontSize(AppFont.Body).fontWeight(FontWeight.Medium).fontColor(AppColor.Brand)
              .maxLines(1).minFontSize(11).maxFontSize(AppFont.Body)
          }.layoutWeight(1).height(44).borderRadius(AppRadius.Sm).backgroundColor(AppColor.BrandSoft)
            .enabled(!this.applying && !this.isTrial(bundle)).onClick((): void => this.trialBundle(bundle))
        }
        Button({ type: ButtonType.Normal }) {
          Row({ space: AppSpace.Xs }) {
            if (MembershipState.featureEnabled && bundle.id !== ThemeBundles.DefaultId) { VipFeatureBadge() }
            if (this.applying && this.applyingId === bundle.id) {
              InfinityLoadingIndicator({ indicatorSize: 18 })
            }
            Text(this.applying && this.applyingId === bundle.id ? $r('app.string.theme_bundle_applying') :
              $r('app.string.theme_bundle_apply'))
              .fontSize(AppFont.Body).fontWeight(FontWeight.Medium)
              .fontColor(bundle.visual.colors.onBrand).maxLines(1).minFontSize(11).maxFontSize(AppFont.Body)
          }.justifyContent(FlexAlign.Center)
        }.layoutWeight(1).height(44).borderRadius(AppRadius.Sm)
          .backgroundColor(bundle.visual.colors.brand)
          .enabled(!this.applying)
          .onClick(() => this.applyBundle(bundle.id))
      }.width('100%')
      Row({ space: AppSpace.Xs }) {
        Button($r('app.string.theme_editor_export'), { type: ButtonType.Normal })
          .layoutWeight(1).height(40).borderRadius(AppRadius.Sm).fontSize(AppFont.Body)
          .fontColor(AppColor.Brand).backgroundColor(AppColor.BrandSoft)
          .enabled(!this.applying).onClick((): void => { this.exportBundle(bundle); })
        Button(bundle.custom ? $r('app.string.common_edit') : $r('app.string.theme_editor_create'),
          { type: ButtonType.Normal })
          .layoutWeight(1).height(40).borderRadius(AppRadius.Sm).fontSize(AppFont.Body)
          .fontColor(AppColor.Brand).backgroundColor(AppColor.BrandSoft)
          .enabled(!this.applying)
          .onClick((): void => { this.showPreview = false; this.onEdit(bundle.id); })
        if (bundle.custom) {
          Button($r('app.string.common_delete'), { type: ButtonType.Normal })
            .layoutWeight(1).height(40).borderRadius(AppRadius.Sm).fontSize(AppFont.Body)
            .fontColor($r('sys.color.warning')).backgroundColor('#14E84026')
            .enabled(!this.applying).onClick((): void => { this.deleteBundle(bundle); })
        }
      }.width('100%')
    }.width('100%').padding(AppSpace.Sm).borderRadius(AppRadius.Lg)
    .backgroundColor(AppTheme.Surface)
    .border({ width: this.isCurrent(bundle) ? 1.5 : 1,
      color: this.isCurrent(bundle) ? AppColor.Brand : AppTheme.Divider })
  }

  build() {
    Column({ space: AppSpace.Md }) {
      Row({ space: AppSpace.Xs }) {
        Text($r('app.string.theme_bundle_title')).fontSize(AppFont.BodyL).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TextPrimary)
        SettingsHintButton({ title: $r('app.string.theme_bundle_title'), message: $r('app.string.theme_bundle_hint') })
      }.width('100%')
      if (this.appearance.trialThemeId.length > 0) {
        Row({ space: AppSpace.Sm }) {
          SymbolGlyph($r('sys.symbol.clock')).fontSize(18).fontColor([AppColor.Brand])
          Column({ space: 3 }) {
            Text(ThemeBundles.resolve(this.appearance.trialThemeId).name)
              .fontSize(AppFont.Body).fontWeight(FontWeight.Medium).fontColor(AppTheme.TextPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text($r('app.string.theme_trial_restore_hint')).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Text(this.appearance.trialTimeText).fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppColor.Brand)
        }.width('100%').padding(12).backgroundColor(AppColor.BrandSoft).borderRadius(AppRadius.Md)
      }
      GridRow({ columns: 3, gutter: { x: 10, y: 12 } }) {
        ForEach(this.options, (bundle: AppThemeBundle) => {
          GridCol() {
            this.bundleCard(bundle)
          }
        }, (bundle: AppThemeBundle): string => bundle.id + ':' + this.appearance.themeRevision.toString())
      }
      if (this.isCustomized()) {
        Button($r('app.string.theme_bundle_reset_overrides'))
          .fontSize(AppFont.Body).fontColor(AppColor.Brand).backgroundColor(SecondaryPageTheme.surface())
          .enabled(!this.applying).onClick(() => this.resetOverrides())
      }
      if (this.appearance.themeBundleId !== 'default' || this.isCustomized()) {
        Button($r('app.string.theme_bundle_restore'))
          .fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary).backgroundColor(Color.Transparent)
          .enabled(!this.applying).onClick(() => this.applyBundle('default'))
      }
    }.width('100%')
    .bindSheet($$this.showPreview, this.previewSheet(), {
      height: SheetSize.LARGE, preferType: SheetType.BOTTOM, dragBar: true, showClose: true,
      backgroundColor: AppTheme.SettingsBackground,
      onDisappear: (): void => { this.showPreview = false; }
    })
  }
}

import { HdsTabs } from '@kit.UIDesignKit';
import { AppColor, AppTheme, AppMaterial } from '../theme/Theme';
import { HdsCompat } from '../utils/HdsCompat';
import { PlatformCompat } from '../utils/PlatformCompat';

/** HDS 内部阴影必须在最终合成层按胶囊裁剪；普通圆角或 shadow(0) 不能代替。 */
class ImmersiveSummaryClip implements AttributeModifier<CommonAttribute> {
  private radius: number;

  constructor(radius: number) { this.radius = radius; }

  applyNormalAttribute(node: CommonAttribute): void {
    if (PlatformCompat.floatingTabs) node.borderRadius(this.radius, RenderStrategy.OFFSCREEN);
    else node.borderRadius(this.radius);
    node.clip(true);
  }
}

/** 详情标签沿用顶栏的 HDS 沉浸材质，阅听统计保留原有胶囊材质。 */
@ComponentV2
export struct ImmersiveSummaryTag {
  @Param icon: Resource = $r('sys.symbol.clock');
  @Param label: ResourceStr = '';
  @Param value: ResourceStr = '';
  @Param neutralText: boolean = false;
  @Param compact: boolean = false;
  @Param compactIcon: Resource | null = null;

  @Computed
  private get measuredWidth(): number {
    const ui = this.getUIContext();
    const measure = ui.getMeasureUtils();
    if (this.compact) {
      const withIcon = this.compactIcon !== null;
      const textWidth = measure.measureText({ textContent: this.value, fontSize: 13,
        fontWeight: withIcon ? FontWeight.Medium : FontWeight.Regular });
      const iconWidth = withIcon ? ui.fp2px(13) + measure.measureText({ textContent: ' ', fontSize: 13 }) : 0;
      return Math.ceil(ui.px2vp(textWidth + iconWidth)) + 10;
    }
    const labelWidth = measure.measureText({ textContent: this.label, fontSize: 12 });
    const spaceWidth = measure.measureText({ textContent: ' ', fontSize: 12 });
    const valueWidth = measure.measureText({ textContent: this.value, fontSize: 12, fontWeight: FontWeight.Medium });
    return Math.ceil(ui.px2vp(labelWidth + spaceWidth + valueWidth)) + 36;
  }

  @Computed
  private get measuredHeight(): number {
    const ui = this.getUIContext();
    if (this.compact) return Math.ceil(ui.px2vp(ui.fp2px(22))) + 4;
    const size = ui.getMeasureUtils().measureTextSize({ textContent: this.value, fontSize: 12,
      fontWeight: FontWeight.Medium, maxLines: 1 });
    return Math.ceil(ui.px2vp(Number(size.height))) + 12;
  }

  @Builder
  backdrop() {
    Stack().width('100%').height('100%')
  }

  @Builder
  private compactValue() {
    Text() {
      if (this.compactIcon !== null) {
        SymbolSpan(this.compactIcon).fontSize(13).fontColor([AppColor.Brand])
        Span(' ')
      }
      Span(this.value).fontWeight(this.compactIcon !== null ? FontWeight.Medium : FontWeight.Regular)
    }.fontSize(13).fontColor(this.compactIcon !== null ? AppColor.Brand : $r('sys.color.font_secondary'))
      .lineHeight(22).maxLines(1)
      .translate({ y: this.compactIcon !== null ? -2 : -1 })
  }

  build() {
    Stack() {
      if (!this.compact && PlatformCompat.immersiveMaterial) {
        Row().width('100%').height('100%')
          .attributeModifier(AppMaterial.modifier(AppMaterial.SurfaceClean))
          .border({ width: 0.5, color: AppColor.GlassStroke, radius: this.measuredHeight / 2 })
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      } else if (HdsCompat.materialSupported) {
        HdsTabs({ barPosition: BarPosition.End, index: 0 }) {
          TabContent() { Column() }.height(this.measuredHeight).tabBar(this.backdrop())
        }
        .barMode(BarMode.Fixed).barHeight(this.measuredHeight).barOverlap(true)
        .barFloatingStyle({
          barWidth: { smallWidth: this.measuredWidth,
            mediumWidth: this.measuredWidth,
            largeWidth: this.measuredWidth },
          systemMaterialEffect: HdsCompat.material,
          barSideMargin: 0, barBottomMargin: 0,
          gradientMask: { maskColor: '#00000000', maskHeight: this.measuredHeight },
          adaptToHandedness: false, thermoCtrl: true, barOpacity: 1
        })
        .scrollable(false).onContentWillChange((): boolean => false)
        .width(this.measuredWidth).height(this.measuredHeight)
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
      } else {
        Row().width('100%').height('100%')
          .backgroundColor($r('sys.color.comp_background_primary'))
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
          .border({ width: 0.5, color: $r('sys.color.comp_divider'), radius: this.measuredHeight / 2 })
          .borderRadius(this.measuredHeight / 2)
          .clip(true)
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
      if (this.compact) {
        this.compactValue()
      } else {
        Row({ space: 4 }) {
          SymbolGlyph(this.icon).fontSize(12).fontColor([AppColor.Brand])
          Text() {
            Span(this.label).fontColor(this.neutralText ? $r('sys.color.font_secondary') : AppTheme.TextSecondary)
            Span(' ')
            Span(this.value).fontSize(12).fontColor(this.neutralText ? $r('sys.color.font_primary') : AppTheme.TextPrimary).fontWeight(FontWeight.Medium)
          }.fontSize(12).maxLines(1)
        }.width('100%').padding({ left: 10, right: 10 })
      }
    }.width(this.measuredWidth).height(this.measuredHeight)
      .attributeModifier(new ImmersiveSummaryClip(this.measuredHeight / 2))
      .hitTestBehavior(HitTestMode.None)
  }
}

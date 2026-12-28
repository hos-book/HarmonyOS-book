import { HdsTabs } from '@kit.UIDesignKit';
import { PlatformCompat } from '../utils/PlatformCompat';
import { HdsCompat } from '../utils/HdsCompat';
import { AppColor, AppTheme, ShelfFilterSurface, AppFloatShadow } from '../theme/Theme';
import { ThemeButtonRole } from '../model/AppThemeVisual';
import { ThemeIconRole } from '../theme/ThemeIcons';
import { ThemeIconComponent } from './ThemeIconComponent';

class ImmersiveCircleClip implements AttributeModifier<CommonAttribute> {
  private radius: number;
  private material: boolean;
  private customImage: boolean;

  constructor(radius: number, material: boolean, customImage: boolean) {
    this.radius = radius;
    this.material = material;
    this.customImage = customImage;
  }

  applyNormalAttribute(node: CommonAttribute): void {
    if (this.customImage) {
      node.borderRadius(0);
      node.clip(false);
      return;
    }
    if (this.material && PlatformCompat.floatingTabs) node.borderRadius(this.radius, RenderStrategy.OFFSCREEN);
    else node.borderRadius(this.radius);
    node.clip(true);
  }
}

/** 圆形按钮默认使用 HDS 浮动栏材质，可选书架分类栏材质。 */
@ComponentV2
export struct ImmersiveCircleButton {
  @Param icon: Resource = $r('sys.symbol.arrow_clockwise');
  @Param themeIconRole: ThemeIconRole = ThemeIconRole.None;
  @Param themeButtonRole: ThemeButtonRole = ThemeButtonRole.None;
  @Param label: Resource = $r('app.string.content_reload');
  @Param diameter: number = 40;
  @Param iconSize: number = 24;
  /** 使用自定义图标内容（如播放页动态声波、带数值的音量入口），仍复用同一圆形材质与点击态。 */
  @Param useCustomIcon: boolean = false;
  @BuilderParam customIcon: () => void = this.emptyIcon;
  /** 仅保留透明圆底与外描边圆环，不使用沉浸/磨砂材质与模糊。 */
  @Param ringOnly: boolean = false;
  /** ringOnly 模式的外圈描边色，默认跟随主题分割线色。 */
  @Param ringColor: ResourceColor | undefined = undefined;
  /** 密集工具栏使用原生薄磨砂按钮，避免每个入口创建 HdsTabs 智感材质宿主。 */
  @Param useMaterial: boolean = true;
  @Param useShelfFilterStyle: boolean = false;
  /** 阅读、漫画、播放页顶部按钮保持无投影。 */
  @Param floatShadow: boolean = true;
  /** 图标色；已选态（如已加入书架）传品牌色。 */
  @Param iconColor: ResourceColor | undefined = undefined;
  @Param longPressEnabled: boolean = false;
  @Event onPress: () => void = () => {};
  @Event onLongPress: () => void = () => {};
  @Local touching: boolean = false;
  @Local touchX: number = 20;
  @Local touchY: number = 20;
  private longPressAccepted: boolean = false;

  private buttonImage(): ResourceStr | undefined {
    return AppTheme.resolve().visual.buttons.get(this.themeButtonRole);
  }

  private updateTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) this.longPressAccepted = false;
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.touching = false;
    } else if (event.touches.length > 0) {
      this.touchX = Math.max(0, Math.min(this.diameter, event.touches[0].x));
      this.touchY = Math.max(0, Math.min(this.diameter, event.touches[0].y));
      this.touching = true;
    }
  }

  private handlePress(): void {
    // 长按成功后的同一次抬手不能再点击解锁；下次按下才恢复短按。
    if (!this.longPressAccepted) this.onPress();
  }

  private handleLongPress(): void {
    if (!this.longPressEnabled) return;
    this.longPressAccepted = true;
    this.onLongPress();
  }

  private judgeLongPress(info: GestureInfo): GestureJudgeResult {
    return info.tag === 'immersive-circle-long-press' && !this.longPressEnabled ?
      GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
  }

  @Builder
  materialContent() {
    Stack().width('100%').height('100%')
  }

  @Builder
  emptyIcon(): void {
  }

  @Builder
  iconContent() {
    if (this.useCustomIcon) {
      this.customIcon()
    } else {
      ThemeIconComponent({ role: this.themeIconRole, symbol: this.icon,
        iconSize: this.iconSize, tint: this.iconColor ?? AppTheme.IconPrimary })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.buttonImage() !== undefined) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Image(this.buttonImage() ?? '').width(this.diameter).height(this.diameter)
            .objectFit(ImageFit.Contain).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        }.width(this.diameter).height(this.diameter).padding(0).borderRadius(0)
          .backgroundColor(Color.Transparent).opacity(this.touching ? 0.78 : 1)
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      } else if (this.ringOnly) {
        Button({ type: ButtonType.Circle, stateEffect: false }) { this.iconContent() }
          .width(this.diameter).height(this.diameter).padding(0)
          .backgroundColor(Color.Transparent)
          .border({ width: 1, color: this.ringColor ?? AppTheme.Divider })
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      } else if (!this.useMaterial) {
        Button({ type: ButtonType.Circle }) { this.iconContent() }
          .width(this.diameter).height(this.diameter).padding(0)
          .backgroundColor(Color.Transparent)
          .backgroundEffect({ radius: 12, saturation: 1, brightness: 1,
            color: $r('app.color.shelf_toolbar_background') })
          .border({ width: 0.5, color: AppTheme.Divider })
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      } else if (this.useShelfFilterStyle) {
        Button({ type: ButtonType.Circle, stateEffect: false }) { this.iconContent() }
          .width(this.diameter).height(this.diameter).padding(0).borderRadius(this.diameter / 2)
          .backgroundColor(Color.Transparent)
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      } else if (HdsCompat.materialSupported) {
        HdsTabs({ barPosition: BarPosition.End, index: 0 }) {
          TabContent() { Column() }.height(this.diameter).tabBar(this.materialContent())
        }
        .barMode(BarMode.Fixed).barHeight(this.diameter).barOverlap(true)
        .barFloatingStyle({
          barWidth: { smallWidth: this.diameter, mediumWidth: this.diameter, largeWidth: this.diameter },
          systemMaterialEffect: HdsCompat.material,
          barSideMargin: 0, barBottomMargin: 0,
          gradientMask: { maskColor: '#00000000', maskHeight: this.diameter },
          adaptToHandedness: false, thermoCtrl: true, barOpacity: 1
        })
        .scrollable(false).onContentWillChange((): boolean => false)
        .width(this.diameter).height(this.diameter)
        Button({ type: ButtonType.Circle, stateEffect: false }) { this.iconContent() }
          .width(this.diameter).height(this.diameter).padding(0).backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.Transparent)
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      } else {
        Button({ type: ButtonType.Circle }) { this.iconContent() }
          .width(this.diameter).height(this.diameter).padding(0).backgroundColor(AppTheme.Surface)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
          .border({ width: 0.5, color: AppTheme.Divider })
          .onTouch((event: TouchEvent): void => this.updateTouch(event))
          .accessibilityText(this.label).onClick((): void => this.handlePress())
          .priorityGesture(LongPressGesture({ repeat: false, duration: 500 })
            .tag('immersive-circle-long-press').onAction((): void => this.handleLongPress()))
          .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult => this.judgeLongPress(info))
      }
      if (this.buttonImage() === undefined) {
        Row().width(this.diameter).height(this.diameter).borderRadius(this.diameter / 2)
          .radialGradient({ center: [this.touchX, this.touchY], radius: this.diameter,
            colors: [[AppColor.BrandSoft, 0], [Color.Transparent, 1]] })
          .opacity(this.touching ? 1 : 0).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width(this.diameter).height(this.diameter)
      .attributeModifier(this.useShelfFilterStyle && this.useMaterial && !this.ringOnly &&
        this.buttonImage() === undefined ?
        new ShelfFilterSurface(this.diameter / 2) :
        new ImmersiveCircleClip(this.diameter / 2, this.useMaterial && !this.ringOnly, this.buttonImage() !== undefined))
      .shadow(this.floatShadow && this.buttonImage() === undefined ? AppFloatShadow.Button : AppFloatShadow.None)
  }
}

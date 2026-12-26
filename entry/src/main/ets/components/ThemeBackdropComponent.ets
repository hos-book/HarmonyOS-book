import { ThemePageBackdrop } from '../model/ThemeDocument';
import { WindowUtils } from '../utils/WindowUtils';
import { motionBackgroundExtension } from '../model/AppBackground';
import { ThemeMotionBackground } from './ThemeMotionBackground';

@ComponentV2
export struct ThemeBackdropComponent {
  @Param backdrop: ThemePageBackdrop = new ThemePageBackdrop();
  @Param night: boolean = false;
  @Param eagerLoad: boolean = false;
  @Param motionActive: boolean = true;
  /** 内容区相对搜索栏/标题栏下沿的上移量；首页横幅与主景按同一上移量收拢可用空间。 */
  @Param contentTopLift: number = 0;
  @Local viewportWidth: number = 1;
  @Local viewportHeight: number = 1;
  @Local sourceWidth: number = 1;
  @Local sourceHeight: number = 1;

  private isBanner(): boolean {
    return this.backdrop.heroHeight > 0 && this.sourceWidth >= 2 * this.sourceHeight;
  }

  private bannerTop(): number {
    return Math.min(WindowUtils.getStatusBarHeightVp() + 56, this.viewportHeight * 0.16);
  }

  private bannerSpace(): number {
    return Math.max(0, this.viewportHeight * this.backdrop.heroHeight / 100 - this.contentTopLift - this.bannerTop());
  }

  private imageScale(): number {
    const widthScale: number = (this.viewportWidth + this.backdrop.blur * 4) / this.sourceWidth;
    if (this.isBanner()) return Math.min(this.viewportWidth / this.sourceWidth, this.bannerSpace() / this.sourceHeight);
    const scale: number = this.backdrop.heroHeight > 0 ? widthScale :
      Math.max(widthScale, (this.viewportHeight + this.backdrop.blur * 4) / this.sourceHeight);
    return scale * this.backdrop.scale / 100;
  }

  private imageWidth(): number {
    return this.sourceWidth * this.imageScale();
  }

  private imageHeight(): number {
    return this.sourceHeight * this.imageScale();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.backdrop.mode === 'layered' && this.backdrop.image.length > 0) {
        Image(this.backdrop.image).width('100%').height('100%').objectFit(ImageFit.Fill)
        if (this.backdrop.winterScene) {
          Stack() {
            Image(this.backdrop.layerCenter).width('110%').height('115%').objectFit(ImageFit.Fill).blur(36)
            Column().width('100%').height('100%')
              .linearGradient({ direction: GradientDirection.Bottom,
                colors: [['#25FFFFFF', 0], ['#66FFFFFF', 0.56], ['#00FFFFFF', 1]] })
              .blendMode(BlendMode.DST_IN)
          }.width('100%').height(Math.max(0, this.bannerTop() +
            this.backdrop.layerHeight(this.viewportWidth, this.viewportHeight) * 0.56 - this.contentTopLift))
          .clip(true).blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
        }
      } else if (this.backdrop.mode === 'image' && motionBackgroundExtension(this.backdrop.image).length > 0) {
        ThemeMotionBackground({ source: this.backdrop.image, active: this.motionActive,
          zoom: this.backdrop.scale, focusX: this.backdrop.positionX,
          focusY: this.backdrop.positionY, blurRadius: this.backdrop.blur })
      } else if (this.backdrop.mode === 'image' && this.backdrop.image.length > 0) {
        Image(this.backdrop.image).width(this.imageWidth()).height(this.imageHeight()).objectFit(ImageFit.Fill)
          .syncLoad(this.eagerLoad)
          .position({ x: (this.viewportWidth - this.imageWidth()) * (this.isBanner() ? 0.5 : this.backdrop.positionX / 100),
            y: this.isBanner() ? this.bannerTop() + (this.bannerSpace() - this.imageHeight()) / 2 :
              Math.min(0, this.viewportHeight - this.imageHeight()) * this.backdrop.positionY / 100 })
          .blur(this.backdrop.blur)
          .onComplete((event): void => {
            if (event && event.width > 0 && event.height > 0) {
              this.sourceWidth = event.width;
              this.sourceHeight = event.height;
            }
          })
        if (this.isBanner()) {
          Column().width(this.imageWidth()).height(this.imageHeight())
            .position({ x: (this.viewportWidth - this.imageWidth()) / 2,
              y: this.bannerTop() + (this.bannerSpace() - this.imageHeight()) / 2 })
            .linearGradient({ angle: 180, colors: [[this.backdrop.color, 0], [Color.Transparent, 0.06],
              [Color.Transparent, 0.9], [this.backdrop.color, 1]] })
        } else if (this.backdrop.heroHeight > 0 && this.imageHeight() < this.viewportHeight) {
          Column().width('100%').height(this.imageHeight())
            .linearGradient({ angle: 180, colors: [[Color.Transparent, 0.76], [this.backdrop.color, 1]] })
        }
      }
      Column().width('100%').height('100%').backgroundColor(this.night ? '#0D0D0D' : '#FFFFFF')
        .opacity(this.backdrop.veil / 100)
    }.width('100%').height('100%').clip(true).backgroundColor(this.backdrop.color)
      .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS).accessibilityLevel('no')
      .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
        this.viewportWidth = Number(current.width);
        this.viewportHeight = Number(current.height);
      })
  }
}

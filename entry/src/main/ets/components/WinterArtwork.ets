import { AppTheme } from '../theme/Theme';

/** 场景按原画比例定位，柔边局部图层只动画化合成属性。 */
@ComponentV2
export struct WinterArtwork {
  @Require @Param scene: string;
  @Require @Param source: ResourceStr;
  @Require @Param artHeight: number;
  @Local playing: boolean = false;
  @Local wide: boolean = false;

  private contentLift(): number {
    if (this.scene !== 'home') return 0;
    return Math.min(AppTheme.HomeContentTopLift, this.artHeight * 0.1);
  }

  private maskColors(): Array<[ResourceColor, number]> {
    const shift: number = this.contentLift() / Math.max(1, this.artHeight);
    if (shift <= 0) {
      return [['#00FFFFFF', 0], ['#ABFFFFFF', 0.09], ['#FFFFFFFF', 0.2],
        ['#FFFFFFFF', 0.74], ['#B0FFFFFF', 0.87], ['#00FFFFFF', 1]];
    }
    return [['#00FFFFFF', 0], ['#00FFFFFF', shift], ['#ABFFFFFF', shift + 0.09],
      ['#FFFFFFFF', shift + 0.2], ['#FFFFFFFF', 0.74], ['#B0FFFFFF', 0.87], ['#00FFFFFF', 1]];
  }

  // 只给插画局部图层绑定往复动画，轮播继续独立响应翻牌手势。
  private loopMotion(duration: number): AnimateParam {
    return { duration: this.playing ? duration : 0, curve: Curve.EaseInOut,
      iterations: this.playing ? -1 : 1, playMode: PlayMode.Alternate };
  }

  @Builder
  patch(x: string, y: string, radius: number, pivot: string, lift: number, stretch: number,
    startAngle: number, endAngle: number, duration: number) {
    Stack() {
      Image(this.source).width('100%').height('100%').objectFit(ImageFit.Fill)
      Column().width('100%').height('100%')
        .radialGradient({ center: [x, y], radius: this.artHeight * radius,
          colors: [['#FFFFFFFF', 0], ['#FFFFFFFF', 0.58], ['#00FFFFFF', 1]] })
        .blendMode(BlendMode.DST_IN)
    }.width('100%').height('100%')
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .scale({ x: 1, y: this.playing ? 1 + stretch : 1, centerX: x, centerY: pivot })
    .rotate({ angle: this.playing ? endAngle : startAngle, centerX: x, centerY: pivot })
    .translate({ y: this.playing ? -this.artHeight * lift : 0 })
    .animation(this.loopMotion(duration))
  }

  @Builder
  illustration() {
    Stack() {
      if (this.scene === 'profile') {
        this.patch('79%', '32%', 0.33, '54%', 0.008, 0.025, 0, 0, 2100)
        Column().width('100%').height('100%')
          .radialGradient({ center: ['92.8%', '19%'], radius: this.artHeight * 0.19,
            colors: [['#FFFFF6BC', 0], ['#A0FFC451', 0.35], ['#00FFAB36', 1]] })
          .opacity(this.playing ? 0.94 : 0.12)
          .animation(this.loopMotion(1650))
      } else {
        Image(this.source).width('100%').height('100%').objectFit(ImageFit.Fill)
        this.patch(this.scene === 'record' ? '47%' : '50%', '43%', 0.53, '71%',
          0.009, 0.026, 0, 0, 2100)
        if (this.scene === 'home') {
          this.patch('75%', '32%', 0.27, '56%', 0, 0, -2, 2, 1650)
        } else if (this.scene === 'shelf') {
          this.patch('27%', '48%', 0.15, '60%', 0.022, 0.09, 0, 5, 1650)
        } else if (this.scene === 'record') {
          this.patch('75%', '41%', 0.27, '59%', 0, 0, -2.5, 2.5, 950)
        }
      }
      if (this.wide) {
        Column().width('100%').height('100%')
          .linearGradient({ direction: GradientDirection.Right,
            colors: [['#00FFFFFF', 0], ['#FFFFFFFF', 0.09], ['#FFFFFFFF', 0.91],
              [this.scene === 'profile' ? '#FFFFFFFF' : '#00FFFFFF', 1]] })
          .blendMode(BlendMode.DST_IN)
      }
    }.width('100%').height('100%')
    .constraintSize({ maxWidth: this.scene === 'profile' ? '100%' : this.artHeight * 3.2 })
    .translate({ y: this.contentLift() })
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
  }

  build() {
    Stack({ alignContent: this.scene === 'profile' ? Alignment.End : Alignment.Center }) {
      if (this.wide) {
        Image(this.source).width('100%').height('100%').objectFit(ImageFit.Fill).blur(32)
      }
      this.illustration()
      if (this.scene !== 'profile') {
        Column().width('100%').height('100%')
          .linearGradient({ direction: GradientDirection.Bottom, colors: this.maskColors() })
          .blendMode(BlendMode.DST_IN)
      }
    }.width('100%').height(this.artHeight).clip(true)
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      this.wide = this.scene !== 'profile' && Number(size.width) > this.artHeight * 3.2;
    })
    .onVisibleAreaChange([0], (visible: boolean, ratio: number): void => {
      this.playing = visible && ratio > 0;
    })
  }
}

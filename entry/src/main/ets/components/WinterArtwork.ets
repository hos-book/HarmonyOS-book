/** 场景按原画比例定位，柔边局部图层只动画化合成属性。 */
@ComponentV2
export struct WinterArtwork {
  @Require @Param scene: string;
  @Require @Param source: ResourceStr;
  @Require @Param artHeight: number;
  @Local breath: number = 0;
  @Local accent: number = 0;
  @Local wide: boolean = false;

  private play(visible: boolean): void {
    if (!visible) {
      this.getUIContext().animateTo({ duration: 0 }, (): void => {
        this.breath = 0;
        this.accent = 0;
      });
      return;
    }
    this.getUIContext().animateTo({ duration: 2100, curve: Curve.EaseInOut,
      iterations: -1, playMode: PlayMode.Alternate }, (): void => {
      this.breath = 1;
    });
    this.getUIContext().animateTo({ duration: this.scene === 'record' ? 950 : 1650,
      curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate }, (): void => {
      this.accent = 1;
    });
  }

  @Builder
  patch(x: string, y: string, radius: number, pivot: string, lift: number, angle: number, stretch: number) {
    Stack() {
      Image(this.source).width('100%').height('100%').objectFit(ImageFit.Fill)
      Column().width('100%').height('100%')
        .radialGradient({ center: [x, y], radius: this.artHeight * radius,
          colors: [['#FFFFFFFF', 0], ['#FFFFFFFF', 0.58], ['#00FFFFFF', 1]] })
        .blendMode(BlendMode.DST_IN)
    }.width('100%').height('100%')
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .scale({ x: 1, y: 1 + stretch, centerX: x, centerY: pivot })
    .rotate({ angle: angle, centerX: x, centerY: pivot })
    .translate({ y: -this.artHeight * lift })
  }

  @Builder
  illustration() {
    Stack() {
      if (this.scene === 'profile') {
        this.patch('79%', '32%', 0.33, '54%', this.breath * 0.008, 0, this.breath * 0.025)
        Column().width('100%').height('100%')
          .radialGradient({ center: ['92.8%', '19%'], radius: this.artHeight * 0.19,
            colors: [['#FFFFF6BC', 0], ['#A0FFC451', 0.35], ['#00FFAB36', 1]] })
          .opacity(0.12 + this.accent * 0.82)
      } else {
        Image(this.source).width('100%').height('100%').objectFit(ImageFit.Fill)
        this.patch(this.scene === 'record' ? '47%' : '50%', '43%', 0.53, '71%',
          this.breath * 0.009, 0, this.breath * 0.026)
        if (this.scene === 'home') {
          this.patch('75%', '32%', 0.27, '56%', 0, this.accent * 4 - 2, 0)
        } else if (this.scene === 'shelf') {
          this.patch('27%', '48%', 0.15, '60%', this.accent * 0.022, this.accent * 5, this.accent * 0.09)
        } else if (this.scene === 'record') {
          this.patch('75%', '41%', 0.27, '59%', 0, this.accent * 5 - 2.5, 0)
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
          .linearGradient({ direction: GradientDirection.Bottom,
            colors: [['#00FFFFFF', 0], ['#ABFFFFFF', 0.09], ['#FFFFFFFF', 0.2],
              ['#FFFFFFFF', 0.74], ['#B0FFFFFF', 0.87], ['#00FFFFFF', 1]] })
          .blendMode(BlendMode.DST_IN)
      }
    }.width('100%').height(this.artHeight).clip(true)
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      this.wide = this.scene !== 'profile' && Number(size.width) > this.artHeight * 3.2;
    })
    .onVisibleAreaChange([0], (visible: boolean, ratio: number): void => {
      this.play(visible && ratio > 0);
    })
  }
}

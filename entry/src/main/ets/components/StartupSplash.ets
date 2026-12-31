import { curves } from '@kit.ArkUI';
import { OneShotLayoutCallback } from '../utils/OneShotTransition';

const MARK_VP: number = 152;
const ART_SCALE: number = MARK_VP / 512;
const SPLASH_TIMEOUT_MS: number = 1700;

@ComponentV2
export struct StartupSplash {
  @Event onFinished: () => void = (): void => {};
  @Local viewportWidth: number = 360;
  @Local viewportHeight: number = 640;
  @Local markScale: number = 1;
  @Local markLift: number = 0;
  @Local markAlpha: number = 1;
  @Local violetSlide: number = 0;
  @Local orangeSlide: number = 0;
  @Local goldSlide: number = 0;
  @Local lilacSlide: number = 0;
  @Local captionLift: number = 0;
  @Local captionAlpha: number = 0;
  @Local veilAlpha: number = 1;
  @Local tintAlpha: number = 0;
  private started: boolean = false;
  private ended: boolean = false;
  private watchdog: number = -1;

  @Computed
  get windowScale(): number {
    return Math.min(1, this.viewportWidth / 210, this.viewportHeight / 250);
  }

  aboutToDisappear(): void {
    this.ended = true;
    this.clearWatchdog();
  }

  private clearWatchdog(): void {
    if (this.watchdog < 0) return;
    clearTimeout(this.watchdog);
    this.watchdog = -1;
  }

  private finish(): void {
    if (this.ended) return;
    this.ended = true;
    this.clearWatchdog();
    this.onFinished();
  }

  private start(): void {
    if (this.started || this.ended) return;
    this.started = true;
    this.watchdog = setTimeout((): void => this.finish(), SPLASH_TIMEOUT_MS);
    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
      if (!this.ended) this.jump();
    }));
  }

  private jump(): void {
    const ui = this.getUIContext();
    ui.animateTo({ duration: 440, curve: Curve.EaseOut }, (): void => { this.tintAlpha = 1; });
    this.bounce(0, (value: number): void => { this.violetSlide = value; }, 21);
    this.bounce(46, (value: number): void => { this.orangeSlide = value; }, 34);
    this.bounce(92, (value: number): void => { this.goldSlide = value; }, 27);
    this.bounce(138, (value: number): void => { this.lilacSlide = value; }, 22,
      (): void => this.revealHome());
    ui.animateTo({ duration: 235, delay: 145, curve: Curve.EaseOut }, (): void => {
      this.captionAlpha = 1;
      this.captionLift = -5;
    });
    ui.animateTo({ duration: 365, curve: Curve.EaseOut }, (): void => { this.markLift = -9; });
  }

  private bounce(delay: number, update: (slide: number) => void, peak: number,
    onLanded: () => void = (): void => {}): void {
    const ui = this.getUIContext();
    ui.animateTo({ duration: 205, delay: delay, curve: Curve.EaseOut, onFinish: (): void => {
      if (this.ended) return;
      ui.animateTo({ duration: 275, curve: Curve.EaseInOut, onFinish: onLanded }, (): void => {
        update(0);
      });
    } }, (): void => {
      update(peak);
    });
  }

  private revealHome(): void {
    if (this.ended) return;
    const ui = this.getUIContext();
    ui.animateTo({ duration: 285, curve: Curve.EaseInOut }, (): void => {
      this.captionAlpha = 0;
      this.captionLift = -10;
    });
    ui.animateTo({ duration: 320, curve: Curve.EaseInOut }, (): void => {
      this.markAlpha = 0;
      this.markScale = 0.96;
      this.markLift = -16;
    });
    ui.animateTo({ duration: 405, curve: curves.cubicBezierCurve(0.35, 0, 0.2, 1),
      onFinish: (): void => this.finish() }, (): void => { this.veilAlpha = 0; });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack() {
        Row().width('100%').height('100%')
          .linearGradient({ angle: 148, colors: [[$r('app.color.start_window_background'), 0],
            [$r('app.color.splash_paper_tint'), 1]] })
          .opacity(this.tintAlpha)
      }
      .width('100%').height('100%')
      .backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .opacity(this.veilAlpha)

      Stack({ alignContent: Alignment.TopStart }) {
        Image($r('app.media.splash_ribbon_violet'))
          .width(150 * ART_SCALE).height(150 * ART_SCALE)
          .position({ x: 70 * ART_SCALE, y: 70 * ART_SCALE }).syncLoad(true)
          .translate({ x: this.violetSlide, y: -this.violetSlide })
        Image($r('app.media.splash_ribbon_orange'))
          .width(294 * ART_SCALE).height(294 * ART_SCALE)
          .position({ x: 72 * ART_SCALE, y: 72 * ART_SCALE }).syncLoad(true)
          .translate({ x: this.orangeSlide, y: -this.orangeSlide })
        Image($r('app.media.splash_ribbon_gold'))
          .width(234 * ART_SCALE).height(234 * ART_SCALE)
          .position({ x: 176 * ART_SCALE, y: 176 * ART_SCALE }).syncLoad(true)
          .translate({ x: this.goldSlide, y: -this.goldSlide })
        Image($r('app.media.splash_ribbon_lilac'))
          .width(150 * ART_SCALE).height(150 * ART_SCALE)
          .position({ x: 292 * ART_SCALE, y: 292 * ART_SCALE }).syncLoad(true)
          .translate({ x: this.lilacSlide, y: -this.lilacSlide })
      }
      .width(MARK_VP).height(MARK_VP)
      .scale({ x: this.markScale * this.windowScale, y: this.markScale * this.windowScale })
      .translate({ y: this.markLift * this.windowScale })
      .opacity(this.markAlpha)

      Text($r('app.string.splash_brand_tagline'))
        .fontSize(13).letterSpacing(0.8).maxLines(1)
        .fontColor($r('app.color.splash_brand_caption')).textAlign(TextAlign.Center)
        .padding({ left: 12, right: 12 })
        .translate({ y: (76 + this.captionLift) * this.windowScale })
        .opacity(this.captionAlpha)
    }
    .width('100%').height('100%')
    .accessibilityLevel('no-hide-descendants')
    .hitTestBehavior(HitTestMode.Block)
    .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
      const width: number = Number(current.width);
      const height: number = Number(current.height);
      if (width > 0) this.viewportWidth = width;
      if (height > 0) this.viewportHeight = height;
    })
    .onAppear((): void => this.start())
  }
}

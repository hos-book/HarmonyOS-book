import { curves } from '@kit.ArkUI';
import { OneShotLayoutCallback, OneShotRect } from '../utils/OneShotTransition';
import { WindowUtils } from '../utils/WindowUtils';
import { PhysicalBookCover } from './PhysicalBookCover';
import { HOME_STARTUP_COVER_ID, HomeStartupCoverAnchor } from './BookPosterCarousel';

/** 系统启动窗口图标尺寸（vp）：与启动窗口 1024 前景图渲染槽位一致。 */
const STARTUP_WINDOW_LOGO_SIZE: number = 288;
/** 大封面展开时的中心高度比例。 */
const STARTUP_BOOK_CENTER_RATIO: number = 0.38;

/**
 * 封面设计稿尺寸 126×180（比例 0.7，与 PhysicalBookCover 一致）。
 * 展开阶段 bookScale 为 STARTUP_BOOK_EXPANDED_SCALE，屏幕上封面宽约 202vp（明显大于轮播主封面 120vp），
 * 起飞后缩小到 target.width / 126（约 0.95），实现“大封面缩小落进顶部轮播”。
 */
const STARTUP_BOOK_WIDTH: number = 126;
const STARTUP_BOOK_HEIGHT: number = 180;
const STARTUP_BOOK_EDGE_WIDTH: number = 2;
const STARTUP_BOOK_FACE_WIDTH: number = STARTUP_BOOK_WIDTH - STARTUP_BOOK_EDGE_WIDTH;
const STARTUP_BOOK_EXPANDED_SCALE: number = 202 / STARTUP_BOOK_WIDTH;
const STARTUP_LOGO_IN_BOOK: number = 118;
/** 图标在封面设计稿上的中心锚点（水平对齐封面正面中心 62，略偏上给底部字样留白）。 */
const STARTUP_LOGO_ANCHOR_X: number = STARTUP_BOOK_FACE_WIDTH / 2;
const STARTUP_LOGO_ANCHOR_Y: number = 88;
const STARTUP_GLOW_SIZE: number = 440;
const STARTUP_SPLASH_ROOT_ID: string = 'startup-splash-root';

class StartupCoverTarget {
  centerX: number;
  centerY: number;
  width: number;

  constructor(centerX: number, centerY: number, width: number) {
    this.centerX = centerX;
    this.centerY = centerY;
    this.width = width;
  }
}

/** 原生单次开屏；首页初始化与网络任务独立进行。 */
@ComponentV2
export struct StartupSplash {
  @Param startSignal: boolean = false;
  @Event onFinished: () => void = (): void => {};
  @Event onReveal: () => void = (): void => {};
  @Local backdropOpacity: number = 1;
  @Local glowOpacity: number = 0;
  @Local glowScale: number = 0.78;
  @Local bookScale: number = 1;
  @Local bookX: number = 0;
  @Local bookY: number = 0;
  @Local bookOpacity: number = 1;
  @Local cardOpacity: number = 0;
  @Local cardScale: number = 0.62;
  @Local taglineOpacity: number = 0;
  @Local taglineOffsetY: number = 10;
  @Local taglineTopY: number = 460;
  @Local viewportWidth: number = 360;
  @Local viewportHeight: number = 640;
  private timers: number[] = [];
  private disposed: boolean = false;
  private started: boolean = false;
  private revealed: boolean = false;

  aboutToAppear(): void {
    this.viewportWidth = WindowUtils.getWindowWidthVp();
    this.viewportHeight = WindowUtils.getWindowHeightVp();
    this.placeLogoImmediately(STARTUP_WINDOW_LOGO_SIZE, this.viewportWidth / 2, this.viewportHeight / 2);
    this.updateTaglineTop();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.timers.forEach((timer: number): void => clearTimeout(timer));
    this.timers = [];
  }

  private later(delay: number, action: () => void): void {
    this.timers.push(setTimeout((): void => {
      if (!this.disposed) action();
    }, delay));
  }

  /** 按“图标中心 + 图标画布尺寸”摆放外层容器（首帧承接与图标收拢阶段使用）。 */
  private placeLogoImmediately(logoBoxSize: number, centerX: number, centerY: number): void {
    const scale: number = logoBoxSize / STARTUP_LOGO_IN_BOOK;
    this.bookScale = scale;
    this.bookX = centerX - STARTUP_LOGO_ANCHOR_X * scale;
    this.bookY = centerY - STARTUP_LOGO_ANCHOR_Y * scale;
  }

  /** 按“封面外框中心 + 封面缩放”摆放外层容器（大封面展开与轮播落位使用，保证外框严丝合缝）。 */
  private bookPositionForBoxCenter(boxCenterX: number, boxCenterY: number, scale: number): number[] {
    return [
      boxCenterX - (STARTUP_BOOK_WIDTH / 2) * scale,
      boxCenterY - (STARTUP_BOOK_HEIGHT / 2) * scale
    ];
  }

  private updateTaglineTop(): void {
    this.taglineTopY = this.viewportHeight * STARTUP_BOOK_CENTER_RATIO +
      (STARTUP_BOOK_HEIGHT * STARTUP_BOOK_EXPANDED_SCALE) / 2 + 20;
  }

  private notifyReveal(): void {
    if (this.revealed) return;
    this.revealed = true;
    this.onReveal();
  }

  /** 测量首页轮播当前主封面（或同位置骨架封面）的真实屏幕位置，换算到开屏根节点局部 vp 坐标。 */
  private measureHomeCoverTarget(): StartupCoverTarget | undefined {
    try {
      const ui = this.getUIContext();
      const anchorId: string = HomeStartupCoverAnchor.current();
      let rect: OneShotRect | undefined = anchorId.length > 0 ? OneShotRect.measure(ui, anchorId) : undefined;
      if (rect === undefined) rect = OneShotRect.measure(ui, HOME_STARTUP_COVER_ID);
      if (rect === undefined) return undefined;
      const rootRect = OneShotRect.measure(ui, STARTUP_SPLASH_ROOT_ID);
      const originX: number = rootRect !== undefined ? rootRect.leftPx : 0;
      const originY: number = rootRect !== undefined ? rootRect.topPx : 0;
      const leftVp: number = ui.px2vp(rect.leftPx - originX);
      const topVp: number = ui.px2vp(rect.topPx - originY);
      const widthVp: number = ui.px2vp(rect.widthPx);
      const heightVp: number = ui.px2vp(rect.heightPx);
      if (widthVp < 24 || heightVp < 24) return undefined;
      if (leftVp < -20 || leftVp + widthVp > this.viewportWidth + 20) return undefined;
      if (topVp < 36 || topVp > this.viewportHeight * 0.78) return undefined;
      return new StartupCoverTarget(leftVp + widthVp / 2, topVp + heightVp / 2, widthVp);
    } catch (_error) {
      return undefined;
    }
  }

  private start(): void {
    if (this.started) return;
    this.started = true;
    this.getUIContext().postFrameCallback(new OneShotLayoutCallback((): void => {
      if (this.disposed) return;
      // 启动图标不折返：从 288vp 启动图一次性连续收紧成封面徽标，同时书封在它身后展开成大封面。
      this.later(170, (): void => {
        if (this.disposed) return;
        const bookCenterX: number = this.viewportWidth / 2;
        const bookCenterY: number = this.viewportHeight * STARTUP_BOOK_CENTER_RATIO;
        const expandedScale: number = STARTUP_BOOK_EXPANDED_SCALE;
        const boxPos = this.bookPositionForBoxCenter(bookCenterX, bookCenterY, expandedScale);
        this.getUIContext().animateTo({
          duration: 720,
          curve: curves.springCurve(0, 1, 150, 16)
        }, (): void => {
          this.bookScale = expandedScale;
          this.bookX = boxPos[0];
          this.bookY = boxPos[1];
          this.cardScale = 1;
          this.glowScale = 1;
        });
        this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseOut }, (): void => {
          this.cardOpacity = 1;
          this.glowOpacity = 0.16;
        });
      });
      // 封面下方只出现一次「听见每一页」，起飞前收掉。
      this.later(560, (): void => {
        if (this.disposed) return;
        this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseOut }, (): void => {
          this.taglineOpacity = 1;
          this.taglineOffsetY = 0;
        });
      });
      this.later(1210, (): void => {
        if (this.disposed) return;
        this.getUIContext().animateTo({ duration: 170, curve: Curve.EaseIn }, (): void => {
          this.taglineOpacity = 0;
          this.taglineOffsetY = -8;
        });
      });
      // 大封面稍作停留后，斜向缩小飞入顶部轮播主封面。
      this.later(1300, (): void => this.tryFlyToHome(0));
    }));
    // 兜底释放：即使回调异常也恢复首页可见并移除遮罩。
    this.later(3000, (): void => {
      this.notifyReveal();
      this.backdropOpacity = 0;
      this.bookOpacity = 0;
      this.glowOpacity = 0;
      this.onFinished();
    });
  }

  private tryFlyToHome(attempt: number): void {
    if (this.disposed) return;
    const target = this.measureHomeCoverTarget();
    if (target === undefined && attempt < 5) {
      this.later(90, (): void => this.tryFlyToHome(attempt + 1));
      return;
    }
    this.notifyReveal();
    this.getUIContext().animateTo({ duration: 360, curve: Curve.EaseOut }, (): void => {
      this.backdropOpacity = 0;
    });
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, (): void => {
      this.glowOpacity = 0;
    });
    if (target !== undefined) {
      const targetScale: number = target.width / STARTUP_BOOK_WIDTH;
      const endPos = this.bookPositionForBoxCenter(target.centerX, target.centerY, targetScale);
      // 沿直线斜向缩小飞入主封面，全程保持与项目实体书封同款外观。
      this.getUIContext().animateTo({
        duration: 500,
        curve: curves.cubicBezierCurve(0.28, 0.78, 0.2, 1)
      }, (): void => {
        this.bookScale = targetScale;
        this.bookX = endPos[0];
        this.bookY = endPos[1];
      });
      // 飞抵后与下方已就位的真实封面原位叠化，变成真实书籍。
      this.later(370, (): void => {
        if (this.disposed) return;
        this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
          this.bookOpacity = 0;
        });
      });
      this.later(580, (): void => this.onFinished());
    } else {
      const fallbackScale: number = this.bookScale * 0.82;
      const fallbackX: number = this.bookX + (STARTUP_BOOK_WIDTH / 2) * (this.bookScale - fallbackScale) + 18;
      const fallbackY: number = this.bookY + (STARTUP_BOOK_HEIGHT / 2) * (this.bookScale - fallbackScale) - 36;
      this.getUIContext().animateTo({ duration: 420, curve: Curve.EaseInOut }, (): void => {
        this.bookScale = fallbackScale;
        this.bookX = fallbackX;
        this.bookY = fallbackY;
        this.bookOpacity = 0;
      });
      this.later(460, (): void => this.onFinished());
    }
  }

  @Monitor('startSignal')
  onStartSignal(): void {
    if (this.startSignal) this.start();
  }

  /** 封面画芯：柔和珠光渐变 + 品牌名，书脊、包边、书页厚度与投影由 PhysicalBookCover 统一承担。 */
  @Builder
  private brandCoverFace() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row()
        .width('100%').height('100%')
        .linearGradient({
          angle: 135,
          colors: [['#FCFAFF', 0], ['#F2EBFF', 0.34], ['#FFEFE7', 0.68], ['#FFF8E4', 1]]
        })
      Text($r('app.string.splash_brand_name'))
        .width('100%')
        .fontSize(12).fontWeight(FontWeight.Medium).letterSpacing(3)
        .fontColor($r('app.color.splash_brand_text'))
        .textAlign(TextAlign.Center)
        .position({ x: 0, y: 134 })
    }
    .width('100%').height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 白色幕布层：与启动窗口同色，揭幕时先淡出，露出下方首页。
      Row()
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
        .opacity(this.backdropOpacity)

      // 柔和品牌光晕：跟随图标/封面徽标中心，低透明度不染紫屏。
      Image($r('app.media.splash_gel_glow'))
        .width(STARTUP_GLOW_SIZE).height(STARTUP_GLOW_SIZE)
        .objectFit(ImageFit.Contain)
        .position({
          x: this.bookX + STARTUP_LOGO_ANCHOR_X * this.bookScale - STARTUP_GLOW_SIZE / 2,
          y: this.bookY + STARTUP_LOGO_ANCHOR_Y * this.bookScale - STARTUP_GLOW_SIZE / 2
        })
        .scale({ x: this.glowScale, y: this.glowScale })
        .opacity(this.glowOpacity)
        .hitTestBehavior(HitTestMode.None)

      // 大封面下方的一次性品牌文案（封面内已有「简听」，这里不再重复大标题）。
      Text($r('app.string.splash_brand_tagline'))
        .fontSize(13).letterSpacing(4)
        .fontColor($r('app.color.splash_brand_caption'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .position({ x: 0, y: this.taglineTopY })
        .translate({ y: this.taglineOffsetY })
        .opacity(this.taglineOpacity)
        .hitTestBehavior(HitTestMode.None)

      // 唯一贯穿全程的飞行主体：外层只负责平移缩放，书封直接复用项目实体书封组件。
      Stack({ alignContent: Alignment.TopStart }) {
        Row() {
          // 与首页轮播、书架完全同款：PhysicalBookCover 负责 0.7 比例、书脊、包边、右侧 2vp 书页厚度与投影。
          PhysicalBookCover({
            imgWidth: STARTUP_BOOK_WIDTH,
            imgHeight: STARTUP_BOOK_HEIGHT,
            useFixedHeight: true,
            coverContent: this.brandCoverFace
          })
        }
        .width(STARTUP_BOOK_WIDTH).height(STARTUP_BOOK_HEIGHT)
        .scale({ x: this.cardScale, y: this.cardScale })
        .opacity(this.cardOpacity)
        .hitTestBehavior(HitTestMode.None)

        // 图标独立置于封面之上：首帧与启动窗口同图同尺寸，全程同一张图连续缩放。
        Image($r('app.media.app_icon_gel_foreground'))
          .width(STARTUP_LOGO_IN_BOOK).height(STARTUP_LOGO_IN_BOOK)
          .objectFit(ImageFit.Contain)
          .position({
            x: STARTUP_LOGO_ANCHOR_X - STARTUP_LOGO_IN_BOOK / 2,
            y: STARTUP_LOGO_ANCHOR_Y - STARTUP_LOGO_IN_BOOK / 2
          })
      }
      .width(STARTUP_BOOK_WIDTH).height(STARTUP_BOOK_HEIGHT)
      .position({ x: 0, y: 0 })
      .scale({ x: this.bookScale, y: this.bookScale, centerX: '0%', centerY: '0%' })
      .translate({ x: this.bookX, y: this.bookY })
      .opacity(this.bookOpacity)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%').height('100%')
    .id(STARTUP_SPLASH_ROOT_ID)
    .clip(true)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
      const width: number = Number(current.width);
      const height: number = Number(current.height);
      if (width > 0) this.viewportWidth = width;
      if (height > 0) this.viewportHeight = height;
      if (!this.started) {
        this.placeLogoImmediately(STARTUP_WINDOW_LOGO_SIZE, this.viewportWidth / 2, this.viewportHeight / 2);
        this.updateTaglineTop();
      }
    })
    .onAppear((): void => {
      if (this.startSignal) this.start();
    })
    .hitTestBehavior(HitTestMode.Block)
  }
}
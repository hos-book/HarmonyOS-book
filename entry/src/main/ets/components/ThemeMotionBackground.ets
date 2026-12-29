import { AnimatedDrawableDescriptor } from '@kit.ArkUI';
import { fileUri } from '@kit.CoreFileKit';
import { AppAppearance } from '../model/AppAppearance';
import { motionBackgroundExtension } from '../model/AppBackground';
import { PlatformCompat } from '../utils/PlatformCompat';

@ComponentV2
struct ThemeLoopingGif {
  @Require @Param source: string;
  @Param onReady: () => void = () => {};
  @Local drawable: AnimatedDrawableDescriptor | undefined = undefined;

  aboutToAppear(): void {
    if (PlatformCompat.supports(21)) {
      this.drawable = new AnimatedDrawableDescriptor(this.source, { iterations: -1 });
    }
  }

  build() {
    Image(this.drawable ?? this.source)
      .width('100%').height('100%').objectFit(ImageFit.Cover)
      .onComplete((): void => { this.onReady(); })
  }
}

@ComponentV2
export struct ThemeMotionBackground {
  @Require @Param source: string;
  @Param active: boolean = true;
  @Param zoom: number = 100;
  @Param focusX: number = 50;
  @Param focusY: number = 50;
  @Param blurRadius: number = 0;
  // 双槽位交叉淡入：稳态只挂载 1 个播放器（不常驻多个解码器），仅切源过渡瞬间短暂挂载 2 个。
  // 旧槽位在新视频 onStart 并淡入完成前保持播放且不改动 src，避免切 Tab 先销毁旧 Video 露出纯色底或黑帧。
  @Local aSource: string = '';
  @Local bSource: string = '';
  @Local aOpacity: number = 1;
  @Local bOpacity: number = 0;
  @Local activeIsA: boolean = true;
  @Local appearance: AppAppearance = AppAppearance.current;
  @Local visible: boolean = true;
  private readonly controllerA: VideoController = new VideoController();
  private readonly controllerB: VideoController = new VideoController();
  private readonly posterOptions: PosterOptions = { showFirstFrame: true };
  private settleTimer: number = -1;
  private fallbackTimer: number = -1;
  private transitionId: number = 0;

  aboutToAppear(): void {
    this.aSource = this.source;
    this.activeIsA = true;
    this.aOpacity = 1;
    this.bOpacity = 0;
  }

  aboutToDisappear(): void {
    this.clearTimers();
    this.safePause(this.controllerA);
    this.safePause(this.controllerB);
  }

  @Monitor('source')
  private onSourceParamChanged(): void {
    this.requestSource(this.source);
  }

  @Monitor('active', 'visible', 'appearance.foreground')
  private onPlayConditionChanged(): void {
    this.syncPlayState();
  }

  private mediaUri(source: string): string {
    return source.startsWith('file:///') ? fileUri.getUriFromPath(source.substring(7)) : source;
  }

  private canPlay(): boolean {
    return this.active && this.visible && this.appearance.foreground;
  }

  private safeStart(controller: VideoController): void {
    try {
      controller.start();
    } catch (_error) {
      // 媒体尚未就绪时忽略，onPrepared/onStart 会继续驱动。
    }
  }

  private safePause(controller: VideoController): void {
    try {
      controller.pause();
    } catch (_error) {
      // 播放器尚未就绪或已释放时忽略，节点由 ArkUI 生命周期回收。
    }
  }

  private clearTimers(): void {
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
      this.settleTimer = -1;
    }
    if (this.fallbackTimer !== -1) {
      clearTimeout(this.fallbackTimer);
      this.fallbackTimer = -1;
    }
  }

  private syncPlayState(): void {
    if (this.canPlay()) {
      if (this.aSource.length > 0) {
        this.safeStart(this.controllerA);
      }
      if (this.bSource.length > 0) {
        this.safeStart(this.controllerB);
      }
    } else {
      // 暂停保留当前帧，恢复续播，不再销毁 Video 节点造成返回时闪黑或从头重播。
      this.safePause(this.controllerA);
      this.safePause(this.controllerB);
    }
  }

  private requestSource(next: string): void {
    if (next.length === 0) {
      return;
    }
    this.clearTimers();
    this.transitionId++;
    const token: number = this.transitionId;
    const frontSource: string = this.activeIsA ? this.aSource : this.bSource;
    if (next === frontSource) {
      // 已回到当前稳定画面：直接撤掉尚未淡入完成的上层槽位，底层旧画面从未中断。
      if (this.activeIsA) {
        this.bOpacity = 0;
        this.bSource = '';
      } else {
        this.aOpacity = 0;
        this.aSource = '';
      }
      this.syncPlayState();
      return;
    }
    if (this.activeIsA) {
      this.bOpacity = 0;
      this.bSource = next;
    } else {
      this.aOpacity = 0;
      this.aSource = next;
    }
    this.syncPlayState();
    // 兜底：极端情况下 onStart 未回调时也收敛状态，避免停留在过渡中。
    this.fallbackTimer = setTimeout((): void => {
      if (token !== this.transitionId) {
        return;
      }
      this.completeSlot(!this.activeIsA, token);
    }, 900);
  }

  private onSlotReady(slotIsA: boolean): void {
    // 只响应“非稳定底层”的待淡入槽位；稳定底层续播/回前台触发的 onStart 不重复触发切换。
    const isIncoming: boolean = (slotIsA && !this.activeIsA) || (!slotIsA && this.activeIsA);
    const slotOpacity: number = slotIsA ? this.aOpacity : this.bOpacity;
    if (!isIncoming || slotOpacity >= 1) {
      return;
    }
    const token: number = this.transitionId;
    if (this.fallbackTimer !== -1) {
      clearTimeout(this.fallbackTimer);
      this.fallbackTimer = -1;
    }
    if (slotIsA) {
      this.aOpacity = 1;
    } else {
      this.bOpacity = 1;
    }
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
    }
    this.settleTimer = setTimeout((): void => {
      this.completeSlot(slotIsA, token);
    }, 240);
  }

  private completeSlot(slotIsA: boolean, token: number): void {
    if (token !== this.transitionId) {
      return;
    }
    this.clearTimers();
    // 上层槽位已完全不透明（opacity=1），在同一帧内卸载旧底层并交换槽位身份，画面零空窗。
    if (slotIsA) {
      this.activeIsA = true;
      this.bSource = '';
      this.bOpacity = 0;
      this.aOpacity = 1;
    } else {
      this.activeIsA = false;
      this.aSource = '';
      this.aOpacity = 0;
      this.bOpacity = 1;
    }
    this.syncPlayState();
  }

  private onSlotError(slotIsA: boolean): void {
    const isIncoming: boolean = (slotIsA && !this.activeIsA) || (!slotIsA && this.activeIsA);
    if (!isIncoming) {
      return;
    }
    this.clearTimers();
    this.transitionId++;
    if (slotIsA) {
      this.aOpacity = 0;
      this.aSource = '';
    } else {
      this.bOpacity = 0;
      this.bSource = '';
    }
    // 底层旧视频继续播放，绝不露出纯色底。
  }

  @Builder
  playback(source: string, slotIsA: boolean) {
    if (motionBackgroundExtension(source) === '.mp4') {
      // 固定槽位下按 source 更新内部子树；稳定槽位 source 不变，Video 节点不会重建。
      ForEach([source], (item: string) => {
        Video({
          src: this.mediaUri(item),
          controller: slotIsA ? this.controllerA : this.controllerB,
          posterOptions: this.posterOptions
        })
          .width('100%').height('100%').objectFit(ImageFit.Cover)
          .controls(false).muted(true).loop(true).autoPlay(this.canPlay())
          .onPrepared((): void => {
            if (this.canPlay()) {
              this.safeStart(slotIsA ? this.controllerA : this.controllerB);
            }
          })
          .onStart((): void => {
            this.onSlotReady(slotIsA);
          })
          .onError((): void => {
            this.onSlotError(slotIsA);
          })
      }, (item: string): string => item)
    } else {
      ThemeLoopingGif({
        source: this.mediaUri(source),
        onReady: (): void => { this.onSlotReady(slotIsA); }
      })
    }
  }

  build() {
    Stack() {
      if (this.aSource.length > 0) {
        Stack() {
          this.playback(this.aSource, true)
        }
        .width('100%').height('100%').blur(this.blurRadius)
        .scale({ x: this.zoom / 100, y: this.zoom / 100,
          centerX: `${this.focusX}%`, centerY: `${this.focusY}%` })
        .opacity(this.aOpacity)
        .zIndex(this.activeIsA ? 1 : 2)
        .animation({ duration: 200, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.bSource.length > 0) {
        Stack() {
          this.playback(this.bSource, false)
        }
        .width('100%').height('100%').blur(this.blurRadius)
        .scale({ x: this.zoom / 100, y: this.zoom / 100,
          centerX: `${this.focusX}%`, centerY: `${this.focusY}%` })
        .opacity(this.bOpacity)
        .zIndex(this.activeIsA ? 2 : 1)
        .animation({ duration: 200, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%').height('100%').clip(true)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      .onVisibleAreaChange([0, 1], (visible: boolean, ratio: number): void => {
        const next: boolean = visible && ratio > 0;
        if (next !== this.visible) {
          this.visible = next;
        }
      })
  }
}

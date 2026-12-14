import { UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { OneShotRect, OneShotTransitionIds, OneShotTransitionCoordinator, OneShotLayoutCallback } from './OneShotTransition';
import { WindowUtils } from './WindowUtils';

export class PlayerDragOrigin {
  sourceNodeId: string = 'mini-player-bar';
  radius: number = 0;
  left: number = 0;
  top: number = 0;
  width: number = 0;
  height: number = 0;
  coverLeft: number = 0;
  coverTop: number = 0;
  coverWidth: number = 0;
  coverHeight: number = 0;
  viewportWidth: number = 0;
  viewportHeight: number = 0;
  viewportLeftPx: number = 0;
  viewportTopPx: number = 0;
  snapshot: image.PixelMap | undefined = undefined;
}

@ObservedV2
export class PlayerDragState {
  @Trace dismissing: boolean = false;
  @Trace backdropSnapshot: image.PixelMap | undefined = undefined;
  @Trace previewing: boolean = false;
  @Trace previewBookId: string = '';
  @Trace sourceNodeId: string = 'mini-player-bar';
  @Trace viewportWidth: number = 0;
  @Trace viewportHeight: number = 0;
  @Trace active: boolean = false;
  @Trace frameX: number = 0;
  @Trace frameY: number = 0;
  @Trace frameWidth: number = 0;
  @Trace frameHeight: number = 0;
  @Trace radius: number = 0;
  @Trace coverX: number = 0;
  @Trace coverY: number = 0;
  @Trace coverWidth: number = 0;
  @Trace coverHeight: number = 0;
  @Trace coverRadius: number = 0;
  @Trace contentOpacity: number = 1;
  @Trace compactOpacity: number = 0;
  @Trace miniBarRevealed: boolean = false;
  @Trace miniBarScaleX: number = 1;
  @Trace miniBarScaleY: number = 1;
  @Trace miniBarHeight: number = 0;
  @Trace miniBarCollapsed: boolean = false;
  @Trace miniBarVertical: boolean = false;
  @Trace miniBarCompactControls: boolean = false;
  @Trace coverSource: string = '';
  @Trace coverDecodeSize: number = 300;
  @Trace coverImageOpacity: number = 0;
  @Trace coverRevealed: boolean = false;
  @Trace snapshot: image.PixelMap | undefined = undefined;
}

/** 跟手预览不压栈，松手确认后将当前几何交给现有 Navigation 展开。 */
export class PlayerDragTransition {
  private static readonly instance: PlayerDragTransition = new PlayerDragTransition();
  readonly state: PlayerDragState = new PlayerDragState();
  private gestureCommit: (() => void) | undefined = undefined;
  private distance: number = 1;
  private progress: number = 0;
  private generation: number = 0;
  private returnNodeId: string = 'mini-player-bar';
  private returnRadius: number = 0;
  private returnPage: string = '';
  private previewOrigin: PlayerDragOrigin | undefined = undefined;
  private previewCover: OneShotRect | undefined = undefined;
  private previewViewport: OneShotRect | undefined = undefined;
  private previewCoverSource: string = '';
  private previewCoverDecodeSize: number = 300;
  private previewOffsetY: number = 0;
  private previewCancel: ((finish: () => void) => void) | undefined = undefined;
  private dismissCover: OneShotRect | undefined = undefined;
  private dismissViewport: OneShotRect | undefined = undefined;
  private returnGeometry: PlayerDragOrigin | undefined = undefined;
  private dismissOrigin: PlayerDragOrigin | undefined = undefined;
  private opening: boolean = false;

  static getInstance(): PlayerDragTransition {
    return PlayerDragTransition.instance;
  }

  static measure(uiContext: UIContext, id: string): OneShotRect {
    const rect = OneShotRect.fromComponentInfo(uiContext.getComponentUtils().getRectangleById(id));
    // HDS 浮动栏通过祖先节点位移定位，windowOffset 不包含这部分绘制变换。
    const node = uiContext.getFrameNodeById(id);
    if (node !== null) {
      const position = node.getPositionToWindowWithTransform();
      rect.leftPx = WindowUtils.vpToPx(Number(position.x));
      rect.topPx = WindowUtils.vpToPx(Number(position.y));
    }
    return rect;
  }

  capture(uiContext: UIContext, withSnapshot: boolean = true): PlayerDragOrigin | undefined {
    try {
      const bar = PlayerDragTransition.measure(uiContext, 'mini-player-bar');
      const cover = PlayerDragTransition.measure(uiContext, 'mini-player-cover-image');
      const viewport = PlayerDragTransition.measure(uiContext, OneShotTransitionIds.ROOT_NAVIGATION);
      if (!bar.isValid() || !cover.isValid() || !viewport.isValid()) return undefined;
      const origin = new PlayerDragOrigin();
      origin.left = WindowUtils.pxToVp(bar.leftPx - viewport.leftPx);
      origin.top = WindowUtils.pxToVp(bar.topPx - viewport.topPx);
      origin.width = WindowUtils.pxToVp(bar.widthPx);
      origin.height = WindowUtils.pxToVp(bar.heightPx);
      origin.radius = origin.height / 2;
      origin.coverLeft = WindowUtils.pxToVp(cover.leftPx - viewport.leftPx);
      origin.coverTop = WindowUtils.pxToVp(cover.topPx - viewport.topPx);
      origin.coverWidth = WindowUtils.pxToVp(cover.widthPx);
      origin.coverHeight = WindowUtils.pxToVp(cover.heightPx);
      origin.viewportWidth = WindowUtils.pxToVp(viewport.widthPx);
      origin.viewportHeight = WindowUtils.pxToVp(viewport.heightPx);
      origin.viewportLeftPx = viewport.leftPx;
      origin.viewportTopPx = viewport.topPx;
      // 截取未被父容器圆形裁剪的图片，放大时才能连续变成播放页圆角封面。
      if (withSnapshot) {
        origin.snapshot = uiContext.getComponentSnapshot().getSync('mini-player-cover-image');
      }
      return origin;
    } catch (_error) {
      return undefined;
    }
  }

  captureCover(uiContext: UIContext, nodeId: string, radius: number,
    withSnapshot: boolean = true): PlayerDragOrigin | undefined {
    const cover = OneShotRect.measure(uiContext, nodeId);
    const viewport = OneShotRect.measure(uiContext, OneShotTransitionIds.ROOT_NAVIGATION);
    if (cover === undefined || viewport === undefined ||
      cover.topPx >= viewport.topPx + viewport.heightPx ||
      cover.topPx + cover.heightPx <= viewport.topPx) return undefined;
    try {
      const origin = new PlayerDragOrigin();
      origin.sourceNodeId = nodeId;
      origin.radius = radius;
      origin.left = uiContext.px2vp(cover.leftPx - viewport.leftPx);
      origin.top = uiContext.px2vp(cover.topPx - viewport.topPx);
      origin.width = uiContext.px2vp(cover.widthPx);
      origin.height = uiContext.px2vp(cover.heightPx);
      origin.coverLeft = origin.left;
      origin.coverTop = origin.top;
      origin.coverWidth = origin.width;
      origin.coverHeight = origin.height;
      origin.viewportWidth = uiContext.px2vp(viewport.widthPx);
      origin.viewportHeight = uiContext.px2vp(viewport.heightPx);
      origin.viewportLeftPx = viewport.leftPx;
      origin.viewportTopPx = viewport.topPx;
      if (withSnapshot) origin.snapshot = uiContext.getComponentSnapshot().getSync(nodeId);
      return origin;
    } catch (_error) {
      return undefined;
    }
  }

  clearReturnTarget(): void {
    this.returnNodeId = 'mini-player-bar';
    this.returnRadius = 0;
    this.returnPage = '';
    this.returnGeometry = undefined;
    OneShotTransitionCoordinator.releaseSnapshot(this.state.backdropSnapshot);
    this.state.backdropSnapshot = undefined;
  }

  async captureBackdrop(uiContext: UIContext): Promise<void> {
    const origin = this.returnGeometry;
    try {
      const backdrop = await uiContext.getComponentSnapshot().get('main-page-root', { scale: 0.5 });
      if (this.returnGeometry !== origin) {
        OneShotTransitionCoordinator.releaseSnapshot(backdrop);
        return;
      }
      OneShotTransitionCoordinator.releaseSnapshot(this.state.backdropSnapshot);
      this.state.backdropSnapshot = backdrop;
    } catch (_error) { /* 当前底页继续由原导航容器呈现。 */ }
  }

  canReturnTo(page: string): boolean {
    return this.returnPage.length > 0 && this.returnPage === page;
  }

  begin(height: number, offsetY: number, origin: PlayerDragOrigin): boolean {
    if (this.state.active || height <= 0 || offsetY > 0 || origin.width <= 0 || origin.height <= 0) {
      OneShotTransitionCoordinator.releaseSnapshot(origin.snapshot);
      return false;
    }
    this.distance = height;
    this.generation++;
    this.returnNodeId = origin.sourceNodeId;
    this.returnGeometry = origin;
    this.returnRadius = origin.radius;
    this.returnPage = '';
    this.state.sourceNodeId = origin.sourceNodeId;
    this.progress = Math.min(1, Math.max(0, -offsetY / height));
    this.state.viewportWidth = origin.viewportWidth;
    this.state.viewportHeight = origin.viewportHeight;
    this.state.frameX = origin.left;
    this.state.frameY = origin.top;
    this.state.frameWidth = origin.width;
    this.state.frameHeight = origin.height;
    this.state.radius = origin.radius;
    this.state.coverX = origin.coverLeft;
    this.state.coverY = origin.coverTop;
    this.state.coverWidth = origin.coverWidth;
    this.state.coverHeight = origin.coverHeight;
    this.state.coverRadius = origin.sourceNodeId === 'mini-player-bar'
      ? Math.min(origin.coverWidth, origin.coverHeight) / 2 : origin.radius;
    this.state.snapshot = origin.snapshot;
    this.opening = true;
    this.state.coverSource = origin.sourceNodeId === 'mini-player-bar' ? this.previewCoverSource : '';
    this.state.coverDecodeSize = this.previewCoverDecodeSize;
    this.state.coverImageOpacity = origin.snapshot === undefined && this.state.coverSource.length > 0 ? 1 : 0;
    this.state.coverRevealed = false;
    this.state.contentOpacity = 0;
    this.state.miniBarHeight = origin.height;
    this.state.compactOpacity = origin.sourceNodeId === 'mini-player-bar' ? 1 : 0;
    this.state.miniBarRevealed = false;
    this.state.active = true;
    console.info(`[PlayerTransition] open source=${origin.sourceNodeId}` +
      ` rect=${origin.left},${origin.top},${origin.width},${origin.height}`);
    return true;
  }

  beginTap(origin: PlayerDragOrigin, returnPage: string = ''): boolean {
    const started: boolean = this.begin(origin.viewportHeight, 0, origin);
    if (started) {
      this.returnPage = returnPage;
      this.clearPreparedPreview();
    }
    return started;
  }

  /** 播放页已解码的原图可直接复用于运动封面，不继续放大迷你栏截图。 */
  setReadyCover(source: string, decodeSize: number, previewOnly: boolean = false): void {
    if (!source || !Number.isFinite(decodeSize) || decodeSize <= 0) return;
    if (previewOnly) {
      if (this.state.previewBookId.length === 0) return;
      this.previewCoverSource = source;
      this.previewCoverDecodeSize = decodeSize;
      if (!this.state.previewing) return;
    }
    if (!this.opening || !this.state.active) return;
    this.state.coverDecodeSize = Math.min(1024, Math.max(64, decodeSize));
    this.state.coverSource = source;
  }

  prepareReturn(uiContext: UIContext): PlayerDragOrigin | undefined {
    this.opening = false;
    const origin = this.captureReturnTarget(uiContext);
    if (origin === undefined) return undefined;
    try {
      const viewport = PlayerDragTransition.measure(uiContext, 'player-drag-surface');
      const cover = PlayerDragTransition.measure(uiContext, 'player-page-cover');
      if (!viewport.isValid() || !cover.isValid() || origin.top < 0 ||
        origin.top + origin.height > origin.viewportHeight + 1 || origin.left < 0 ||
        origin.left + origin.width > origin.viewportWidth + 1) return undefined;
      // 从当前播放页截取封面，不复用入场时可能已经过期的图片。
      const snapshot = uiContext.getComponentSnapshot().getSync('player-page-cover');
      this.state.viewportWidth = WindowUtils.pxToVp(viewport.widthPx);
      this.state.viewportHeight = WindowUtils.pxToVp(viewport.heightPx);
      // 返回的播控坐标也换算到播放页容器，避免安全区造成偏移。
      const offsetX = WindowUtils.pxToVp(origin.viewportLeftPx - viewport.leftPx);
      const offsetY = WindowUtils.pxToVp(origin.viewportTopPx - viewport.topPx);
      origin.left += offsetX;
      origin.top += offsetY;
      origin.coverLeft += offsetX;
      origin.coverTop += offsetY;
      this.expandToPlayer(cover, viewport);
      this.state.snapshot = snapshot;
      this.state.sourceNodeId = origin.sourceNodeId;
      this.state.contentOpacity = 1;
      this.state.miniBarHeight = origin.height;
      this.state.compactOpacity = 0;
      this.state.miniBarRevealed = false;
      this.state.active = true;
      console.info(`[PlayerTransition] return target=${origin.left},${origin.top},${origin.width},${origin.height}`);
      return origin;
    } catch (_error) {
      return undefined;
    }
  }

  captureReturnTarget(uiContext: UIContext): PlayerDragOrigin | undefined {
    return this.returnNodeId === 'mini-player-bar' ? this.capture(uiContext, false)
      : this.captureCover(uiContext, this.returnNodeId, this.returnRadius, false);
  }

  collapseToBar(origin: PlayerDragOrigin, hideContent: boolean = true): void {
    this.state.frameX = origin.left;
    this.state.frameY = origin.top;
    this.state.frameWidth = origin.width;
    this.state.frameHeight = origin.height;
    this.state.radius = origin.radius;
    this.state.coverX = origin.coverLeft;
    this.state.coverY = origin.coverTop;
    this.state.coverWidth = origin.coverWidth;
    this.state.coverHeight = origin.coverHeight;
    this.state.coverRadius = origin.sourceNodeId === 'mini-player-bar'
      ? Math.min(origin.coverWidth, origin.coverHeight) / 2 : origin.radius;
    // 自绘文字、进度环与播控随面板一起收拢，complete() 完成原生栏交接。
    this.state.miniBarHeight = origin.height;
    this.state.compactOpacity = origin.sourceNodeId === 'mini-player-bar' ? 1 : 0;
    if (hideContent) this.state.contentOpacity = 0;
  }

  expandToPlayer(cover: OneShotRect, viewport: OneShotRect): void {
    this.state.frameX = 0;
    this.state.frameY = 0;
    this.state.frameWidth = WindowUtils.pxToVp(viewport.widthPx);
    this.state.frameHeight = WindowUtils.pxToVp(viewport.heightPx);
    this.state.radius = 0;
    this.state.coverX = WindowUtils.pxToVp(cover.leftPx - viewport.leftPx);
    this.state.coverY = WindowUtils.pxToVp(cover.topPx - viewport.topPx);
    this.state.coverWidth = WindowUtils.pxToVp(cover.widthPx);
    this.state.coverHeight = WindowUtils.pxToVp(cover.heightPx);
    this.state.coverRadius = 16;
    this.state.compactOpacity = 0;
  }

  beginGesture(height: number, offsetY: number, commit: () => void): void {
    if (this.state.active || height <= 0 || offsetY >= 0) return;
    this.generation++;
    this.distance = height;
    this.gestureCommit = commit;
    this.update(offsetY);
  }

  hasPreparedCover(bookId: string): boolean {
    return this.state.previewBookId === bookId && this.previewCoverSource.length > 0;
  }

  preparePreview(bookId: string, origin: PlayerDragOrigin): void {
    if (this.state.active) return;
    if (this.state.previewBookId !== bookId) this.clearPreparedPreview();
    this.state.sourceNodeId = origin.sourceNodeId;
    this.state.viewportWidth = origin.viewportWidth;
    this.state.viewportHeight = origin.viewportHeight;
    this.collapseToBar(origin);
    this.state.previewBookId = bookId;
  }

  clearPreparedPreview(): void {
    this.state.previewBookId = '';
    this.previewCover = undefined;
    this.previewViewport = undefined;
    this.previewCoverSource = '';
    this.previewCoverDecodeSize = 300;
  }

  beginPreviewGesture(height: number, offsetY: number, origin: PlayerDragOrigin, bookId: string,
    commit: () => void, cancelAnimation: (finish: () => void) => void): void {
    if (this.state.previewBookId !== bookId) this.clearPreparedPreview();
    if (!this.begin(height, 0, origin)) return;
    this.gestureCommit = commit;
    this.previewOrigin = origin;
    this.previewCancel = cancelAnimation;
    this.state.previewBookId = bookId;
    this.state.previewing = true;
    this.update(offsetY);
  }

  setPreviewTarget(cover: OneShotRect, viewport: OneShotRect): void {
    if (this.state.previewBookId.length === 0 || !cover.isValid() || !viewport.isValid()) return;
    this.previewCover = cover;
    this.previewViewport = viewport;
    if (this.state.previewing) this.update(this.previewOffsetY);
  }

  collapsePreview(): void {
    if (this.previewOrigin !== undefined) this.collapseToBar(this.previewOrigin);
  }

  beginDismissGesture(uiContext: UIContext, offsetY: number, commit: () => void,
    cancelAnimation: (finish: () => void) => void): void {
    if (this.state.active || offsetY <= 0) return;
    this.opening = false;
    try {
      const viewport = PlayerDragTransition.measure(uiContext, 'player-drag-surface');
      const cover = PlayerDragTransition.measure(uiContext, 'player-page-cover');
      if (!viewport.isValid() || !cover.isValid()) return;
      const snapshot = uiContext.getComponentSnapshot().getSync('player-page-cover');
      this.generation++;
      this.dismissCover = cover;
      this.dismissViewport = viewport;
      this.dismissOrigin = this.returnGeometry ?? this.captureReturnTarget(uiContext);
      if (this.dismissOrigin === undefined) {
        const fallback = new PlayerDragOrigin();
        fallback.top = WindowUtils.pxToVp(viewport.heightPx);
        fallback.width = WindowUtils.pxToVp(viewport.widthPx);
        fallback.viewportWidth = fallback.width;
        fallback.viewportHeight = fallback.top;
        fallback.coverLeft = WindowUtils.pxToVp(cover.leftPx - viewport.leftPx);
        fallback.coverTop = fallback.top;
        fallback.coverWidth = WindowUtils.pxToVp(cover.widthPx);
        fallback.coverHeight = WindowUtils.pxToVp(cover.heightPx);
        this.dismissOrigin = fallback;
      }
      this.state.viewportWidth = WindowUtils.pxToVp(viewport.widthPx);
      this.state.viewportHeight = WindowUtils.pxToVp(viewport.heightPx);
      this.distance = Math.min(this.state.viewportHeight, 480);
      this.gestureCommit = commit;
      this.previewCancel = cancelAnimation;
      this.expandToPlayer(cover, viewport);
      this.state.snapshot = snapshot;
      this.state.contentOpacity = 1;
      this.state.sourceNodeId = this.dismissOrigin.sourceNodeId;
      this.state.miniBarHeight = this.dismissOrigin.height;
      this.state.compactOpacity = 0;
      this.state.miniBarRevealed = false;
      this.state.dismissing = true;
      this.state.active = true;
      this.update(offsetY);
    } catch (_error) { /* 无有效布局时保持完整播放页。 */ }
  }

  restoreDismiss(): void {
    if (this.dismissCover !== undefined && this.dismissViewport !== undefined) {
      this.expandToPlayer(this.dismissCover, this.dismissViewport);
      this.state.contentOpacity = 1;
      this.state.compactOpacity = 0;
    }
  }

  update(offsetY: number): void {
    if (this.gestureCommit === undefined) return;
    if (this.state.dismissing) {
      const offset: number = Math.max(0, offsetY);
      this.progress = Math.min(1, offset / this.distance);
      const origin = this.dismissOrigin;
      if (origin !== undefined) {
        const fraction: number = 1 - Math.min(1, offset / Math.max(1, origin.top));
        this.applyGestureGeometry(origin, fraction, this.dismissCover, this.dismissViewport);
      }
      return;
    }
    this.progress = Math.min(1, Math.max(0, -offsetY / this.distance));
    this.previewOffsetY = offsetY;
    const origin = this.previewOrigin;
    if (origin === undefined) return;
    // 顶缘与手指等距移动，宽度、圆角和封面随展开比例插值，不在移动时压栈。
    const fraction: number = Math.min(1, Math.max(0, -offsetY / Math.max(1, origin.top)));
    this.applyGestureGeometry(origin, fraction, this.previewCover, this.previewViewport);
  }

  private applyGestureGeometry(origin: PlayerDragOrigin, fraction: number,
    cover: OneShotRect | undefined, viewport: OneShotRect | undefined): void {
    this.state.frameX = origin.left * (1 - fraction);
    this.state.frameY = origin.top * (1 - fraction);
    this.state.frameWidth = origin.width + (origin.viewportWidth - origin.width) * fraction;
    this.state.frameHeight = origin.height + (origin.viewportHeight - origin.height) * fraction;
    this.state.radius = origin.radius * (1 - fraction);
    // 起始呈现完整紧凑栏，随展开比例交接正文；反向拖动沿同一路径收回。
    const contentProgress: number = Math.min(1, Math.max(0, (fraction - 0.08) / 0.72));
    this.state.contentOpacity = contentProgress * contentProgress * (3 - 2 * contentProgress);
    if (origin.sourceNodeId === 'mini-player-bar') {
      // 靠近迷你栏时交接文字与播控；上下拖动共用进度，回拖和取消也连续恢复。
      const compactProgress: number = Math.min(1, Math.max(0, fraction / 0.3));
      this.state.compactOpacity = 1 - compactProgress * compactProgress * (3 - 2 * compactProgress);
    }
    if (cover !== undefined && viewport !== undefined) {
      this.state.coverX = origin.coverLeft +
        (WindowUtils.pxToVp(cover.leftPx - viewport.leftPx) - origin.coverLeft) * fraction;
      this.state.coverY = origin.coverTop +
        (WindowUtils.pxToVp(cover.topPx - viewport.topPx) - origin.coverTop) * fraction;
      this.state.coverWidth = origin.coverWidth + (WindowUtils.pxToVp(cover.widthPx) - origin.coverWidth) * fraction;
      this.state.coverHeight = origin.coverHeight + (WindowUtils.pxToVp(cover.heightPx) - origin.coverHeight) * fraction;
      const sourceRadius: number = origin.sourceNodeId === 'mini-player-bar'
        ? Math.min(origin.coverWidth, origin.coverHeight) / 2 : origin.radius;
      this.state.coverRadius = sourceRadius + (16 - sourceRadius) * fraction;
    }
  }

  releaseTouch(cancelled: boolean): void {
    if (this.gestureCommit === undefined) return;
    const generation = this.generation;
    // onTouch 先于 PanGesture；先让正常 onActionEnd 使用最终速度作决定。
    setTimeout((): void => {
      if (generation !== this.generation || this.gestureCommit === undefined) return;
      this.finishGesture(!cancelled && this.progress >= 0.18);
    }, 0);
  }

  end(offsetY: number, velocityY: number): void {
    if (this.gestureCommit === undefined) return;
    this.update(offsetY);
    if (this.state.dismissing) {
      this.finishGesture(velocityY > -650 &&
        (this.progress >= 0.18 || (offsetY >= 24 && velocityY >= 900)));
      return;
    }
    // 长拖或明确的向上甩动展开；往回拖/向下甩则取消，手抖不误打开。
    this.finishGesture(velocityY < 650 &&
      (this.progress >= 0.18 || (offsetY <= -24 && velocityY <= -900)));
  }

  cancel(): boolean {
    if (this.gestureCommit !== undefined) {
      this.finishGesture(false);
      return true;
    }
    return this.state.active;
  }

  private finishGesture(open: boolean): void {
    const commit = this.gestureCommit;
    this.gestureCommit = undefined;
    this.generation++;
    this.progress = 0;
    if (this.state.dismissing) {
      if (open) commit?.();
      else {
        const settle = this.previewCancel;
        if (settle !== undefined) settle((): void => this.complete());
        else this.complete();
      }
      return;
    }
    if (this.previewOrigin !== undefined) {
      if (!open) {
        const settle = this.previewCancel;
        if (settle !== undefined) settle((): void => this.complete());
        else this.complete();
        return;
      }
      // 保留手指松开处的几何和快照，目的页从这里继续展开。
      commit?.();
      this.state.previewing = false;
      this.previewOrigin = undefined;
      this.clearPreparedPreview();
      this.previewCancel = undefined;
      return;
    }
    if (open) commit?.();
  }

  /** 落位时整条迷你栏轻压回弹，稳定后提交原生栏可见帧。 */
  finishAtMiniBar(uiContext: UIContext, finish: () => void): void {
    if (this.state.sourceNodeId !== 'mini-player-bar') {
      finish();
      return;
    }
    uiContext.keyframeAnimateTo({
      onFinish: (): void => {
        this.state.miniBarRevealed = true;
        uiContext.postFrameCallback(new OneShotLayoutCallback((): void => {
          uiContext.postFrameCallback(new OneShotLayoutCallback(finish));
        }));
      }
    }, [
      { duration: 80, curve: Curve.EaseOut, event: (): void => {
        this.state.miniBarScaleX = 1.012;
        this.state.miniBarScaleY = 0.95;
      } },
      { duration: 120, curve: Curve.EaseInOut, event: (): void => {
        this.state.miniBarScaleX = 0.994;
        this.state.miniBarScaleY = 1.025;
      } },
      { duration: 150, curve: Curve.EaseOut, event: (): void => {
        this.state.miniBarScaleX = 1;
        this.state.miniBarScaleY = 1;
      } }
    ]);
  }

  complete(): void {
    this.generation++;
    this.opening = false;
    this.gestureCommit = undefined;
    this.progress = 0;
    this.state.previewing = false;
    this.state.dismissing = false;
    this.dismissCover = undefined;
    this.dismissViewport = undefined;
    this.dismissOrigin = undefined;
    this.previewOrigin = undefined;
    this.previewCancel = undefined;
    this.state.active = false;
    this.state.contentOpacity = 1;
    this.state.compactOpacity = 0;
    this.state.miniBarRevealed = false;
    this.state.miniBarScaleX = 1;
    this.state.miniBarScaleY = 1;
    this.state.coverSource = '';
    this.state.coverImageOpacity = 0;
    this.state.coverRevealed = false;
    const snapshot = this.state.snapshot;
    this.state.snapshot = undefined;
    OneShotTransitionCoordinator.releaseSnapshot(snapshot);
  }
}

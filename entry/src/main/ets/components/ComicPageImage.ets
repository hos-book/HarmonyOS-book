import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { ComicReaderAppearance } from '../model/ComicReaderAppearance';
import { ComicPage, ComicReaderService } from '../service/ComicReaderService';
import { ComicImageLoader } from '../service/ComicImageLoader';
import { DiagnosticLogService } from '../service/DiagnosticLogService';
import { ComicScrollDiagnostics } from '../service/ComicScrollDiagnostics';
import { ReaderImageDimensions } from '../service/rulesource/light/upstream/core/book/ReaderImageDimensions';
import { fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { emitter } from '@kit.BasicServicesKit';
import { AppColor } from '../theme/Theme';
import { ComicImagePluginService } from '../service/ComicImagePluginService';
import { image } from '@kit.ImageKit';
import { ComicSuperResolutionService } from '../service/ComicSuperResolutionService';
import { MembershipState } from '../model/MembershipState';
import { ReaderCacheService } from '../service/ReaderCacheService';
import { ComicColorizationService } from '../service/ComicColorizationService';
import { ComicZoomTransform } from '../utils/ComicZoomGeometry';
import { ComicCropRect } from '../utils/ComicWhiteBorderGeometry';
import { ComicWhiteBorderService } from '../service/ComicWhiteBorderService';
import { ComicLongImage } from './ComicLongImage';
import { ComicBitmapQueue } from '../service/ComicBitmapQueue';

const COMIC_BITMAP_SETTLE_MS: number = 100;

@ComponentV2
export struct ComicPageImage {
  @Param page: ComicPage = new ComicPage();
  @Param pageWidth: number = 360;
  @Param pageHeight: number = 600;
  @Param viewportTop: number = 0;
  @Param zoomOwner: string = '';
  @Param paged: boolean = false;
  @Param fitScreen: boolean = false;
  // 0 保留原版布局；1 铺满可用宽度；2 完整显示；3 原图大小（只缩小，不放大）。
  @Param displayMode: number = 0;
  @Param appearance: ComicReaderAppearance = new ComicReaderAppearance();
  @Param placeholderColor: string = '#CCCCCC';
  @Param trimWhiteBorder: boolean = false;
  @Local crop: ComicCropRect = new ComicCropRect();
  private cropSerial: number = 0;
  @Param autoPageRequest: number = 0;
  @Param autoPageActive: boolean = false;
  // 连续滚动会频繁创建/回收长列表节点；由组件显式解码并释放 PixelMap，避免依赖 Image(uri) 内部缓存。
  @Param managedBitmap: boolean = false;
  @Event onAutoPageEnd: () => void = (): void => {};
  @Event onAutoPageFailure: () => void = (): void => {};
  @Event onAutoPageDelay: () => void = (): void => {};
  private pageScroller: Scroller = new Scroller();
  @Param pluginsActive: boolean = false;
  @Param pluginRevision: number = 0;
  @Local processedWidth: number = 0;
  @Local processedUrl: string = '';
  @Local pluginBusy: boolean = false;
  @Local pluginFailed: boolean = false;
  private pluginSerial: number = 0;
  @Param superResolution: boolean = false;
  @Param colorization: boolean = false;
  @Param translation: boolean = false;
  @Param translationDirection: string = 'ja-zh';
  @Param colorizationActive: boolean = true;
  @Event onColorError: (message: string) => void = () => {};
  @Local coloredUrl: string = '';
  @Local coloredWithTranslation: boolean = false;
  @Local colorBusy: boolean = false;
  private colorSerial: number = 0;
  private colorFailed: boolean = false;
  private colorStartedAt: number = 0;
  private colorReadyAt: number = 0;
  private colorTrace: string = '';
  @Event onToggle: (event: ClickEvent) => void = () => {};
  @Event onZoomChange: (owner: string, active: boolean) => void = () => {};
  @Event onGeometryReady: () => void = () => {};
  @Event onPresentationReady: () => void = () => {};
  @Local zoomState: ComicZoomTransform = new ComicZoomTransform();
  @Local zoomLocked: boolean = false;
  @Local decodeScale: number = 1;
  private gestureStart: ComicZoomTransform = new ComicZoomTransform();
  private pinchX: number = 0;
  private pinchY: number = 0;
  private imageWindowY: number = 0;
  private pinchSequence: boolean = false;
  private holdZoomActive: boolean = false;
  private holdZoomStart: ComicZoomTransform = new ComicZoomTransform();
  private holdDecodeScale: number = 1;
  @Local ratio: number = 0;
  @Local failed: boolean = false;
  @Local loaded: boolean = false;
  @Local retry: number = 0;
  @Local enhancedUrl: string = '';
  @Local membership: MembershipState = MembershipState.current;
  @Local enhancementFailed: boolean = false;
  @Local resolvedUrl: string = '';
  @Local pageBitmap: image.PixelMap | undefined = undefined;
  @Local bitmapFailed: boolean = false;
  private bitmapSerial: number = 0;
  private bitmapUri: string = '';
  private bitmapScale: number = 1;
  private bitmapKiB: number = 0;
  private bitmapLoading: boolean = false;
  private pendingBitmapUri: string = '';
  private pendingBitmapScale: number = 1;
  private bitmapTimer: number = -1;
  private imageReadyReported: boolean = false;
  private visible: boolean = false;
  private alive: boolean = false;
  private imageSerial: number = 0;
  private pendingUrl: string = '';
  private imageRequested: boolean = false;
  private startedAt: number = 0;
  private imageAssignedAt: number = 0;
  private imageDetail: string = '';

  private finishImage(status: string): void {
    if (this.imageAssignedAt === 0) return;
    ComicScrollDiagnostics.pendingImages--;
    DiagnosticLogService.info('comic.image', `${this.imageDetail} status=${status} ` +
      `assignToReadyMs=${Date.now() - this.imageAssignedAt} totalMs=${Date.now() - this.startedAt} ` +
      `pending=${ComicScrollDiagnostics.pendingImages}`);
    this.imageAssignedAt = 0;
  }
  private displayLogged: boolean = false;
  private enhancementSerial: number = 0;
  private cacheOwner: string = ReaderCacheService.owner();

  private imageReadyHandler = (): void => {
    if (this.alive && !this.imageRequested &&
      (this.page.url.startsWith('file://') || this.page.url.startsWith('/'))) this.loadImage();
  };

  aboutToAppear(): void {
    ComicScrollDiagnostics.created++;
    this.alive = true;
    emitter.on('app.comic.image.ready', this.imageReadyHandler);
    this.loadImage();
  }

  @Monitor('failed')
  private reportPresentationFailure(): void {
    if (this.failed) this.onPresentationReady();
  }

  aboutToDisappear(): void {
    ComicScrollDiagnostics.removed++;
    this.alive = false;
    this.visible = false;
    this.releaseManagedBitmap();
    this.finishImage('removed');
    this.resetZoom();
    emitter.off('app.comic.image.ready', this.imageReadyHandler);
    this.imageSerial++;
    this.enhancementSerial++;
    this.colorSerial++;
    this.cropSerial++;
    this.pluginSerial++;
    ReaderCacheService.release(this.cacheOwner);
  }

  @Monitor('page')
  onPageChanged(): void {
    if (this.alive) this.loadImage();
  }

  @Monitor('autoPageRequest')
  private advanceAutoPage(): void {
    if (!this.alive || !this.autoPageActive || !this.paged || this.zoomLocked) return;
    if (this.failed) { this.onAutoPageFailure(); return; }
    if (!this.loaded) return;
    // 适宽长图先读完当前图片，不能直接切走遗漏下半部分。
    if (this.fitsViewport() || this.pageScroller.isAtEnd()) this.onAutoPageEnd();
    else this.pageScroller.scrollBy(0, this.pageHeight * 0.85);
  }

  @Monitor('loaded', 'failed')
  private syncAutoPageImage(): void {
    if (this.failed) this.onAutoPageFailure();
    else if (this.loaded) this.onAutoPageDelay();
  }

  private loadImage(): void {
    this.finishImage('reload');
    this.releaseManagedBitmap();
    this.bitmapFailed = false;
    this.imageReadyReported = false;
    this.resolvedUrl = '';
    this.resetZoom();
    const page = this.page;
    page.trimWhiteBorderReady = false;
    const ticket = ++this.imageSerial;
    this.startedAt = Date.now();
    this.displayLogged = false;
    this.failed = false;
    this.loaded = false;
    this.cropSerial++;
    this.crop = this.displayCrop(new ComicCropRect());
    this.processedWidth = 0;
    this.processedUrl = ''; this.pluginBusy = false; this.pluginFailed = false; this.pluginSerial++;
    this.enhancedUrl = '';
    this.enhancementFailed = false;
    this.enhancementSerial++;
    this.colorSerial++;
    this.coloredUrl = '';
    this.colorFailed = false;
    this.colorBusy = false;
    this.colorReadyAt = 0;
    this.pendingUrl = page.url;
    const local = this.pendingUrl.startsWith('/') || this.pendingUrl.startsWith('file://');
    const knownSize = (page.width > 0 && page.height > 0) ||
      (local && ComicReaderService.reuseImageSize(page, this.pendingUrl));
    this.ratio = knownSize ? page.height / page.width : 0;
    this.imageRequested = false;
    // LazyForEach also creates offscreen cache nodes. They must not download ahead of the visible page.
    if (!this.visible && !local) return;
    this.imageRequested = true;
    const cancelled = (): boolean => !this.alive || ticket !== this.imageSerial;
    const logging = DiagnosticLogService.isEnabled();
    const initialHeight = logging ? this.imageHeight() : 0;
    ComicImageLoader.load(page.sourceUrl, this.pendingUrl, cancelled, this.visible, page.index + 1).then(async (path: string): Promise<void> => {
      if (cancelled()) return;
      const fetchedAt = logging ? Date.now() : 0;
      const dimensionHit = logging && ReaderImageDimensions.size(path) !== null;
      if (!knownSize) {
        await ComicReaderService.prepareImage(page, path);
        if (cancelled()) return;
      }
      const resolved = path.startsWith('/') ? fileUri.getUriFromPath(path) : path;
      if (this.trimWhiteBorder) {
        const crop = await ComicWhiteBorderService.inspect(resolved);
        if (cancelled()) return;
        // 等待解码时允许反复开关；结果属于当前图片，按最终开关值应用。
        if (this.trimWhiteBorder) this.crop = this.displayCrop(crop);
      }
      if (!knownSize && page.width > 0 && page.height > 0) this.ratio = page.height / page.width;
      if (logging) {
        const width = this.decodeWidth();
        const height = Math.max(1, Math.floor(width * this.originalRatio()));
        this.imageAssignedAt = Date.now();
        ComicScrollDiagnostics.pendingImages++;
        this.imageDetail = `page=${page.index + 1} node=${this.cacheOwner} serial=${ticket} visible=${this.visible} ` +
          `local=${local} knownSize=${knownSize} dimensionHit=${dimensionHit} bytes=${ReaderCacheService.indexedBytes(path)} ` +
          `sourcePx=${page.width}x${page.height} targetPx=${width}x${height} rgbaKiBEst=${Math.round(width * height / 256)} ` +
          `heightVp=${Math.round(initialHeight)}->${Math.round(this.imageHeight())} ` +
          `fetchMs=${fetchedAt - this.startedAt} prepareCropMs=${this.imageAssignedAt - fetchedAt}`;
      }
      this.resolvedUrl = resolved;
      page.trimWhiteBorderReady = true;
      this.protectImage();
      this.onGeometryReady();
      this.processPlugins();
      this.enhance();
      this.colorize();
      const context = this.getUIContext().getHostContext();
      if (context) ComicReaderService.imageReady(page, path, context).catch((): void => {});
    }).catch((): void => {
      if (!cancelled()) {
        if (logging) DiagnosticLogService.info('comic.loadFailed', `page=${page.index + 1} ms=${Date.now() - this.startedAt}`);
        this.failed = true;
        page.trimWhiteBorderReady = true;
        this.onGeometryReady();
      }
    });
  }

  private protectImage(): void {
    if (this.visible) ReaderCacheService.protect(this.cacheOwner, [this.resolvedUrl, this.processedUrl, this.enhancedUrl, this.coloredUrl]);
    else ReaderCacheService.release(this.cacheOwner);
    this.refreshManagedBitmap();
  }

  private localBitmapPath(): string {
    const uri = this.displayUrl();
    if (uri.length === 0) return '';
    if (uri.startsWith('file://')) {
      try { return new fileUri.FileUri(uri).path; } catch (_error) { return ''; }
    }
    return uri.startsWith('/') ? uri : '';
  }

  private managedBitmapActive(): boolean {
    return this.managedBitmap && !this.usesLongImage() && !this.bitmapFailed && this.localBitmapPath().length > 0;
  }

  private cancelPendingBitmap(): void {
    if (this.bitmapTimer >= 0) {
      clearTimeout(this.bitmapTimer);
      this.bitmapTimer = -1;
    }
    this.bitmapSerial++;
    ComicBitmapQueue.cancel(this.cacheOwner);
    this.bitmapLoading = false;
    this.pendingBitmapUri = '';
    this.pendingBitmapScale = 1;
  }

  private releaseBitmapLater(bitmap: image.PixelMap): void {
    // 等 Image 节点解除绑定后再释放，避免 PixelMap 在渲染节点仍引用时被标记释放导致原生缓冲迟迟不回收。
    setTimeout((): void => {
      bitmap.release().catch((error: Error): void => {
        if (DiagnosticLogService.isEnabled()) {
          DiagnosticLogService.info('comic.bitmap.releaseFailed', `stage=deferred error=${error ? error.message : 'unknown'}`);
        }
      });
    }, 32);
  }

  private releaseManagedBitmap(): void {
    this.cancelPendingBitmap();
    this.bitmapUri = '';
    const bitmap = this.pageBitmap;
    if (bitmap !== undefined) {
      this.pageBitmap = undefined;
      const kib = this.bitmapKiB;
      this.bitmapKiB = 0;
      if (kib > 0) ComicScrollDiagnostics.trackBitmap(kib, -1);
      this.releaseBitmapLater(bitmap);
    }
  }

  private refreshManagedBitmap(): void {
    if (!this.managedBitmap) return;
    if (!this.alive || !this.visible || !this.managedBitmapActive()) {
      if (this.pageBitmap !== undefined || this.bitmapLoading || this.bitmapTimer >= 0) this.releaseManagedBitmap();
      return;
    }
    const uri = this.displayUrl();
    const scale = this.decodeScale;
    if (this.pageBitmap !== undefined && this.bitmapUri === uri && this.bitmapScale === scale) return;
    if ((this.bitmapLoading || this.bitmapTimer >= 0) &&
      this.pendingBitmapUri === uri && this.pendingBitmapScale === scale) return;
    // 快速滑动时页面会在几十毫秒内离开屏幕；等可见区域稳定后再解码，避免为路过页反复分配整页位图。
    this.cancelPendingBitmap();
    const ticket = this.bitmapSerial;
    this.pendingBitmapUri = uri;
    this.pendingBitmapScale = scale;
    this.bitmapLoading = true;
    this.bitmapTimer = setTimeout((): void => {
      this.bitmapTimer = -1;
      if (ticket !== this.bitmapSerial || !this.alive || !this.visible || !this.managedBitmapActive() ||
        uri !== this.displayUrl() || scale !== this.decodeScale) {
        if (ticket === this.bitmapSerial) this.bitmapLoading = false;
        return;
      }
      const cancelled = (): boolean => ticket !== this.bitmapSerial || !this.alive || !this.visible ||
        uri !== this.displayUrl() || scale !== this.decodeScale || !this.managedBitmapActive();
      ComicBitmapQueue.schedule(this.cacheOwner,
        (): Promise<void> => this.loadManagedBitmap(ticket, uri, scale), cancelled);
    }, COMIC_BITMAP_SETTLE_MS);
  }

  @Monitor('decodeScale')
  private onDecodeScaleChanged(): void {
    if (this.alive && this.visible && this.resolvedUrl.length > 0) this.refreshManagedBitmap();
  }

  private async loadManagedBitmap(ticket: number, uri: string, scale: number): Promise<void> {
    const active = (): boolean => ticket === this.bitmapSerial && this.alive && this.visible &&
      uri === this.displayUrl() && scale === this.decodeScale && this.managedBitmapActive();
    if (!active()) return;
    const path = this.localBitmapPath();
    if (path.length === 0) return;
    const width = this.decodeWidth();
    const height = Math.max(1, Math.floor(width * this.originalRatio()));
    let source: image.ImageSource | undefined = undefined;
    try {
      source = image.createImageSource(path);
      if (source === undefined) throw new Error('comic image source unavailable');
      const bitmap = await source.createPixelMap({
        desiredSize: { width: width, height: height },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
      if (!active()) {
        await bitmap.release().catch((): void => {});
        return;
      }
      const previous = this.pageBitmap;
      const previousKiB = this.bitmapKiB;
      this.pageBitmap = bitmap;
      this.bitmapUri = uri;
      this.bitmapScale = scale;
      this.bitmapKiB = Math.round(width * height * 4 / 1024);
      this.bitmapLoading = false;
      ComicScrollDiagnostics.trackBitmap(this.bitmapKiB, 1);
      if (previous !== undefined && previous !== bitmap) {
        if (previousKiB > 0) ComicScrollDiagnostics.trackBitmap(previousKiB, -1);
        this.releaseBitmapLater(previous);
      }
      this.applyImageReady(width, height, true);
    } catch (_error) {
      if (ticket === this.bitmapSerial) {
        this.bitmapFailed = true;
        this.releaseManagedBitmap();
      }
    } finally {
      if (source !== undefined) await source.release().catch((): void => {});
    }
  }

  @Monitor('pluginRevision')
  private onPluginsChanged(): void {
    this.pluginSerial++; this.processedWidth = 0; this.processedUrl = ''; this.pluginBusy = false; this.pluginFailed = false;
    this.ratio = this.page.width > 0 ? this.page.height / this.page.width : 0;
    this.onTrimChanged();
    this.colorSerial++; this.coloredUrl = ''; this.colorBusy = false; this.colorFailed = false;
    this.enhancementSerial++; this.enhancedUrl = ''; this.enhancementFailed = false;
    this.processPlugins(); this.enhance(); this.colorize();
  }

  private processPlugins(): void {
    if (!this.alive || !this.visible || !this.colorizationActive || !this.pluginsActive ||
      !this.resolvedUrl || this.processedUrl || this.pluginBusy || this.pluginFailed) return;
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const ticket = ++this.pluginSerial;
    this.pluginBusy = true;
    const active = (): boolean => this.alive && this.visible && this.colorizationActive &&
      this.pluginsActive && ticket === this.pluginSerial;
    ComicImagePluginService.instance.transform(context, this.resolvedUrl, active).then(async (path: string): Promise<void> => {
      if (!active()) return;
      const source = image.createImageSource(new fileUri.FileUri(path).path);
      try {
        const info = await source.getImageInfo();
        const crop = this.trimWhiteBorder ? await ComicWhiteBorderService.inspect(path) : new ComicCropRect();
        if (!active()) return;
        this.processedWidth = info.size.width;
        this.ratio = info.size.height / info.size.width;
        this.crop = this.displayCrop(crop);
        this.processedUrl = path;
        this.protectImage(); this.onGeometryReady();
        this.enhance(); this.colorize();
      } finally { await source.release(); }
    }).catch((): void => {
      if (active()) {
        this.pluginFailed = true;
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_process_error') });
        this.enhance(); this.colorize();
      }
    }).finally((): void => { if (ticket === this.pluginSerial) this.pluginBusy = false; });
  }

  @Monitor('superResolution')
  onEnhancementChanged(): void {
    this.enhancedUrl = '';
    this.enhancementFailed = false;
    this.enhancementSerial++;
    this.protectImage();
    this.enhance();
  }

  private enhance(): void {
    if (this.pluginsActive && !this.processedUrl && !this.pluginFailed) return;
    if (this.colorization || this.translation || !this.visible || !this.resolvedUrl || !this.superResolution || this.enhancedUrl || this.enhancementFailed) return;
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const ticket = ++this.enhancementSerial;
    const active = (): boolean => this.visible && this.superResolution && ticket === this.enhancementSerial;
    ComicSuperResolutionService.enhance(context, this.processedUrl || this.resolvedUrl, active,
      this.getUIContext().vp2px(this.imageWidth())).then((uri: string): void => {
      if (!active()) return;
      this.enhancedUrl = uri;
      this.protectImage();
      this.enhancementFailed = !uri;
    }).catch((): void => { if (active()) this.enhancementFailed = true; });
  }

  @Monitor('colorization', 'translation', 'translationDirection')
  private onColorizationChanged(): void {
    this.colorSerial++;
    this.colorBusy = false;
    this.coloredUrl = '';
    this.colorFailed = false;
    this.colorReadyAt = 0;
    if (this.colorization || this.translation) { this.enhancementSerial++; this.enhancedUrl = ''; }
    this.protectImage();
    this.colorize();
    if (!this.colorization && !this.translation) this.enhance();
  }

  @Monitor('colorizationActive')
  private onAiActiveChanged(): void {
    this.colorSerial++;
    this.colorBusy = false;
    this.pluginSerial++;
    this.pluginBusy = false;
    this.processPlugins();
    this.colorize();
  }

  @Monitor('membership.developerAccess', 'membership.revalidating', 'membership.expiresAt',
    'membership.productId', 'membership.verifiedAt')
  private onAiMembershipChanged(): void {
    this.onColorizationChanged();
    this.onEnhancementChanged();
  }

  private colorize(): void {
    if (this.pluginsActive && !this.processedUrl && !this.pluginFailed) return;
    const translate = this.translation && this.membership.hasAccess;
    if (!this.membership.hasAccess || !this.alive || !this.visible || (!this.colorization && !translate) || !this.colorizationActive ||
      !this.resolvedUrl || this.coloredUrl || this.colorBusy || this.colorFailed) return;
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const ticket = ++this.colorSerial;
    const trace = `${this.cacheOwner}-${ticket}`;
    const started = Date.now();
    this.colorStartedAt = started;
    this.colorTrace = trace;
    this.colorReadyAt = 0;
    this.coloredWithTranslation = translate;
    this.colorBusy = true;
    const active = (): boolean => this.alive && this.visible && this.membership.hasAccess &&
      (this.colorization || translate) && this.colorizationActive &&
      ticket === this.colorSerial;
    ComicColorizationService.transform(context, this.processedUrl || this.resolvedUrl, active,
      translate ? this.translationDirection : '', this.colorization, trace).then((path: string): void => {
      if (!active()) return;
      this.colorReadyAt = path ? Date.now() : 0;
      console.info(`[ComicAiView] trace=${trace} stage=result ready=${path.length > 0} total=${Date.now() - started}ms`);
      this.coloredUrl = path;
      this.protectImage();
    }).catch((error: Error): void => {
      if (active()) { this.colorFailed = true; this.onColorError(error.message); }
    }).finally((): void => { if (ticket === this.colorSerial) this.colorBusy = false; });
  }

  @Monitor('trimWhiteBorder', 'appearance')
  private async onTrimChanged(): Promise<void> {
    const ticket = ++this.cropSerial;
    this.page.trimWhiteBorderReady = false;
    this.resetZoom();
    if (!this.trimWhiteBorder) this.crop = this.displayCrop(new ComicCropRect());
    else if (this.resolvedUrl) {
      const crop = await ComicWhiteBorderService.inspect(this.processedUrl || this.resolvedUrl);
      if (!this.alive || ticket !== this.cropSerial) return;
      this.crop = this.displayCrop(crop);
    }
    this.page.trimWhiteBorderReady = !this.trimWhiteBorder || this.resolvedUrl.length > 0;
    this.onGeometryReady();
  }

  private displayCrop(auto: ComicCropRect): ComicCropRect {
    const value = this.appearance;
    const left = Math.max(auto.x, value.cropLeft / 100);
    const top = Math.max(auto.y, value.cropTop / 100);
    const right = Math.min(auto.x + auto.width, 1 - value.cropRight / 100);
    const bottom = Math.min(auto.y + auto.height, 1 - value.cropBottom / 100);
    const width = Math.max(0.1, right - left);
    if (this.page.splitSide > 0) {
      return new ComicCropRect(left + (this.page.splitSide === 2 ? width / 2 : 0), top,
        width / 2, Math.max(0.1, bottom - top));
    }
    return new ComicCropRect(left, top, width, Math.max(0.1, bottom - top));
  }

  private originalRatio(): number {
    return this.ratio > 0 ? this.ratio : this.page.width > 0 && this.page.height > 0 ?
      this.page.height / this.page.width : 1.45;
  }

  private imageRatio(): number {
    return this.originalRatio() * this.crop.height / this.crop.width;
  }

  private fitsViewport(): boolean {
    return this.displayMode === 2 || (this.displayMode === 3 && this.paged) ||
      (this.displayMode === 0 && this.fitScreen);
  }

  private imageHeight(): number {
    // 分片连续拼接时高度必须落在物理像素上，避免逐片取整露出深色底。
    const ui = this.getUIContext();
    const height = this.imageWidth() * this.imageRatio();
    return ui.px2vp(Math.max(1, Math.round(ui.vp2px(height))));
  }

  private imageWidth(): number {
    let width = this.fitsViewport() ? Math.min(this.pageWidth, this.pageHeight / this.imageRatio()) : this.pageWidth;
    if (this.displayMode === 3 && this.page.width > 0) {
      width = Math.min(width, this.getUIContext().px2vp(this.page.width * this.crop.width));
    }
    return Math.max(1, width);
  }

  private contentHeight(): number {
    return this.paged && this.fitsViewport() ? this.pageHeight : this.imageHeight();
  }

  private imageX(): number { return this.zoomState.scale > 1 ? this.zoomState.x : (this.pageWidth - this.imageWidth()) / 2; }
  private imageY(): number { return this.zoomState.scale > 1 ? this.zoomState.y : (this.contentHeight() - this.imageHeight()) / 2; }

  private decodeWidth(): number {
    const ratio = this.originalRatio();
    const nativeWidth = (this.processedWidth || this.page.width || 1536) * (this.enhancedUrl ? 4 : 1);
    const enlarged = this.decodeScale > 1;
    return Math.max(1, Math.floor(Math.min(this.getUIContext().vp2px(this.imageWidth() / this.crop.width) * this.decodeScale,
      enlarged ? 4096 : 3072, (enlarged ? 8192 : 4096) / ratio,
      Math.sqrt((enlarged ? 8 : 4) * 1024 * 1024 / ratio), nativeWidth)));
  }

  private targetDecodeWidth(): number {
    const nativeWidth = (this.processedWidth || this.page.width || 1536) * (this.enhancedUrl ? 4 : 1);
    return Math.max(1, Math.floor(Math.min(this.getUIContext().vp2px(this.imageWidth() / this.crop.width) *
      this.decodeScale, this.decodeScale > 1 ? 4096 : 3072, nativeWidth)));
  }

  private usesLongImage(): boolean {
    return this.originalRatio() >= 4 && this.targetDecodeWidth() > this.decodeWidth();
  }

  private onLongImageReady(): void {
    this.loaded = true;
    this.finishImage('ready');
    this.onPresentationReady();
    if (this.coloredUrl && this.colorReadyAt > 0) {
      console.info(`[ComicAiView] trace=${this.colorTrace} stage=image-complete ` +
        `display=${Date.now() - this.colorReadyAt}ms total=${Date.now() - this.colorStartedAt}ms`);
      this.colorReadyAt = 0;
    }
    if (this.displayLogged === false) {
      this.displayLogged = true;
      hilog.info(0x0001, 'ComicReader', 'image displayed page=%{public}d ms=%{public}d',
        this.page.index + 1, Date.now() - this.startedAt);
    }
  }

  private applyImageReady(width: number, height: number, complete: boolean): void {
    if (width > 0 && height > 0) {
      if (!this.coloredUrl && !this.enhancedUrl && this.ratio <= 0) this.ratio = height / width;
      // 懒加载节点回收后仍保留已知比例，避免回滚时先按占位高度再跳一次。
      if (!this.coloredUrl && !this.enhancedUrl && this.page.width <= 0) {
        this.page.width = width; this.page.height = height;
      }
    }
    this.loaded = true;
    if (complete && !this.imageReadyReported) {
      this.imageReadyReported = true;
      this.finishImage('ready');
      this.onPresentationReady();
    }
    if (complete && this.coloredUrl && this.colorReadyAt > 0) {
      console.info(`[ComicAiView] trace=${this.colorTrace} stage=image-complete ` +
        `display=${Date.now() - this.colorReadyAt}ms total=${Date.now() - this.colorStartedAt}ms`);
      this.colorReadyAt = 0;
    }
    if (width > 0 && height > 0 && !this.displayLogged) {
      this.displayLogged = true;
      hilog.info(0x0001, 'ComicReader', 'image displayed page=%{public}d ms=%{public}d',
        this.page.index + 1, Date.now() - this.startedAt);
    }
  }

  private onImageError(): void {
    this.finishImage('error');
    if (this.coloredUrl) { this.coloredUrl = ''; this.colorFailed = true; this.onColorError('comic_ai_invalid_image'); }
    else if (this.enhancedUrl) { this.enhancedUrl = ''; this.enhancementFailed = true; }
    else this.failed = true;
  }

  @Monitor('pageWidth', 'pageHeight', 'viewportTop', 'fitScreen', 'displayMode')
  private onZoomLayoutChanged(): void { this.resetZoom(); }

  @Monitor('zoomOwner')
  private onZoomOwnerChanged(): void {
    if (this.zoomLocked && this.zoomOwner !== this.cacheOwner) this.resetZoom();
  }

  private resetZoom(): void {
    this.holdZoomActive = false;
    this.zoomState = new ComicZoomTransform();
    this.decodeScale = 1;
    this.pinchSequence = false;
    this.reportZoom();
  }

  private reportZoom(): void {
    const active = this.holdZoomActive || this.pinchSequence || this.zoomState.scale > 1;
    if (active === this.zoomLocked) return;
    this.zoomLocked = active;
    this.onZoomChange(this.cacheOwner, active);
  }

  private zoomTouch(event: TouchEvent): void {
    const touch = event.touches[0] ?? event.changedTouches[0];
    if (touch !== undefined && event.type === TouchType.Down) this.imageWindowY = touch.windowY - touch.y;
    if (event.type === TouchType.Up || event.type === TouchType.Cancel || event.touches.length > 1) {
      this.finishHoldZoom();
    }
    if (event.touches.length > 1) this.pinchSequence = true;
    // 部分设备在 Up 的 touches 中仍包含刚抬起的触点，按 id 排除 changedTouches。
    const remaining = event.type === TouchType.Up ? event.touches.filter((point: TouchObject): boolean =>
      !event.changedTouches.some((changed: TouchObject): boolean => changed.id === point.id)).length : event.touches.length;
    if (event.type === TouchType.Cancel || (event.type === TouchType.Up && remaining === 0)) {
      this.pinchSequence = false;
    }
    this.reportZoom();
  }

  private currentZoomGeometry(): ComicZoomTransform {
    const top = this.viewportTop - this.imageWindowY;
    const bottom = top + this.pageHeight;
    return this.paged && this.fitsViewport() ? (this.zoomState.scale > 1 ? this.zoomState :
      ComicZoomTransform.contain(this.imageWidth(), this.imageHeight(), this.pageWidth, this.pageHeight)) :
      this.zoomState.scale > 1 ? this.zoomState.viewport(top, bottom) :
        ComicZoomTransform.fit(this.imageWidth(), this.imageHeight(), top, bottom, this.pageWidth);
  }

  private beginHoldZoom(event: GestureEvent): void {
    const finger = event.fingerList[0];
    if (!this.loaded || this.failed || this.holdZoomActive || this.pinchSequence || finger === undefined) return;
    this.holdZoomStart = this.zoomState;
    this.holdDecodeScale = this.decodeScale;
    this.holdZoomActive = true;
    // 使用手指在固定图片容器内的坐标，长图和留白分页共用既有可见窗口边界。
    const geometry = this.currentZoomGeometry();
    this.zoomState = geometry.zoom(geometry.scale * 2.5, finger.localX, finger.localY);
    this.decodeScale = this.zoomState.scale;
    this.reportZoom();
  }

  private finishHoldZoom(): void {
    if (!this.holdZoomActive) return;
    this.holdZoomActive = false;
    this.zoomState = this.holdZoomStart;
    this.decodeScale = this.holdDecodeScale;
    this.reportZoom();
  }

  private beginPinch(event: GestureEvent): void {
    this.finishHoldZoom();
    this.gestureStart = this.currentZoomGeometry();
    this.pinchX = event.pinchCenterX;
    this.pinchY = event.pinchCenterY;
    this.updatePinch(event);
  }

  private updatePinch(event: GestureEvent): void {
    this.zoomState = this.gestureStart.zoom(this.gestureStart.scale * event.scale, this.pinchX, this.pinchY)
      .pan(event.pinchCenterX - this.pinchX, event.pinchCenterY - this.pinchY);
    this.reportZoom();
  }

  private finishPinch(): void {
    // 松手后再提高解码尺寸，避免每帧重解码；回到 1 倍即恢复原图位置与滚动。
    this.decodeScale = this.zoomState.scale;
    this.reportZoom();
  }

  private displayUrl(): string {
    return (this.membership.hasAccess ? this.coloredUrl || this.enhancedUrl : '') || this.processedUrl || this.resolvedUrl;
  }

  private decodeSize(): ImageSourceSize {
    const widthPx = this.decodeWidth();
    const heightPx = Math.max(1, Math.floor(widthPx * this.originalRatio()));
    const ui = this.getUIContext();
    // Image.sourceSize numbers are vp, while decoder budgets and native image dimensions are pixels.
    return { width: ui.px2vp(widthPx), height: ui.px2vp(heightPx) };
  }

  @Builder
  imageContent(): void {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.usesLongImage()) {
          ComicLongImage({ uri: this.displayUrl(), targetWidth: this.targetDecodeWidth(),
            renderWidth: this.imageWidth() * this.zoomState.scale / this.crop.width,
            renderHeight: this.imageHeight() * this.zoomState.scale / this.crop.height,
            onReady: (): void => this.onLongImageReady(), onError: (): void => this.onImageError() })
            .position({ x: -this.crop.x * this.imageWidth() * this.zoomState.scale / this.crop.width,
              y: -this.crop.y * this.imageHeight() * this.zoomState.scale / this.crop.height })
            .accessibilityText($r('app.string.comic_page_number', this.page.index + 1))
        } else if (this.managedBitmapActive()) {
          if (this.pageBitmap !== undefined) {
            Image(this.pageBitmap)
            .id(`${this.page.key}:${this.retry}`)
            .width(this.imageWidth() * this.zoomState.scale / this.crop.width)
            .height(this.imageHeight() * this.zoomState.scale / this.crop.height)
            .position({ x: -this.crop.x * this.imageWidth() * this.zoomState.scale / this.crop.width,
              y: -this.crop.y * this.imageHeight() * this.zoomState.scale / this.crop.height })
            .draggable(false)
            .objectFit(ImageFit.Fill)
            .autoResize(false)
            .onError(() => this.onImageError())
            .accessibilityText($r('app.string.comic_page_number', this.page.index + 1))
          }
        } else {
          Image(this.displayUrl())
          .id(`${this.page.key}:${this.retry}`)
          .width(this.imageWidth() * this.zoomState.scale / this.crop.width)
          .height(this.imageHeight() * this.zoomState.scale / this.crop.height)
          .position({ x: -this.crop.x * this.imageWidth() * this.zoomState.scale / this.crop.width,
            y: -this.crop.y * this.imageHeight() * this.zoomState.scale / this.crop.height })
          .draggable(false)
          // 容器已按原图比例计算；Fill 消除解码宽高取整造成的亚像素留边。
          .objectFit(ImageFit.Fill)
          .syncLoad(false)
          .autoResize(true)
          .sourceSize(this.decodeSize())
          .onComplete((event) => {
            if (event && event.width > 0 && event.height > 0) {
              this.applyImageReady(event.width, event.height, event.loadingStatus === 1);
            }
          })
          .onError(() => this.onImageError())
          .accessibilityText($r('app.string.comic_page_number', this.page.index + 1))
        }
      }.width(this.imageWidth() * this.zoomState.scale).height(this.imageHeight() * this.zoomState.scale)
        .position({ x: this.imageX(), y: this.imageY() }).clip(true)
      if (this.colorBusy) {
        Row({ space: 6 }) {
          InfinityLoadingIndicator({ indicatorSize: 18 })
          Text(this.coloredWithTranslation && this.colorization ? $r('app.string.comic_ai_color_translate_working') :
            this.coloredWithTranslation ? $r('app.string.comic_ai_translate_working') : $r('app.string.comic_ai_color_working'))
            .fontSize(12).fontColor(Color.White)
        }.padding(8).backgroundColor('#99000000').borderRadius(12).margin({ top: 8, left: 8 })
          .hitTestBehavior(HitTestMode.None)
      }
    }.width(this.pageWidth).height(this.contentHeight()).clip(true)
      .onTouch((event: TouchEvent): void => this.zoomTouch(event))
      .priorityGesture(GestureGroup(GestureMode.Exclusive,
        PinchGesture({ fingers: 2 })
          .onActionStart((event: GestureEvent): void => this.beginPinch(event))
          .onActionUpdate((event: GestureEvent): void => this.updatePinch(event))
          .onActionEnd((): void => this.finishPinch())
          .onActionCancel((): void => this.finishPinch()),
        LongPressGesture({ fingers: 1, repeat: false, duration: 400 })
          .onAction((event: GestureEvent): void => this.beginHoldZoom(event))
          .onActionEnd((): void => this.finishHoldZoom())
          .onActionCancel((): void => this.finishHoldZoom()),
        PanGesture({ fingers: 1, direction: PanDirection.All }).tag('comic-image-pan')
          .onActionStart((): void => { this.gestureStart = this.zoomState; })
          .onActionUpdate((event: GestureEvent): void => {
            this.zoomState = this.gestureStart.pan(event.offsetX, event.offsetY);
          })
      ))
      .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult =>
        info.tag === 'comic-image-pan' && (this.zoomState.scale <= 1 || this.pinchSequence) ?
          GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE)
  }

  build() {
    Stack() {
      if (!this.loaded && !this.failed) {
        InfinityLoadingIndicator({ indicatorSize: 28 })
      }
      if (this.failed) {
        Column({ space: 12 }) {
          Text($r('app.string.comic_image_failed', this.page.index + 1)).fontColor(this.placeholderColor).fontSize(14)
          Button($r('app.string.comic_retry')).backgroundColor(AppColor.Brand).fontColor(Color.White)
            .onClick(() => { this.retry++; this.loadImage(); })
        }
      } else if (this.resolvedUrl && this.fitsViewport()) {
        this.imageContent()
      } else if (this.resolvedUrl && this.paged) {
        Scroll(this.pageScroller) {
          this.imageContent()
        }.width(this.pageWidth).height(this.pageHeight)
          .scrollable(ScrollDirection.Vertical).scrollBar(BarState.Off).enableScrollInteraction(!this.zoomLocked)
      } else if (this.resolvedUrl) {
        // 连续模式由外层 List 统一滚动，不为每张长图创建一个禁用滚动的 Scroll。
        this.imageContent()
      }

    }
    .width(this.pageWidth).height(this.paged ? this.pageHeight : this.imageHeight()).clip(true)
    // 纸张背景由阅读页统一绘制，分页、滚动和连页图片均透出同一背景与纹理。
    .backgroundColor(Color.Transparent)
    .onVisibleAreaChange([0.01], (_visible: boolean, ratio: number) => {
      const visible = ratio > 0;
      if (this.visible === visible) return;
      this.visible = visible;
      if (this.colorization || this.translation) {
        console.info(`[ComicAiView] owner=${this.cacheOwner} stage=visibility visible=${visible} resolved=${this.resolvedUrl.length > 0}`);
      }
      this.protectImage();
      if (visible) {
        if (!this.imageRequested) this.loadImage();
        else ComicImageLoader.promote(this.page.sourceUrl, this.pendingUrl);
        this.processPlugins();
        this.enhance();
        this.colorize();
      }
      else {
        this.resetZoom(); this.enhancementSerial++; this.colorSerial++; this.colorBusy = false;
        this.pluginSerial++; this.pluginBusy = false;
      }
    })
  }
}

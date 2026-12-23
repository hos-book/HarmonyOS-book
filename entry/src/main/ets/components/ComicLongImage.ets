import { image } from '@kit.ImageKit';
import { fileUri } from '@kit.CoreFileKit';
import { comicImageTiles } from 'libhsda_core.so';

class ComicImageTile {
  uri: string;
  sourceWidth: number;
  sourceHeight: number;
  top: number;
  height: number;
  decodedWidth: number;
  decodedHeight: number;

  constructor(uri: string = '', sourceWidth: number = 1, sourceHeight: number = 1, top: number = 0,
    height: number = 1, decodedWidth: number = 1, decodedHeight: number = 1) {
    this.uri = uri;
    this.sourceWidth = sourceWidth;
    this.sourceHeight = sourceHeight;
    this.top = top;
    this.height = height;
    this.decodedWidth = decodedWidth;
    this.decodedHeight = decodedHeight;
  }

  key(): string {
    return `${this.uri}:${this.top}:${this.height}:${this.decodedWidth}:${this.decodedHeight}`;
  }
}

@ComponentV2
struct ComicLongImageTile {
  @Param tile: ComicImageTile = new ComicImageTile();
  @Param renderWidth: number = 1;
  @Param renderHeight: number = 1;
  @Event onReady: () => void = () => {};
  @Event onError: () => void = () => {};
  @Local bitmap: image.PixelMap | undefined = undefined;
  private visible: boolean = false;
  private serial: number = 0;

  aboutToDisappear(): void {
    this.visible = false;
    this.releaseBitmap();
  }

  private releaseBitmap(): void {
    this.serial++;
    const bitmap = this.bitmap;
    this.bitmap = undefined;
    if (bitmap) bitmap.release().catch((): void => {});
  }

  private async loadBitmap(): Promise<void> {
    const ticket = ++this.serial;
    const tile = this.tile;
    try {
      const path = tile.uri.startsWith('file://') ? new fileUri.FileUri(tile.uri).path : tile.uri;
      const source = image.createImageSource(path);
      let bitmap: image.PixelMap;
      try {
        bitmap = await source.createPixelMap({
          desiredRegion: { x: 0, y: tile.top, size: { width: tile.sourceWidth, height: tile.height } },
          desiredSize: { width: tile.decodedWidth, height: tile.decodedHeight },
          desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
          cropAndScaleStrategy: image.CropAndScaleStrategy.CROP_FIRST
        });
      } finally {
        await source.release();
      }
      if (ticket === this.serial && this.visible) this.bitmap = bitmap;
      else await bitmap.release();
    } catch (_) {
      if (ticket === this.serial && this.visible) this.onError();
    }
  }

  build() {
    Stack() {
      if (this.bitmap) {
        Image(this.bitmap)
          .width('100%').height('100%')
          .objectFit(ImageFit.Fill).autoResize(false).draggable(false)
          .onComplete((event) => { if (event?.loadingStatus === 1) this.onReady(); })
          .onError(() => this.onError())
      }
    }
    .width(this.renderWidth).height(this.renderHeight)
    .onVisibleAreaChange([0], (_visible: boolean, ratio: number) => {
      const visible = ratio > 0;
      if (visible === this.visible) return;
      this.visible = visible;
      if (visible) this.loadBitmap();
      else this.releaseBitmap();
    })
  }
}

@ComponentV2
export struct ComicLongImage {
  @Param uri: string = '';
  @Param renderWidth: number = 1;
  @Param renderHeight: number = 1;
  @Param targetWidth: number = 1;
  @Event onReady: () => void = () => {};
  @Event onError: () => void = () => {};
  @Local tiles: ComicImageTile[] = [];
  private sourceWidth: number = 0;
  private sourceHeight: number = 0;
  private serial: number = 0;

  aboutToAppear(): void { this.loadSource(); }

  aboutToDisappear(): void { this.serial++; }

  @Monitor('uri')
  private async loadSource(): Promise<void> {
    const ticket = ++this.serial;
    const uri = this.uri;
    this.tiles = [];
    this.sourceWidth = 0;
    this.sourceHeight = 0;
    try {
      const path = uri.startsWith('file://') ? new fileUri.FileUri(uri).path : uri;
      const source = image.createImageSource(path);
      try {
        const info = await source.getImageInfo();
        if (ticket === this.serial) {
          this.sourceWidth = info.size.width;
          this.sourceHeight = info.size.height;
          this.planTiles();
        }
      } finally {
        await source.release();
      }
    } catch (_) {
      if (ticket === this.serial) this.onError();
    }
  }

  @Monitor('targetWidth')
  private planTiles(): void {
    if (this.sourceWidth <= 0 || this.sourceHeight <= 0) return;
    const rows = new Uint32Array(comicImageTiles(this.sourceWidth, this.sourceHeight, this.targetWidth));
    const tiles: ComicImageTile[] = [];
    for (let i = 0; i < rows.length; i += 4) {
      tiles.push(new ComicImageTile(this.uri, this.sourceWidth, this.sourceHeight,
        rows[i], rows[i + 1], rows[i + 2], rows[i + 3]));
    }
    this.tiles = tiles;
  }

  private boundary(tile: ComicImageTile, y: number): number {
    const ui = this.getUIContext();
    return ui.px2vp(Math.round(ui.vp2px(this.renderHeight) * y / tile.sourceHeight));
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.tiles, (tile: ComicImageTile) => {
        ComicLongImageTile({ tile: tile, renderWidth: this.renderWidth,
          renderHeight: this.boundary(tile, tile.top + tile.height) - this.boundary(tile, tile.top),
          onReady: (): void => this.onReady(), onError: (): void => this.onError() })
          .position({ x: 0, y: this.boundary(tile, tile.top) })
      }, (tile: ComicImageTile): string => tile.key())
    }
    .width(this.renderWidth).height(this.renderHeight)
  }
}

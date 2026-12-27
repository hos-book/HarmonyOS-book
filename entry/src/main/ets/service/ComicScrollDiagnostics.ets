import { display, FrameCallback, UIContext } from '@kit.ArkUI';
import { taskpool } from '@kit.ArkTS';
import { hidebug } from '@kit.PerformanceAnalysisKit';
import { ComicImageLoader } from './ComicImageLoader';
import { ComicBitmapQueue } from './ComicBitmapQueue';
import { comicPssKiB } from './ComicImageWorker';
import { DiagnosticLogService } from './DiagnosticLogService';

/** ArkUI 帧回调间隔，按显示刷新率估算错过的周期。 */
export class ComicScrollDiagnostics extends FrameCallback {
  static pendingImages: number = 0;
  static created: number = 0;
  static removed: number = 0;
  static liveBitmaps: number = 0;
  static liveBitmapKiB: number = 0;

  static trackBitmap(kib: number, delta: number): void {
    ComicScrollDiagnostics.liveBitmaps = Math.max(0, ComicScrollDiagnostics.liveBitmaps + delta);
    ComicScrollDiagnostics.liveBitmapKiB = Math.max(0, ComicScrollDiagnostics.liveBitmapKiB + delta * kib);
  }
  private static memoryAt: number = 0;
  private ui: UIContext;
  private context: () => string;
  private running: boolean = true;
  private hz: number = 0;
  private last: number = 0;
  private elapsed: number = 0;
  private intervals: number = 0;
  private missed: number = 0;
  private longest: number = 0;
  private worst: string = '';
  private createdAtStart: number = ComicScrollDiagnostics.created;
  private removedAtStart: number = ComicScrollDiagnostics.removed;

  constructor(ui: UIContext, context: () => string) {
    super();
    this.ui = ui;
    this.context = context;
    try { this.hz = display.getDefaultDisplaySync().refreshRate; } catch (_error) { this.hz = 0; }
    this.ui.postFrameCallback(this);
  }

  onFrame(timeInNano: number): void {
    if (!this.running || !DiagnosticLogService.isEnabled()) return;
    if (this.last > 0) {
      const gap = (timeInNano - this.last) / 1000000;
      this.elapsed += gap;
      this.intervals++;
      this.missed += Math.max(0, Math.round(gap * this.hz / 1000) - 1);
      if (gap > this.longest) {
        this.longest = gap;
        if (gap >= 80) this.worst = `gapEnd=${Date.now()} ${this.details()}`;
      }
      if (this.elapsed >= 1000) this.flush();
    }
    this.last = timeInNano;
    this.ui.postFrameCallback(this);
  }

  stop(): void {
    this.running = false;
    this.flush();
  }

  private details(): string {
    return `${this.context()} pendingImages=${ComicScrollDiagnostics.pendingImages} ` +
      `liveBitmaps=${ComicScrollDiagnostics.liveBitmaps}/${Math.round(ComicScrollDiagnostics.liveBitmapKiB / 1024)}MiB ` +
      `bitmapQueue=${ComicBitmapQueue.active()}a/${ComicBitmapQueue.pending()}q ${ComicImageLoader.workload()}`;
  }

  private flush(): void {
    if (this.elapsed <= 0) return;
    DiagnosticLogService.info('comic.scroll', `ms=${Math.round(this.elapsed)} hz=${this.hz} ` +
      `callbackFps=${Math.round(this.intervals * 1000 / this.elapsed)} missedEst=${this.missed} maxGapMs=${Math.round(this.longest)} ` +
      `created=${ComicScrollDiagnostics.created - this.createdAtStart} removed=${ComicScrollDiagnostics.removed - this.removedAtStart} ` +
      (this.worst || this.details()));
    this.createdAtStart = ComicScrollDiagnostics.created;
    this.removedAtStart = ComicScrollDiagnostics.removed;
    this.elapsed = 0;
    this.intervals = 0;
    this.missed = 0;
    this.longest = 0;
    this.worst = '';
    if (Date.now() - ComicScrollDiagnostics.memoryAt >= 5000) {
      ComicScrollDiagnostics.memoryAt = Date.now();
      ComicScrollDiagnostics.memory();
    }
  }

  private static async memory(): Promise<void> {
    try {
      const pss = await taskpool.execute(comicPssKiB);
      const gpu = await hidebug.getGraphicsMemory();
      let nativeKiB = 0;
      try { nativeKiB = Math.round(Number(hidebug.getNativeHeapAllocatedSize()) / 1024); } catch (_error) { nativeKiB = 0; }
      DiagnosticLogService.info('comic.memory', `pssKiB=${pss} gpuKiB=${gpu} nativeKiB=${nativeKiB} ` +
        `liveBitmaps=${ComicScrollDiagnostics.liveBitmaps}/${Math.round(ComicScrollDiagnostics.liveBitmapKiB / 1024)}MiB ` +
        `bitmapQueue=${ComicBitmapQueue.active()}a/${ComicBitmapQueue.pending()}q ` +
        `${DiagnosticLogService.environment()}`);
    } catch (_error) {
      DiagnosticLogService.info('comic.memory', DiagnosticLogService.environment());
    }
  }
}

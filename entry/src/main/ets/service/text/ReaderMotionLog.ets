import { display, FrameCallback, UIContext } from '@kit.ArkUI';
import { DiagnosticLogService } from '../DiagnosticLogService';

/** 仅在一次阅读交互内采集 ArkUI 帧间隔，结束时合并写入。 */
export class ReaderMotionLog extends FrameCallback {
  private ui: UIContext;
  private stage: string;
  private start: number = Date.now();
  private from: string;
  private running: boolean = true;
  private hz: number;
  private last: number = 0;
  private intervals: number = 0;
  private elapsed: number = 0;
  private longest: number = 0;
  private missed: number = 0;
  private worst: string = '';
  private phase: string = 'start';
  private firstDraw: number = -1;
  private animationStart: number = 0;
  private animationMs: number = 0;
  private queueMs: number;
  prepareMs: number = 0;
  commitMs: number = 0;
  layoutWaitMs: number = 0;

  constructor(ui: UIContext, stage: string, from: string, queuedAt: number = 0) {
    super();
    this.ui = ui;
    this.stage = stage;
    this.from = from;
    this.queueMs = queuedAt > 0 ? this.start - queuedAt : 0;
    this.hz = display.getDefaultDisplaySync().refreshRate;
    ui.postFrameCallback(this);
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
        this.worst = this.phase;
      }
    }
    this.last = timeInNano;
    this.ui.postFrameCallback(this);
  }

  mark(phase: string): void {
    this.phase = phase;
    if (phase === 'animation' && !this.animationStart) this.animationStart = Date.now();
    if (phase === 'commit' && this.animationStart) this.animationMs = Date.now() - this.animationStart;
  }

  drawn(): void {
    if (this.firstDraw < 0) this.firstDraw = Date.now() - this.start;
  }

  finish(to: string, blank: boolean = false): void {
    this.running = false;
    const slow = Math.max(this.longest, this.queueMs, this.prepareMs, this.commitMs, this.layoutWaitMs, this.firstDraw) >= 80;
    const update = this.firstDraw >= 0 ? ` firstUpdateMs=${this.firstDraw}` : '';
    const timing = this.stage === 'turn' ?
      ` queueMs=${this.queueMs} prepareMs=${this.prepareMs} layoutWaitMs=${this.layoutWaitMs}` +
      ` animationMs=${this.animationMs} commitMs=${this.commitMs}` : '';
    const detail = slow || blank ?
      ` hz=${this.hz} intervals=${this.intervals} worstPhase=${this.worst} startMs=${this.start}` : '';
    DiagnosticLogService.info(`reader.${this.stage}${blank ? '.blank' : slow ? '.slow' : ''}`,
      `${this.from} -> ${to} totalMs=${Date.now() - this.start + this.queueMs}${update}` +
      `${timing} avgGapMs=${(this.elapsed / Math.max(1, this.intervals)).toFixed(1)}` +
      ` maxGapMs=${Math.round(this.longest)} missedEst=${this.missed}${detail}`);
  }
}

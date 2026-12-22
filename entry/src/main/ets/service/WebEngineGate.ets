/** 共享 Web 租约串行执行任务；同类任务可复用空闲宿主。 */
@ObservedV2
export class WebEngineGate {
  static readonly instance: WebEngineGate = new WebEngineGate();
  @Trace purpose: string = '';
  private idleTimer: number = -1;

  open(purpose: string): void {
    if (this.idleTimer >= 0) clearTimeout(this.idleTimer);
    this.idleTimer = -1;
    this.purpose = purpose;
  }

  finish(): void {
    this.idleTimer = setTimeout((): void => this.releaseIdle(), 30000);
  }

  releaseIdle(): void {
    if (this.idleTimer < 0) return;
    clearTimeout(this.idleTimer);
    this.idleTimer = -1;
    this.purpose = '';
  }
}

import { image } from '@kit.ImageKit';
import { FrameCallback } from '@kit.ArkUI';
import { MedalDefinition } from '../model/Medal';
import { WindowUtils } from '../utils/WindowUtils';

class MedalFrame extends FrameCallback {
  private renderFrame: (ms: number) => void;

  constructor(renderFrame: (ms: number) => void) {
    super();
    this.renderFrame = renderFrame;
  }

  onFrame(timeInNano: number): void {
    this.renderFrame(timeInNano / 1000000);
  }
}

@ComponentV2
export struct MedalStage {
  @Require @Param medal: MedalDefinition;
  @Param unlocked: boolean = false;
  private front?: image.PixelMap;
  private title: string = '';
  private hours: string = '';
  private brand: string = '';
  private canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private active: boolean = true;
  private startMs: number = 0;
  private delay: number = WindowUtils.getPageTransitionDuration();
  private frame: MedalFrame = new MedalFrame((ms: number): void => this.animateStage(ms));

  private async prepare(): Promise<void> {
    const resources = this.getUIContext().getHostContext()!.resourceManager;
    this.title = resources.getStringSync(this.medal.name.id);
    this.hours = resources.getStringSync($r('app.string.journey_medal_hours').id, this.medal.hours);
    this.brand = resources.getStringSync($r('app.string.gallery_brand').id);
    const bytes = await resources.getMediaContent(this.medal.image.id);
    const source = image.createImageSource(bytes.buffer);
    const front = await source.createPixelMap();
    await source.release();
    if (!this.active) {
      await front.release();
      return;
    }
    this.front = front;
    this.getUIContext().postFrameCallback(this.frame);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.front?.release();
  }

  private animateStage(ms: number): void {
    if (!this.active || !this.front) return;
    if (this.startMs === 0) this.startMs = ms;
    const elapsed = ms - this.startMs - this.delay;
    if (elapsed >= 0) {
      const ctx = this.canvas;
      ctx.clearRect(0, 0, ctx.width, ctx.height);
      if (this.unlocked && elapsed > 380) this.drawConfetti(elapsed - 380);
      const t = Math.min(1, Math.max(0, (elapsed - 220) / 1150));
      const angle = Math.PI * 2 * t - 0.65 * Math.sin(Math.PI * 2 * t);
      this.drawMedal(this.front, angle, Math.min(1, elapsed / 220));
    }
    if (elapsed < (this.unlocked ? 4300 : 1370)) this.getUIContext().postFrameCallback(this.frame);
  }

  private drawConfetti(ms: number): void {
    const ctx = this.canvas;
    const w = ctx.width;
    const h = ctx.height;
    for (let i = 0; i < 110; i++) {
      const progress = (ms - (i * 173 % 1450)) / (1450 + i * 83 % 980);
      if (progress < 0 || progress >= 1) continue;
      const phase = i + progress * 9;
      const x = w * ((i * 47 % 109) / 109) + 16 * Math.sin(phase);
      ctx.save();
      ctx.translate(x, progress * h);
      ctx.rotate(phase);
      ctx.globalAlpha = Math.min(0.85, (1 - progress) * 3);
      ctx.fillStyle = i % 3 === 0 ? '#A5C4F5' : '#F4F8FF';
      ctx.fillRect(-3, -1, 6, 0.6 + 1.8 * Math.abs(Math.cos(phase)));
      ctx.restore();
    }
  }

  private drawMedal(front: image.PixelMap, angle: number, entrance: number): void {
    const ctx = this.canvas;
    const size = Math.min(ctx.width * 0.72, 300) * (0.86 + 0.14 * entrance);
    const radius = size * 0.4;
    const cosine = Math.cos(angle);
    const scaleX = Math.abs(cosine);
    // 正交投影：端面中心沿厚度方向等距移动，圆柱中轴固定在画布中心。
    const offset = radius * 0.078 * Math.sin(angle);
    ctx.save();
    ctx.translate(ctx.width / 2, ctx.height / 2);
    ctx.globalAlpha = entrance;
    if (Math.abs(offset) > 0.01) {
      this.drawRim(radius, radius * scaleX, Math.abs(offset));
    }
    if (scaleX > 0.001) {
      ctx.translate(cosine >= 0 ? -offset : offset, 0);
      ctx.scale(scaleX, 1);
      if (cosine >= 0) {
        ctx.drawImage(front, -size / 2, -size / 2, size, size);
      } else {
        this.drawBack(radius);
      }
    }
    ctx.restore();
  }

  private drawRim(radius: number, projected: number, halfDepth: number): void {
    const ctx = this.canvas;
    const gold = ctx.createLinearGradient(0, -radius, 0, radius);
    gold.addColorStop(0, '#98612A');
    gold.addColorStop(0.21, '#EBC078');
    gold.addColorStop(0.36, '#FFF4C7');
    gold.addColorStop(0.55, '#CA9347');
    gold.addColorStop(0.76, '#966329');
    gold.addColorStop(1, '#F1C579');
    // 两个半椭圆与上下切线共同构成侧边轮廓，侧立时只剩金属厚度。
    ctx.beginPath();
    ctx.ellipse(halfDepth, 0, projected, radius, 0, -Math.PI / 2, Math.PI / 2);
    ctx.lineTo(-halfDepth, radius);
    ctx.ellipse(-halfDepth, 0, projected, radius, 0, Math.PI / 2, Math.PI * 1.5);
    ctx.closePath();
    ctx.fillStyle = gold;
    ctx.fill();
  }

  private drawBack(radius: number): void {
    const ctx = this.canvas;
    const gold = ctx.createLinearGradient(-radius, -radius, radius, radius);
    gold.addColorStop(0, '#DFAF5D');
    gold.addColorStop(0.48, '#FFF1CB');
    gold.addColorStop(1, '#EEC582');
    ctx.beginPath();
    ctx.arc(0, 0, radius, 0, Math.PI * 2);
    ctx.fillStyle = gold;
    ctx.fill();
    ctx.beginPath();
    ctx.arc(0, 0, radius * 0.92, 0, Math.PI * 2);
    ctx.strokeStyle = '#D8AE67';
    ctx.lineWidth = 1;
    ctx.stroke();
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = '#815222';
    ctx.font = `bold ${radius * 0.17}px sans-serif`;
    ctx.fillText(this.title, 0, -radius * 0.2, radius * 1.5);
    ctx.font = `${radius * 0.125}px sans-serif`;
    ctx.fillText(this.hours, 0, radius * 0.04, radius * 1.55);
    ctx.fillStyle = '#A47439';
    ctx.fillText(this.brand, 0, radius * 0.34);
  }

  build() {
    Canvas(this.canvas).width('100%').constraintSize({ maxWidth: 600 }).aspectRatio(1.15)
      .grayscale(this.unlocked ? 0 : 1)
      .onReady((): void => { this.prepare(); })
  }
}

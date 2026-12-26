import { common } from '@kit.AbilityKit';
import lazy { audio } from '@kit.AudioKit';
import lazy { media } from '@kit.MediaKit';
import { TextReadingSettings } from '../../model/TextReading';

const PAPER_SOUND_RESOURCE: string = 'page_turn_paper.wav';
/** 首次解码较慢时只在短时间内补播，避免翻页或设置预览结束很久后才响。 */
const LOAD_PLAY_WINDOW_MS: number = 260;

/** 翻页音效：SoundPool 短音默认与听书并发混音，不抢占朗读；不可用时静默，不影响翻页。 */
export class ReaderPageTurnSoundService {
  private disposed: boolean = false;
  private generation: number = 0;
  private pool: media.SoundPool | undefined = undefined;
  private poolGeneration: number = -1;
  private soundId: number = 0;
  private loading: Promise<void> | undefined = undefined;
  private cleanup: Promise<void> = Promise.resolve();
  private closeResource: (() => Promise<void>) | undefined = undefined;
  private failed: boolean = false;
  private lastRequestAt: number = 0;

  /** 播放一次翻页音效；当前只提供纸质书声音，none 表示关闭。 */
  play(context: common.Context | null | undefined, value: string | undefined): void {
    const sound = TextReadingSettings.normalizePageTurnSound(value);
    if (sound === 'none' || context === undefined || context === null || this.disposed || this.failed) return;
    this.lastRequestAt = Date.now();
    if (this.soundId > 0) {
      this.playSound();
    } else if ((this.pool === undefined || this.poolGeneration !== this.generation) && this.loading === undefined) {
      const generation = this.generation;
      this.loading = this.prepare(context, generation, this.cleanup).finally((): void => {
        if (generation === this.generation) this.loading = undefined;
      });
    }
  }

  /** 页面离开时释放 SoundPool 与 rawfile 句柄。 */
  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.generation++;
    this.soundId = 0;
    this.failed = false;
    this.lastRequestAt = 0;
    const loading = this.loading;
    this.loading = undefined;
    const previousCleanup = this.cleanup;
    this.cleanup = this.releaseAfter(previousCleanup, loading);
  }

  private async prepare(context: common.Context, generation: number, cleanup: Promise<void>): Promise<void> {
    try {
      await cleanup;
      if (this.disposed || generation !== this.generation) return;
      // SoundPool 的 MUSIC 短音默认并发混音，不抢占正在播放的听书音频。
      const info: audio.AudioRendererInfo = { usage: audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 1 };
      const pool = await media.createSoundPool(1, info);
      if (this.disposed || generation !== this.generation) {
        await pool.release();
        return;
      }
      this.pool = pool;
      this.poolGeneration = generation;
      const descriptor = await context.resourceManager.getRawFd(PAPER_SOUND_RESOURCE);
      this.closeResource = (): Promise<void> => context.resourceManager.closeRawFd(PAPER_SOUND_RESOURCE);
      if (this.disposed || generation !== this.generation) return;
      pool.on('loadComplete', (soundId: number): void => {
        if (this.disposed || generation !== this.generation) return;
        this.soundId = soundId;
        // 首次解码慢时丢弃过期请求，不在动画结束后补播。
        if (Date.now() - this.lastRequestAt <= LOAD_PLAY_WINDOW_MS) this.playSound();
      });
      pool.on('error', (): void => {
        if (generation !== this.generation) return;
        this.failed = true;
        this.soundId = 0;
      });
      await pool.load(descriptor.fd, descriptor.offset, descriptor.length);
    } catch (_error) {
      if (generation === this.generation) this.failed = true;
    }
  }

  private playSound(): void {
    const pool = this.pool;
    if (this.disposed || pool === undefined || this.soundId <= 0) return;
    try {
      const params: media.PlayParameters = { loop: 0, leftVolume: 0.55, rightVolume: 0.55, priority: 0 };
      pool.play(this.soundId, params).catch((): void => {});
    } catch (_error) { /* 音效不可用时不影响翻页。 */ }
  }

  private async releaseAfter(previous: Promise<void>, loading: Promise<void> | undefined): Promise<void> {
    await previous;
    await loading;
    const pool = this.pool;
    const closeResource = this.closeResource;
    this.pool = undefined;
    this.closeResource = undefined;
    if (pool !== undefined) {
      try {
        pool.off('loadComplete');
        pool.off('error');
        await pool.release();
      } catch (_error) { /* 已失效的音频服务继续释放文件句柄。 */ }
    }
    if (closeResource !== undefined) {
      try { await closeResource(); } catch (_error) {}
    }
  }
}
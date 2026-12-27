class ComicBitmapJob {
  key: string = '';
  cancelled: () => boolean = (): boolean => true;
  run: () => Promise<void> = async (): Promise<void> => {};
}

/** 连续滚动漫画图片的统一解码闸门：最多两路并发，离屏或过期的任务不再占用解码器。 */
export class ComicBitmapQueue {
  private static readonly MAX_ACTIVE: number = 2;
  private static jobs: ComicBitmapJob[] = [];
  private static activeCount: number = 0;

  static pending(): number { return ComicBitmapQueue.jobs.length; }

  static active(): number { return ComicBitmapQueue.activeCount; }

  static schedule(key: string, run: () => Promise<void>, cancelled: () => boolean): void {
    ComicBitmapQueue.remove(key);
    const job = new ComicBitmapJob();
    job.key = key;
    job.run = run;
    job.cancelled = cancelled;
    ComicBitmapQueue.jobs.push(job);
    ComicBitmapQueue.pump();
  }

  static cancel(key: string): void {
    ComicBitmapQueue.remove(key);
  }

  private static remove(key: string): void {
    ComicBitmapQueue.jobs = ComicBitmapQueue.jobs.filter((job: ComicBitmapJob): boolean => job.key !== key);
  }

  private static pump(): void {
    for (let index = ComicBitmapQueue.jobs.length - 1; index >= 0; index--) {
      if (ComicBitmapQueue.jobs[index].cancelled()) ComicBitmapQueue.jobs.splice(index, 1);
    }
    while (ComicBitmapQueue.activeCount < ComicBitmapQueue.MAX_ACTIVE && ComicBitmapQueue.jobs.length > 0) {
      const job = ComicBitmapQueue.jobs.shift();
      if (job === undefined) return;
      if (job.cancelled()) continue;
      ComicBitmapQueue.activeCount++;
      ComicBitmapQueue.execute(job);
    }
  }

  private static async execute(job: ComicBitmapJob): Promise<void> {
    try {
      if (!job.cancelled()) await job.run();
    } catch (_error) {
      // 解码失败由组件回退到 Image(uri) 处理。
    } finally {
      ComicBitmapQueue.activeCount = Math.max(0, ComicBitmapQueue.activeCount - 1);
      ComicBitmapQueue.pump();
    }
  }
}
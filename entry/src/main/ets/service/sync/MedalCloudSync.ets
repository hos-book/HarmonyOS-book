import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { MedalSnapshot } from '../../model/Medal';
import { LibraryCloudSync } from './LibraryCloudSync';
import { LibrarySyncFiles } from './LibrarySyncFiles';

const MEDAL_PREFIX: string = 'medals_v1_';

/** 每次安装只写自己的账号成果文件，其他安装只读。 */
export class MedalCloudSync {
  private context: common.Context;
  private current: () => boolean;
  private snapshot: () => MedalSnapshot;
  private merge: (saved: MedalSnapshot[]) => Promise<void>;
  private files: LibrarySyncFiles = new LibrarySyncFiles();
  private output: LibrarySyncFiles = new LibrarySyncFiles();
  private cloud: LibraryCloudSync;
  private timer: number = -1;
  private writes: Promise<void> = Promise.resolve();

  constructor(context: common.Context, current: () => boolean, snapshot: () => MedalSnapshot,
    merge: (saved: MedalSnapshot[]) => Promise<void>) {
    this.context = context;
    this.current = current;
    this.snapshot = snapshot;
    this.merge = merge;
    this.cloud = new LibraryCloudSync(current, (): void => {});
  }

  private check = (): void => {
    if (!this.current()) throw new Error('Medal account changed');
  };

  refresh(): void {
    this.receive().catch((error: BusinessError): void => {
      console.warn(`[MedalSync] receive failed: ${error.code ?? error.name}`);
    });
  }

  private async receive(): Promise<void> {
    await this.cloud.request(120000);
    this.check();
    const directory = this.context.cloudFileDir;
    const incoming: MedalSnapshot[] = [];
    const ownFile = `${MEDAL_PREFIX}${this.snapshot().medalWriter}.json`;
    for (const name of await fileIo.listFile(directory)) {
      if (name === ownFile || !name.startsWith(MEDAL_PREFIX) || !name.endsWith('.json')) continue;
      this.check();
      const raw = await this.files.readCloud(`${directory}/${name}`, this.check);
      const saved: MedalSnapshot = JSON.parse(raw);
      incoming.push(saved);
    }
    this.check();
    if (incoming.length > 0) await this.merge(incoming);
  }

  schedule(immediate: boolean): void {
    if (immediate) {
      this.publish();
    } else if (this.timer < 0) {
      this.timer = setTimeout((): void => { this.publish(); }, 60000);
    }
  }

  private publish(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    this.writes = this.writes.then(async (): Promise<void> => {
      this.check();
      const saved = this.snapshot();
      if (saved.earnedSeconds === 0 && saved.awards.length === 0) return;
      const directory = this.context.cloudFileDir;
      const name = `${MEDAL_PREFIX}${saved.medalWriter}.json`;
      const path = `${directory}/${name}`;
      // 固定文件名指向云端占位文件时，先下载到本机再覆盖写入。
      if ((await fileIo.listFile(directory)).includes(name)) {
        const stat = await fileIo.stat(path);
        await this.output.cacheCloudFile(path, stat.location, this.check);
      }
      saved.medalWriter = '';
      saved.statsBaseline = 0;
      await LibrarySyncFiles.write(path, JSON.stringify(saved), true, this.check);
      await this.cloud.request();
    }).catch((error: BusinessError): void => {
      console.warn(`[MedalSync] publish failed: ${error.code ?? error.name}`);
    });
  }

  async flush(): Promise<void> {
    if (this.timer >= 0) this.publish();
    await this.writes;
  }

  close(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    this.files.cancel();
    this.output.cancel();
    this.cloud.close();
  }
}

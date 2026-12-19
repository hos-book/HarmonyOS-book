import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { GeneralSettings } from '../model/GeneralSettings';

/** 阅读页实例内，按实际展示的章节和末页给出短提示。 */
export class JianjianReadingCare {
  private chapter: number = -1;
  private finished: boolean = false;

  message(chapter: number, lastPage: boolean): Resource | undefined {
    const opening = this.chapter < 0;
    const changed = this.chapter !== chapter;
    this.chapter = chapter;
    const librarian = GeneralSettings.current.jianjianLibrarian;
    if (opening) return librarian ? $r('app.string.jianjian_start_lib') : $r('app.string.jianjian_start_cat');
    if (lastPage && !this.finished) {
      this.finished = true;
      return librarian ? $r('app.string.jianjian_end_lib') : $r('app.string.jianjian_end_cat');
    }
    if (changed) return librarian ? $r('app.string.jianjian_chapter_lib') : $r('app.string.jianjian_chapter_cat');
    return undefined;
  }
}

/** On-device scheduling only; never wakes the app, sends requests or pauses playback. */
export class JianjianCareService {
  private static busy: boolean = false;
  private static claimed: string = '';

  static nightKey(now: Date): string {
    const hour = now.getHours();
    if (hour >= 5 && hour < 23) return '';
    const night = new Date(now.getTime());
    if (hour < 5) night.setDate(night.getDate() - 1);
    return `${night.getFullYear()}-${night.getMonth() + 1}-${night.getDate()}`;
  }

  static async claim(context: common.Context, now: Date, eligible: () => boolean): Promise<boolean> {
    const key = JianjianCareService.nightKey(now);
    if (!key || !eligible() || JianjianCareService.busy || JianjianCareService.claimed === key) return false;
    JianjianCareService.busy = true;
    try {
      const store = await preferences.getPreferences(context, { name: 'jianjian_care_v1' });
      if (!eligible() || store.getSync('last_night', '') === key) return false;
      await store.put('last_night', key);
      await store.flush();
      JianjianCareService.claimed = key;
      return eligible();
    } catch (_error) { return false; }
    finally { JianjianCareService.busy = false; }
  }
}

import { RankingBoard, RankingPlatform } from '../../model/Ranking';
import { PreferenceService } from '../PreferenceService';
import { RankingService } from './RankingService';
import { RankingPlugin } from './RankingPlugin';
import { ReadingPluginService } from '../ReadingPluginService';
import { HomeSourceService } from '../rulesource/HomeSourceService';

export class RankingCategorySetting {
  id: string;
  name: ResourceStr;
  enabled: boolean;
  constructor(platform: RankingPlatform, enabled: boolean = true) {
    this.id = platform.id;
    this.name = platform.name;
    this.enabled = enabled;
  }
}

/** 按作品类型保存分区顺序及显示开关。 */
export class RankingPreferences {
  private static listeners: Set<(installed?: boolean) => void> = new Set();

  static async load(dir: string, aggregate?: boolean): Promise<RankingCategorySetting[]> {
    if (aggregate !== true) await RankingPlugin.open(dir);
    const raw = await PreferenceService.getRankingCategories();
    const plugin = ReadingPluginService.instance.sourceRankings;
    const useSources = aggregate ?? (plugin.active && (!RankingPlugin.active ||
      await PreferenceService.getHomeSourceUrl() === HomeSourceService.SOURCE_RANKINGS_URL));
    const platforms: RankingPlatform[] = [];
    if (useSources && plugin.active) {
      const available = RankingService.platforms().slice(1);
      for (const id of plugin.pack?.channels ?? []) {
        const channel = available.find((item: RankingPlatform): boolean => item.id === id);
        if (channel) platforms.push(channel);
      }
    } else {
      platforms.push(...(RankingPlugin.platforms() ?? []));
    }
    const result: RankingCategorySetting[] = [];
    for (const token of raw.split(',')) {
      const id = token.replace(/^!/, '');
      const platform = platforms.find((p: RankingPlatform): boolean => p.id === id);
      if (platform && !result.some((p: RankingCategorySetting): boolean => p.id === id)) {
        result.push(new RankingCategorySetting(platform, !token.startsWith('!')));
      }
    }
    for (const platform of platforms) {
      if (!result.some((p: RankingCategorySetting): boolean => p.id === platform.id)) {
        result.push(new RankingCategorySetting(platform));
      }
    }
    return result;
  }

  static async save(items: RankingCategorySetting[]): Promise<void> {
    await PreferenceService.setRankingCategories(items.map((p: RankingCategorySetting): string =>
      `${p.enabled ? '' : '!'}${p.id}`).join(','));
    RankingPreferences.listeners.forEach((listener: () => void): void => listener());
  }
  static subscribe(listener: (installed?: boolean) => void): void { RankingPreferences.listeners.add(listener); }
  static async setPluginActive(active: boolean): Promise<void> {
    await RankingPlugin.setActive(active);
    RankingPreferences.listeners.forEach((listener: (installed?: boolean) => void): void => listener(true));
  }

  static async changePlugin(dir: string, raw?: string): Promise<void> {
    if (raw === undefined) await RankingPlugin.remove(dir);
    else await RankingPlugin.install(dir, raw);
    RankingPreferences.listeners.forEach((listener: (installed?: boolean) => void): void => listener(true));
  }
  static async loadBoardOrder(): Promise<string[]> {
    return (await PreferenceService.getRankingBoardOrder()).split(',').filter((id: string): boolean => id.length > 0);
  }

  static orderBoards(boards: RankingBoard[], order: string[]): RankingBoard[] {
    const result: RankingBoard[] = [];
    const seen: Set<string> = new Set();
    for (const id of order) {
      const board = boards.find((item: RankingBoard): boolean => item.id === id);
      if (board && !seen.has(id)) { result.push(board); seen.add(id); }
    }
    for (const board of boards) {
      if (!seen.has(board.id)) { result.push(board); seen.add(board.id); }
    }
    return result;
  }

  static async saveBoardOrder(order: string[]): Promise<void> {
    await PreferenceService.setRankingBoardOrder(order.join(','));
    RankingPreferences.listeners.forEach((listener: () => void): void => listener());
  }
  static unsubscribe(listener: () => void): void { RankingPreferences.listeners.delete(listener); }
}

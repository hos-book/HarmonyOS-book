import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { RankingBoard, RankingBook, RankingPlatform } from '../../model/Ranking';
import { HttpClient } from '../http/HttpClient';
import { LightSourceSandbox } from '../rulesource/light/LightSourceSandbox';

class NetworkRankingPlatform {
  id: string = '';
  name: string = '';
  charset: string = '';
  headers: Record<string, string> = {};
}

class NetworkRankingBoard {
  id: string = '';
  platform: string = '';
  title: string = '';
  url: string = '';
}

class NetworkRankingConfig {
  platforms: NetworkRankingPlatform[] = [];
  boards: NetworkRankingBoard[] = [];
  script: string[] = [];
}

class ScriptResult {
  value: string = '';
}

class NetworkRankingBook extends RankingBook {
  detailUrl?: string;
}

export class NetworkRankingService {
  private static config: NetworkRankingConfig = new NetworkRankingConfig();

  static async platforms(context: common.Context): Promise<RankingPlatform[]> {
    if (NetworkRankingService.config.platforms.length === 0) {
      const bytes = await context.resourceManager.getRawFileContent('network_rankings.json');
      const config: NetworkRankingConfig = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes));
      NetworkRankingService.config = config;
    }
    return NetworkRankingService.config.platforms.map((p: NetworkRankingPlatform): RankingPlatform =>
      new RankingPlatform(p.id, p.name));
  }

  private static async detail(script: string, platform: NetworkRankingPlatform, url: string,
    book: RankingBook): Promise<void> {
    const response = await HttpClient.request(url, {
      headers: platform.headers, charset: platform.charset, timeout: 10000
    });
    if (response.statusCode !== 200) return;
    const args = [book.id, response.body, response.url ?? url].map((s: string): string => JSON.stringify(s)).join(',');
    const code = script + '\nJSON.stringify(RankingParser.detail(' + args + '))';
    const result: ScriptResult = JSON.parse(await LightSourceSandbox.evaluateNative(code, url, 2000));
    const row: RankingBook = JSON.parse(result.value);
    if (row.author) book.author = row.author;
    if (row.intro) book.intro = row.intro;
    if (row.coverUrl) book.coverUrl = row.coverUrl;
  }

  private static async parse(script: string, rule: NetworkRankingBoard, platform: NetworkRankingPlatform,
    body: string): Promise<RankingBook[]> {
    const args = [rule.platform, rule.id, body].map((s: string): string => JSON.stringify(s)).join(',');
    const code = script + '\nJSON.stringify(RankingParser.parse(' + args + ').slice(0,99))';
    const result: ScriptResult = JSON.parse(await LightSourceSandbox.evaluateNative(code, rule.url, 2000));
    const rows: NetworkRankingBook[] = JSON.parse(result.value);
    return rows.map((row: NetworkRankingBook): RankingBook => {
      const book = new RankingBook();
      book.id = row.id;
      book.title = row.title;
      book.author = row.author ?? '';
      book.narrator = row.narrator ?? '';
      book.intro = row.intro ?? '';
      book.coverUrl = row.coverUrl ?? '';
      book.rating = row.rating ?? 0;
      book.contentType = row.contentType ?? 'text';
      book.rank = row.rank;
      const url = row.detailUrl;
      if (url) {
        book.loadDetails = (): void => {
          book.loadDetails = undefined;
          NetworkRankingService.detail(script, platform, url, book).catch((): void => {});
        };
      }
      return book;
    });
  }

  static async load(channel: string, boardId: string, current: () => boolean,
    publish: (boards: RankingBoard[]) => void): Promise<void> {
    const config = NetworkRankingService.config;
    const script = config.script.join('\n');
    const groups = new Map<string, NetworkRankingBoard[]>();
    for (const rule of config.boards) {
      if (channel && rule.platform !== channel || boardId && boardId !== rule.id) continue;
      const group = groups.get(rule.url) ?? [];
      group.push(rule);
      groups.set(rule.url, group);
    }
    const queue = Array.from(groups.values());
    const worker = async (): Promise<void> => {
      while (current() && queue.length > 0) {
        const group = queue.shift();
        if (!group) return;
        const platform = config.platforms.find((p: NetworkRankingPlatform): boolean => p.id === group[0].platform);
        if (!platform) continue;
        try {
          const response = await HttpClient.request(group[0].url, {
            headers: platform.headers, charset: platform.charset, timeout: 12000
          });
          if (response.statusCode !== 200) continue;
          const batch: RankingBoard[] = [];
          for (const rule of group) {
            if (!current()) return;
            const board = new RankingBoard(rule.id, platform.id, platform.name, rule.title);
            board.books = await NetworkRankingService.parse(script, rule, platform, response.body);
            board.fetchedAt = Date.now();
            if (board.books.length > 0) batch.push(board);
          }
          if (current() && batch.length > 0) publish(batch);
        } catch (_error) {
          // 各榜单独立加载。
        }
      }
    };
    await Promise.all([worker(), worker(), worker(), worker(), worker(), worker()]);
  }

  /** 按配置顺序列出已启用平台的全部榜单槽位；先占位再就地填充，避免分批到达时列表重排。 */
  static catalog(enabled: RankingPlatform[]): RankingBoard[] {
    const result: RankingBoard[] = [];
    const config = NetworkRankingService.config;
    if (config.platforms.length === 0) return result;
    for (const rule of config.boards) {
      const platform = config.platforms.find((p: NetworkRankingPlatform): boolean => p.id === rule.platform);
      if (!platform) continue;
      if (!enabled.some((p: RankingPlatform): boolean => p.id === platform.id)) continue;
      result.push(new RankingBoard(rule.id, platform.id, platform.name, rule.title));
    }
    return result;
  }

  static ordered(boards: RankingBoard[], enabled: RankingPlatform[]): RankingBoard[] {
    const result: RankingBoard[] = [];
    for (const rule of NetworkRankingService.config.boards) {
      const board = boards.find((b: RankingBoard): boolean => b.id === rule.id);
      if (board && enabled.some((p: RankingPlatform): boolean => p.id === board.platformId)) result.push(board);
    }
    return result;
  }
}

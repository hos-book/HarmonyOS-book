import { fileIo } from '@kit.CoreFileKit';
import { RankingBoard, RankingBook, RankingPlatform } from '../../model/Ranking';
import { HttpClient } from '../http/HttpClient';
import { PreferenceService } from '../PreferenceService';
import { LightSourceSandbox } from '../rulesource/light/LightSourceSandbox';

export const RANKING_PLUGIN: string = 'network-rankings';

class PluginPlatform {
  id: string = '';
  name: string = '';
  charset: string = '';
  headers: Record<string, string> = {};
}

class PluginBoard {
  id: string = '';
  platform: string = '';
  title: string = '';
  url: string = '';
}

class PluginDocument {
  format: number = 0;
  id: string = '';
  version: number = 0;
  abi: string = '';
  name: string = '';
  platforms: PluginPlatform[] = [];
  boards: PluginBoard[] = [];
  script: string[] = [];
}

class ScriptResult {
  value: string = '';
}

class PluginBook extends RankingBook {
  detailUrl?: string;
}

export class RankingPlugin {
  private static document?: PluginDocument;
  static active: boolean = false;

  static async open(dir: string): Promise<void> {
    const path = dir + '/network-rankings.jtplugin';
    if (RankingPlugin.document === undefined && await fileIo.access(path)) {
      RankingPlugin.active = await PreferenceService.getRankingPluginActive();
      RankingPlugin.document = JSON.parse(await fileIo.readText(path));
    }
  }

  static async install(dir: string, raw: string): Promise<void> {
    const doc: PluginDocument = JSON.parse(raw);
    if (doc.id !== RANKING_PLUGIN || doc.format !== 1 || doc.abi !== 'rankings-v1' ||
      !doc.platforms?.length || !doc.boards?.length || !doc.script?.length) {
      throw new Error('plugin_package');
    }
    const dest = await fileIo.open(dir + '/network-rankings.jtplugin',
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      await fileIo.write(dest.fd, raw);
    } finally {
      await fileIo.close(dest);
    }
    RankingPlugin.document = doc;
    await RankingPlugin.setActive(true);
  }

  static async setActive(active: boolean): Promise<void> {
    await PreferenceService.setRankingPluginActive(active);
    RankingPlugin.active = active;
  }

  static async remove(dir: string): Promise<void> {
    await fileIo.unlink(dir + '/network-rankings.jtplugin');
    RankingPlugin.document = undefined;
    RankingPlugin.active = false;
  }

  static version(): number {
    return RankingPlugin.document?.version ?? 0;
  }

  static platforms(): RankingPlatform[] | undefined {
    if (!RankingPlugin.active) return undefined;
    return RankingPlugin.document?.platforms.map((p: PluginPlatform): RankingPlatform =>
      new RankingPlatform(p.id, p.name));
  }

  private static async detail(script: string, platform: PluginPlatform, url: string, book: RankingBook): Promise<void> {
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

  private static async parse(script: string, rule: PluginBoard, platform: PluginPlatform,
    body: string): Promise<RankingBook[]> {
    const args = [rule.platform, rule.id, body].map((s: string): string => JSON.stringify(s)).join(',');
    const code = script + '\nJSON.stringify(RankingParser.parse(' + args + ').slice(0,99))';
    const result: ScriptResult = JSON.parse(await LightSourceSandbox.evaluateNative(code, rule.url, 2000));
    const rows: PluginBook[] = JSON.parse(result.value);
    return rows.map((row: PluginBook): RankingBook => {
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
          RankingPlugin.detail(script, platform, url, book).catch((): void => {});
        };
      }
      return book;
    });
  }

  static async load(channel: string, boardId: string, current: () => boolean,
    publish: (boards: RankingBoard[]) => void): Promise<void> {
    const doc = RankingPlugin.document;
    if (!RankingPlugin.active || !doc) return;
    const script = doc.script.join('\n');
    const groups = new Map<string, PluginBoard[]>();
    for (const rule of doc.boards) {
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
        const platform = doc.platforms.find((p: PluginPlatform): boolean => p.id === group[0].platform);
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
            board.books = await RankingPlugin.parse(script, rule, platform, response.body);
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

  static ordered(boards: RankingBoard[], enabled: RankingPlatform[]): RankingBoard[] {
    const result: RankingBoard[] = [];
    for (const rule of RankingPlugin.document?.boards ?? []) {
      const board = boards.find((b: RankingBoard): boolean => b.id === rule.id);
      if (board && enabled.some((p: RankingPlatform): boolean => p.id === board.platformId)) result.push(board);
    }
    return result;
  }
}

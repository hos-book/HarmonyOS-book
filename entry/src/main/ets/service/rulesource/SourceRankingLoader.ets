import { HomeBlockSection, SearchResult } from '../../model/BookSource';
import { LocalRuleSource, LocalSourceSummary } from '../../model/LocalRuleSource';
import { SourceDataService } from '../SourceDataService';
import { BookSourceService } from '../BookSourceService';
import { ReadingPluginService } from '../ReadingPluginService';
import { HomeSourceCategory, HomeSourceService } from './HomeSourceService';

const SOURCE_RANK_LIMIT: number = 20;

class SourceRankingCursor {
  url: string;
  page: number;

  constructor(url: string, page: number = 1) {
    this.url = url;
    this.page = page;
  }
}

export function sourceBookKey(book: SearchResult): string {
  return JSON.stringify([book.sourceUrl, book.bookUrl]);
}

export function interleave<T>(lanes: T[][]): T[] {
  const items: T[] = [];
  let active = lanes.filter((lane: T[]): boolean => lane.length > 0);
  for (let index = 0; active.length > 0; index++) {
    const next: T[][] = [];
    for (const lane of active) {
      items.push(lane[index]);
      if (index + 1 < lane.length) next.push(lane);
    }
    active = next;
  }
  return items;
}

export class SourceRankingLoader {
  private cursors: Map<string, SourceRankingCursor> = new Map<string, SourceRankingCursor>();

  async load(onBatch: (blocks: HomeBlockSection[]) => void, current: () => boolean,
    nextBatch: boolean = false, channel: string = '', targets?: HomeBlockSection[]): Promise<void> {
    if (!nextBatch) this.cursors.clear();
    const plugin = ReadingPluginService.instance.sourceRankings;
    if (!plugin.active) return;
    const channels: string[] = plugin.pack?.channels ?? [];
    const sources = await HomeSourceService.getSources();
    const ordered = interleave<LocalSourceSummary>(channels.map((id: string): LocalSourceSummary[] =>
      sources.filter((source: LocalSourceSummary): boolean => {
        const kind = source.isComic() ? 'comic' : source.isAudio() ? 'audio' : 'text';
        return kind === id && (!channel || channel === kind) &&
          (targets === undefined || targets.some((block: HomeBlockSection): boolean => block.sourceUrl === source.bookSourceUrl));
      })));
    // 三个书源并行推进，分类完成时发布当前内容。
    const slots: HomeBlockSection[][] = ordered.map((_source: LocalSourceSummary): HomeBlockSection[] => []);
    let cursor = 0;
    const publish = (): void => {
      if (current()) onBatch(interleave<HomeBlockSection>(slots));
    };
    const worker = async (): Promise<void> => {
      while (cursor < ordered.length && current()) {
        const index = cursor++;
        const source = await SourceDataService.getSourceByUrl(ordered[index].bookSourceUrl);
        if (!(source instanceof LocalRuleSource) || !current()) continue;
        await this.loadSource(source, (blocks: HomeBlockSection[]): void => {
          slots[index] = blocks;
          publish();
        }, current, targets);
      }
    };
    await Promise.all([worker(), worker(), worker()]);
  }

  private async loadSource(source: LocalRuleSource,
    onUpdate: (blocks: HomeBlockSection[]) => void, current: () => boolean,
    targets?: HomeBlockSection[]): Promise<void> {
    try {
      const categories = targets === undefined ?
        (await HomeSourceService.getCategories(source)).filter((category: HomeSourceCategory): boolean =>
          HomeSourceService.isSupportedChannel(category.group)) :
        targets.filter((block: HomeBlockSection): boolean => block.sourceUrl === source.bookSourceUrl)
          .map((block: HomeBlockSection): HomeSourceCategory => new HomeSourceCategory(block.title, block.moreUrl));
      const update = (blocks: HomeBlockSection[]): void => {
        SourceRankingLoader.setContentType(source, blocks);
        onUpdate(blocks);
      };
      await HomeSourceService.getHomeBlocks(source, categories, update,
        (item: LocalRuleSource, url: string): Promise<SearchResult[]> => this.loadRankBooks(item, url, current));
    } catch (_error) {
      // 其余书源继续加载。
    }
  }

  private static setContentType(source: LocalRuleSource, blocks: HomeBlockSection[]): void {
    for (const block of blocks) {
      for (const book of block.books) {
        if (book.contentType === undefined) book.contentType = source.isComic() ? 'comic' : source.isAudio() ? 'audio' : 'text';
      }
    }
  }

  private async loadRankBooks(source: LocalRuleSource, url: string,
    current: () => boolean): Promise<SearchResult[]> {
    const books: SearchResult[] = [];
    const seen = new Set<string>();
    const cursorKey = JSON.stringify([source.bookSourceUrl, url]);
    const cursor = this.cursors.get(cursorKey);
    const page = cursor?.page ?? 1;
    const next = cursor?.url ?? url;
    const result = await BookSourceService.getExploreBooksByUrl(source, next, page, SOURCE_RANK_LIMIT);
    if (!current()) return books;
    for (const book of result.books) {
      const key = sourceBookKey(book);
      if (seen.has(key)) continue;
      seen.add(key);
      books.push(book);
      if (books.length === SOURCE_RANK_LIMIT) break;
    }
    this.cursors.set(cursorKey, new SourceRankingCursor(result.nextUrl || url,
      result.nextUrl ? result.nextPage ?? page + 1 : 1));
    if (books.length === 0 && page > 1) return this.loadRankBooks(source, url, current);
    return books;
  }
}

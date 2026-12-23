import { util } from '@kit.ArkTS';
import { Book } from '../model/Book';
import { SearchResult } from '../model/BookSource';
import { LocalSourceSummary } from '../model/LocalRuleSource';
import { SourceDataService } from './SourceDataService';
import { BookSourceService } from './BookSourceService';
import { BookMatchService } from './ranking/BookMatchService';
import { SearchCache } from '../utils/SearchCache';

class QingyeSourceInfo {
  id: string = '';
  name: string = '';
  group: string = '';
  mediaType: string = '';
  canSearch: boolean = false;
  canExplore: boolean = false;
  inDiscover: boolean = false;
}

class QingyeSourceItem {
  id: string = '';
  name: string = '';
  author: string = '';
  intro: string = '';
  kind: string = '';
  mediaType: string = '';
  coverUrl: string = '';
  sourceId: string = '';
  sourceName: string = '';
  latestChapterTitle: string = '';
  wordCount?: string;
}

class QingyeSourcePage {
  items: QingyeSourceItem[] = [];
  notice: string = '';
  finished: boolean = true;
}

class QingyeSourceSearchOptions {
  sourceIds?: string[];
  page?: number;
  limit?: number;
  timeoutMs?: number;
}

class QingyeSearchRoute {
  keyword: string;
  constructor(keyword: string) { this.keyword = keyword; }
}

export class QingyeSourceHost {
  private ids: Map<string, string> = new Map();
  private books: Map<string, Book> = new Map();

  private sourceId(address: string): string {
    const current = this.ids.get(address);
    if (current) return current;
    const id = util.generateRandomUUID();
    this.ids.set(address, id);
    return id;
  }

  private async list(): Promise<QingyeSourceInfo[]> {
    return (await SourceDataService.getSources()).filter(source => source.enabled).map((source: LocalSourceSummary): QingyeSourceInfo => {
      const item = new QingyeSourceInfo();
      item.id = this.sourceId(source.bookSourceUrl);
      item.name = source.bookSourceName; item.group = source.bookSourceGroup;
      item.mediaType = source.isAudio() ? 'audio' : source.isComic() ? 'comic' : 'novel';
      item.canSearch = source.searchable; item.canExplore = source.discoverable; item.inDiscover = source.discoverable;
      return item;
    });
  }

  private item(result: SearchResult, source: LocalSourceSummary): QingyeSourceItem {
    const media = result.contentType ?? (source.isAudio() ? 'audio' : source.isComic() ? 'comic' : 'text');
    const book = BookMatchService.toBook(result, media);
    const id = util.generateRandomUUID();
    this.books.set(id, book);
    const item = new QingyeSourceItem();
    item.id = id; item.name = result.name; item.author = result.author; item.intro = result.intro; item.kind = result.kind;
    item.mediaType = media === 'text' ? 'novel' : media; item.sourceId = this.sourceId(source.bookSourceUrl);
    item.sourceName = result.sourceName; item.latestChapterTitle = result.lastChapter; item.wordCount = result.wordCount;
    return item;
  }

  private async search(args: Object[]): Promise<string> {
    let keyword = String(args[0]);
    let options = new QingyeSourceSearchOptions();
    if (typeof args[1] === 'string') {
      options.sourceIds = [keyword];
      keyword = String(args[1]);
      options.page = Number(args[2] ?? 1);
    } else if (typeof args[1] === 'number') options.page = Number(args[1]);
    else if (args[1]) options = JSON.parse(JSON.stringify(args[1]));
    const sources = (await SourceDataService.getSources()).filter(source => source.searchable &&
      (!options.sourceIds || options.sourceIds.includes(this.sourceId(source.bookSourceUrl))));
    const page = new QingyeSourcePage();
    const limit = Math.max(1, Math.min(200, options.limit ?? 60));
    for (let index = 0; index < sources.length && page.items.length < limit; index += 6) {
      const batch = await Promise.all(sources.slice(index, index + 6).map(async (source: LocalSourceSummary): Promise<QingyeSourceItem[]> => {
        try {
          const results = await BookSourceService.searchBooks(source, keyword, options.page ?? 1);
          return results.map((result: SearchResult): QingyeSourceItem => this.item(result, source));
        } catch (_error) { return []; }
      }));
      for (const items of batch) page.items.push(...items.slice(0, limit - page.items.length));
    }
    return JSON.stringify(page);
  }

  async invoke(navStack: NavPathStack, name: string, args: Object[]): Promise<string> {
    if (name === 'source.list') return JSON.stringify(await this.list());
    if (name === 'source.search') return this.search(args);
    if (name === 'source.openBook') {
      const book = this.books.get(String(args[0]));
      if (!book) return 'false';
      SearchCache.put(book);
      navStack.pushPathByName('detail', book.id);
      return 'true';
    }
    if (name === 'source.openSearch') {
      const keyword = String(args[0]).trim().replace(/\s+/g, ' ');
      if (keyword.length < 1 || keyword.length > 100) throw new Error('plugin_search');
      navStack.pop();
      navStack.pushPathByName('search', new QingyeSearchRoute(keyword));
      return 'true';
    }
    throw new Error('plugin_method: ' + name);
  }
}

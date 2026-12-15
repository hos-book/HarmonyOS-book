import { HomeBlockSection, SearchResult } from '../../model/BookSource';
import { RankingBoard, RankingBook, RankingPlatform } from '../../model/Ranking';
import { interleave, sourceBookKey } from '../rulesource/SourceRankingLoader';

class RankingGroup {
  board: RankingBoard;
  sources: Map<string, SearchResult[]> = new Map();

  constructor(id: string, channel: RankingPlatform, title: string) {
    this.board = new RankingBoard(id, channel.id, channel.name, title);
  }

  // 同一分类中各源轮流出书，保留各自的发现顺序。
  build(previous?: RankingBoard): RankingBoard {
    const selected: SearchResult[] = [];
    const seen = new Set<string>();
    for (const item of interleave<SearchResult>(Array.from(this.sources.values()))) {
      const id = sourceBookKey(item);
      const key = JSON.stringify([item.name.trim(), item.author.trim()]);
      if (seen.has(id) || seen.has(key)) continue;
      seen.add(id);
      seen.add(key);
      selected.push(item);
      if (selected.length === 99) break;
    }
    if (previous && previous.books.length === selected.length &&
      selected.every((item: SearchResult, index: number): boolean => previous.books[index].result === item)) {
      return previous;
    }
    const books: RankingBook[] = [];
    for (const item of selected) {
      const book = new RankingBook();
      book.id = sourceBookKey(item);
      book.result = item;
      book.title = item.name;
      book.author = item.author;
      book.contentType = item.contentType ?? 'text';
      book.intro = item.intro;
      book.coverUrl = item.coverUrl;
      book.rating = item.rating ?? 0;
      book.rank = books.length + 1;
      books.push(book);
    }
    this.board.books = books;
    this.board.fetchedAt = Date.now();
    return this.board;
  }
}

export class RankingService {
  static platforms(): RankingPlatform[] {
    return [new RankingPlatform('', $r('app.string.home_recommendations')),
      new RankingPlatform('text', $r('app.string.home_source_kind_text')),
      new RankingPlatform('audio', $r('app.string.home_source_kind_audio')),
      new RankingPlatform('comic', $r('app.string.home_source_kind_comic'))];
  }

  static boards(blocks: HomeBlockSection[], channels: RankingPlatform[], previous: RankingBoard[]): RankingBoard[] {
    const existing = new Map<string, RankingBoard>();
    for (const board of previous) existing.set(board.id, board);
    const groups = new Map<string, RankingGroup>();
    for (const block of blocks) {
      const title = block.title.trim() || block.sourceName;
      const suffix = ':' + encodeURIComponent(title);
      for (const item of block.books) {
        const channel = channels.find((entry: RankingPlatform): boolean => entry.id === item.contentType);
        if (channel === undefined) continue;
        const id = channel.id + suffix;
        let group = groups.get(id);
        if (group === undefined) {
          group = new RankingGroup(id, channel, title);
          groups.set(id, group);
        }
        let items = group.sources.get(item.sourceUrl);
        if (items === undefined) {
          items = [];
          group.sources.set(item.sourceUrl, items);
        }
        items.push(item);
      }
    }
    const boards = Array.from(groups.values()).map((group: RankingGroup): RankingBoard =>
      group.build(existing.get(group.board.id)));
    return interleave<RankingBoard>(channels.map((channel: RankingPlatform): RankingBoard[] =>
      boards.filter((board: RankingBoard): boolean => board.platformId === channel.id)));
  }
}

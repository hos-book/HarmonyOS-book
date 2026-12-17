import { SearchResult } from './BookSource';

/** 保留发现结果，详情沿用原书源与作品地址。 */
@ObservedV2
export class RankingBook {
  id: string = '';
  result?: SearchResult;
  loadDetails?: () => void;
  title: string = '';
  @Trace author: string = '';
  narrator: string = '';
  contentType: 'text' | 'audio' | 'comic' = 'text';
  @Trace coverUrl: string = '';
  @Trace intro: string = '';
  rank: number = 0;
  @Trace rating: number = 0;
}

@ObservedV2
export class RankingBoard {
  id: string;
  platformId: string;
  platformName: ResourceStr;
  title: string;
  @Trace books: RankingBook[] = [];
  @Trace fetchedAt: number = 0;

  constructor(id: string, platformId: string, platformName: ResourceStr, title: string) {
    this.id = id;
    this.platformId = platformId;
    this.platformName = platformName;
    this.title = title;
  }
}

export class RankingPlatform {
  id: string;
  name: ResourceStr;
  constructor(id: string, name: ResourceStr) {
    this.id = id;
    this.name = name;
  }
}

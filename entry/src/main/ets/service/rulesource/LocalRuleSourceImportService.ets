import { LocalRuleSource, LocalRuleSourceImportStats } from '../../model/LocalRuleSource';
import { Chapter } from '../../model/Book';
import { SearchCache } from '../../utils/SearchCache';
import { DataService } from '../DataService';
import { AudioService } from '../AudioService';
import { ChapterCacheService } from '../ChapterCacheService';
import { SourceDataService } from '../SourceDataService';
import { BookSourceService } from '../BookSourceService';
import { LocalRuleSourceRepository } from './LocalRuleSourceRepository';

/** 书源变更后统一更新目录和章节请求。 */
export class LocalRuleSourceImportService {
  static async importSources(sources: LocalRuleSource[]): Promise<number> {
    return (await LocalRuleSourceImportService.importSourcesWithStats(sources)).writtenCount;
  }

  static async importSourcesWithStats(sources: LocalRuleSource[]): Promise<LocalRuleSourceImportStats> {
    if (sources.length === 0) return new LocalRuleSourceImportStats();
    const stats = await LocalRuleSourceRepository.importBatch(sources);
    SourceDataService.invalidateLocalSources();
    // 写入后查询，覆盖先删源再导入的同地址书籍；规范化命中已有书源时使用原存储 URL。
    const imported = await LocalRuleSourceRepository.getUnlockedSourceUrls(stats.affectedUrls);
    await LocalRuleSourceImportService.invalidateCatalogs(imported);
    return stats;
  }

  static async invalidateCatalogs(urls: Set<string>): Promise<void> {
    if (urls.size === 0) return;
    BookSourceService.invalidateAudioTocs(urls);
    const cache = ChapterCacheService.getInstance();
    cache.suspendPreload();
    try {
      const protectedIds = await DataService.historyBookIds();
      const clearAudio = (bookId: string, chapters: Chapter[]): void => {
        cache.clearBook(bookId, chapters);
      };
      AudioService.invalidateSourceRequests(urls);
      SearchCache.invalidateSources(urls, clearAudio, protectedIds);
      await DataService.invalidateSourceCaches(urls, clearAudio);
    } finally {
      cache.resumePreload();
    }
  }
}

import { AppLocale } from '../../utils/AppLocale';
import {
  LocalRuleSource,
  LocalRuleSourceHealth,
  LocalRuleSourceStatus,
  LocalRuleHealthProgress
} from '../../model/LocalRuleSource';
import { BookSourceService } from '../BookSourceService';
import { LocalRuleSourceRepository } from './LocalRuleSourceRepository';
import { LocalRuleBrowserLoginCoordinator } from './LocalRuleBrowserLoginCoordinator';
import { LightSourceRequestPolicy } from './light/LightSourceRequestPolicy';

const BULK_TEST_BATCH_SIZE: number = 6;
const BULK_RECENT_LIMIT: number = 6;

export class LocalRuleSourceBulkTestItem {
  sourceUrl: string = '';
  sourceName: string = '';
  state: string = 'pending';
  stageKey: string = '';
  stageState: string = '';
  detail: string = '';
  message: string = '';

  static copyOf(item: LocalRuleSourceBulkTestItem): LocalRuleSourceBulkTestItem {
    const copy = new LocalRuleSourceBulkTestItem();
    copy.sourceUrl = item.sourceUrl;
    copy.sourceName = item.sourceName;
    copy.state = item.state;
    copy.stageKey = item.stageKey;
    copy.stageState = item.stageState;
    copy.detail = item.detail;
    copy.message = item.message;
    return copy;
  }
}

export class LocalRuleSourceBulkTestProgress {
  total: number = 0;
  completed: number = 0;
  passed: number = 0;
  failed: number = 0;
  testedSource: LocalRuleSource | undefined = undefined;
  testedSources: LocalRuleSource[] = [];
  items: LocalRuleSourceBulkTestItem[] = [];
  recentCompleted: LocalRuleSourceBulkTestItem[] = [];

  static copy(report: LocalRuleSourceBulkTestReport,
    testedSource?: LocalRuleSource): LocalRuleSourceBulkTestProgress {
    const progress = new LocalRuleSourceBulkTestProgress();
    progress.total = report.total;
    progress.completed = report.completed;
    progress.passed = report.passed;
    progress.failed = report.failed;
    progress.testedSource = testedSource;
    progress.items = report.items.map((item: LocalRuleSourceBulkTestItem): LocalRuleSourceBulkTestItem =>
      LocalRuleSourceBulkTestItem.copyOf(item));
    progress.recentCompleted = report.recentCompleted.map((item: LocalRuleSourceBulkTestItem): LocalRuleSourceBulkTestItem =>
      LocalRuleSourceBulkTestItem.copyOf(item));
    return progress;
  }
}

export class LocalRuleSourceBulkTestReport extends LocalRuleSourceBulkTestProgress {
  retained: number = 0;
  cancelled: boolean = false;
  failedSources: LocalRuleSource[] = [];
}

export type LocalRuleSourceBulkTestProgressHandler =
  (progress: LocalRuleSourceBulkTestProgress) => void;

export type LocalRuleSourceBulkStageHandler = (progress: LocalRuleHealthProgress) => void;

export interface LocalRuleSourceBulkTestExecutor {
  test(source: LocalRuleSource, keyword: string, onProgress?: LocalRuleSourceBulkStageHandler): Promise<LocalRuleSourceHealth>;
}

export interface LocalRuleSourceBulkTestStore {
  saveTested(sources: LocalRuleSource[]): Promise<void>;
}

class DefaultLocalRuleSourceBulkTestExecutor implements LocalRuleSourceBulkTestExecutor {
  private mode: string;
  private isCancelled: () => boolean;

  constructor(mode: string, isCancelled: () => boolean) {
    this.mode = mode;
    this.isCancelled = isCancelled;
  }

  async test(source: LocalRuleSource, keyword: string,
    onProgress?: LocalRuleSourceBulkStageHandler): Promise<LocalRuleSourceHealth> {
    if (this.mode === 'both') {
      return this.testSearchAndExploreReading(source, keyword, onProgress);
    }
    if (this.mode === 'exploreReading') {
      return BookSourceService.testLocalSourceExploreReading(source, this.isCancelled, onProgress);
    }
    if (this.mode === 'singleSearch') {
      return BookSourceService.testLocalSource(source, keyword, this.isCancelled, onProgress);
    }
    return BookSourceService.testLocalSourceAvailability(source, keyword, this.isCancelled, onProgress);
  }

  private async testSearchAndExploreReading(source: LocalRuleSource, keyword: string,
    onProgress?: LocalRuleSourceBulkStageHandler): Promise<LocalRuleSourceHealth> {
    const search = await BookSourceService.testLocalSourceSearchOnly(source, keyword, this.isCancelled, onProgress);
    if (this.isCancelled() || search.status !== LocalRuleSourceStatus.READY) return search;
    const reading = await BookSourceService.testLocalSourceExploreReading(source, this.isCancelled, onProgress);
    if (this.isCancelled() || reading.status !== LocalRuleSourceStatus.READY) return reading;
    const health = new LocalRuleSourceHealth();
    health.sourceUrl = source.bookSourceUrl;
    health.checkedAt = search.checkedAt;
    health.responseTimeMs = search.responseTimeMs + reading.responseTimeMs;
    health.status = LocalRuleSourceStatus.READY;
    health.message = `${search.message}；${reading.message}`;
    return health;
  }
}

class DefaultLocalRuleSourceBulkTestStore implements LocalRuleSourceBulkTestStore {
  async saveTested(sources: LocalRuleSource[]): Promise<void> {
    await LocalRuleSourceRepository.updateValidationBatch(sources);
  }
}

class LocalRuleSourceBulkTestOutcome {
  source: LocalRuleSource = new LocalRuleSource();
  ready: boolean = false;
  sourceIndex: number = -1;
  cancelled: boolean = false;
}

export class LocalRuleSourceBulkTester {
  private executor: LocalRuleSourceBulkTestExecutor;
  private store: LocalRuleSourceBulkTestStore;
  private cancelled: boolean = false;
  private running: boolean = false;
  private mode: string = 'search';
  private activeBrowserScopes: Map<number, number> = new Map<number, number>();

  constructor(executor: LocalRuleSourceBulkTestExecutor, store: LocalRuleSourceBulkTestStore) {
    this.executor = executor;
    this.store = store;
  }

  static createDefault(mode: string = 'search'): LocalRuleSourceBulkTester {
    if (mode !== 'search' && mode !== 'singleSearch' && mode !== 'exploreReading' && mode !== 'both') throw new Error(AppLocale.text($r('app.string.localized_local_rule_source_bulk_tester_001')));
    const tester = new LocalRuleSourceBulkTester(
      new DefaultLocalRuleSourceBulkTestExecutor(mode, (): boolean => false),
      new DefaultLocalRuleSourceBulkTestStore());
    tester.mode = mode;
    tester.executor = new DefaultLocalRuleSourceBulkTestExecutor(mode, (): boolean => tester.cancelled);
    return tester;
  }

  cancel(): void {
    this.cancelled = true;
    LightSourceRequestPolicy.notify();
    for (const scopeId of this.activeBrowserScopes.values()) {
      LocalRuleBrowserLoginCoordinator.cancelScope(scopeId, AppLocale.text($r('app.string.localized_book_source_service_024')));
    }
  }

  async run(sources: LocalRuleSource[], keyword: string,
    onProgress?: LocalRuleSourceBulkTestProgressHandler): Promise<LocalRuleSourceBulkTestReport> {
    const cleanKeyword = keyword.trim();
    if (this.mode !== 'exploreReading' && cleanKeyword.length === 0) throw new Error(AppLocale.text($r('app.string.localized_book_source_service_015')));
    if (this.running) throw new Error(AppLocale.text($r('app.string.localized_local_rule_source_bulk_tester_002')));
    this.running = true;
    this.cancelled = false;

    const report = new LocalRuleSourceBulkTestReport();
    report.total = sources.length;
    for (const source of sources) {
      const item = new LocalRuleSourceBulkTestItem();
      item.sourceUrl = source.bookSourceUrl;
      item.sourceName = source.bookSourceName;
      item.state = 'pending';
      report.items.push(item);
    }
    const activeTasks: Promise<LocalRuleSourceBulkTestOutcome>[] = [];
    const activeIndexes: number[] = [];
    const pendingSave: LocalRuleSource[] = [];
    let nextIndex = 0;
    try {
      LocalRuleSourceBulkTester.notifyProgress(report, onProgress);

      while (!this.cancelled && nextIndex < sources.length && activeTasks.length < BULK_TEST_BATCH_SIZE) {
        activeTasks.push(this.startTrackedTest(sources[nextIndex], cleanKeyword, nextIndex, report, onProgress));
        activeIndexes.push(nextIndex);
        nextIndex++;
      }

      while (activeTasks.length > 0) {
        const outcome: LocalRuleSourceBulkTestOutcome =
          await Promise.race<LocalRuleSourceBulkTestOutcome>(activeTasks);
        const activePosition = activeIndexes.indexOf(outcome.sourceIndex);
        if (activePosition >= 0) {
          activeTasks.splice(activePosition, 1);
          activeIndexes.splice(activePosition, 1);
        }
        if (outcome.cancelled) continue;
        report.completed++;
        pendingSave.push(outcome.source);
        if (outcome.ready) {
          report.passed++;
        } else {
          report.failed++;
          report.failedSources.push(outcome.source);
        }
        LocalRuleSourceBulkTester.markFinished(report, outcome.source, outcome.ready);
        LocalRuleSourceBulkTester.notifyProgress(report, onProgress, outcome.source);

        if (!this.cancelled && nextIndex < sources.length) {
          activeTasks.push(this.startTrackedTest(sources[nextIndex], cleanKeyword, nextIndex, report, onProgress));
          activeIndexes.push(nextIndex);
          nextIndex++;
        }
        // 先补齐网络任务，让新请求与本批结果落库重叠执行。
        if (pendingSave.length >= BULK_TEST_BATCH_SIZE) {
          await this.store.saveTested(pendingSave.slice());
          pendingSave.length = 0;
        }
      }

      if (pendingSave.length > 0) await this.store.saveTested(pendingSave);
      report.retained = report.failed;
      report.cancelled = this.cancelled;
      return report;
    } finally {
      this.cancel();
      await Promise.all<LocalRuleSourceBulkTestOutcome>(activeTasks);
      for (const item of report.items) {
        if (item.state === 'running') {
          item.state = 'cancelled';
          item.message = AppLocale.text($r('app.string.source_manage_test_cancelled'));
        }
      }
      this.running = false;
    }
  }

  private startTrackedTest(source: LocalRuleSource, keyword: string, sourceIndex: number,
    report: LocalRuleSourceBulkTestReport,
    onProgress?: LocalRuleSourceBulkTestProgressHandler): Promise<LocalRuleSourceBulkTestOutcome> {
    LocalRuleSourceBulkTester.markRunning(report, source);
    LocalRuleSourceBulkTester.notifyProgress(report, onProgress);
    return this.testOne(source, keyword, sourceIndex, (stage: LocalRuleHealthProgress): void => {
      LocalRuleSourceBulkTester.applyStage(report, source, stage);
      LocalRuleSourceBulkTester.notifyProgress(report, onProgress);
    });
  }

  private static findItem(report: LocalRuleSourceBulkTestReport,
    sourceUrl: string): LocalRuleSourceBulkTestItem | undefined {
    for (const item of report.items) {
      if (item.sourceUrl === sourceUrl) return item;
    }
    return undefined;
  }

  private static markRunning(report: LocalRuleSourceBulkTestReport, source: LocalRuleSource): void {
    const item = LocalRuleSourceBulkTester.findItem(report, source.bookSourceUrl);
    if (item === undefined) return;
    item.state = 'running';
    item.stageKey = '';
    item.stageState = '';
    item.detail = '';
    item.message = '';
  }

  private static applyStage(report: LocalRuleSourceBulkTestReport, source: LocalRuleSource,
    progress: LocalRuleHealthProgress): void {
    const item = LocalRuleSourceBulkTester.findItem(report, source.bookSourceUrl);
    if (item === undefined) return;
    item.state = 'running';
    item.stageKey = progress.key;
    item.stageState = progress.state;
    item.detail = progress.detail;
  }

  private static markFinished(report: LocalRuleSourceBulkTestReport,
    source: LocalRuleSource, ready: boolean): void {
    const item = LocalRuleSourceBulkTester.findItem(report, source.bookSourceUrl);
    if (item === undefined) return;
    item.state = ready ? 'ready' : 'failed';
    item.message = source.validationMessage;
    if (item.stageState.length === 0) item.stageState = ready ? 'done' : 'failed';
    report.recentCompleted.push(LocalRuleSourceBulkTestItem.copyOf(item));
    while (report.recentCompleted.length > BULK_RECENT_LIMIT) report.recentCompleted.shift();
  }

  private async testOne(source: LocalRuleSource,
    keyword: string, sourceIndex: number,
    onProgress?: LocalRuleSourceBulkStageHandler): Promise<LocalRuleSourceBulkTestOutcome> {
    const outcome = new LocalRuleSourceBulkTestOutcome();
    outcome.source = source;
    outcome.sourceIndex = sourceIndex;
    if (!source.canExecute()) {
      source.validationStatus = LocalRuleSourceStatus.UNSUPPORTED;
      if (source.validationMessage.length === 0) {
        source.validationMessage = AppLocale.text($r('app.string.localized_app_backup_service_001'));
      }
      return outcome;
    }

    let browserScope = 0;
    try {
      browserScope = LocalRuleBrowserLoginCoordinator.openScope(source.bookSourceUrl);
      this.activeBrowserScopes.set(sourceIndex, browserScope);
      const health = await this.executor.test(source, keyword, onProgress);
      if (this.cancelled) {
        outcome.cancelled = true;
        return outcome;
      }
      source.validationStatus = health.status;
      source.validationMessage = health.message;
      outcome.ready = health.status === LocalRuleSourceStatus.READY;
    } catch (error) {
      if (this.cancelled) {
        outcome.cancelled = true;
        return outcome;
      }
      source.validationStatus = LocalRuleSourceStatus.FAILED;
      source.validationMessage = error instanceof Error ? error.message : String(error);
    } finally {
      LocalRuleBrowserLoginCoordinator.closeScope(browserScope);
      this.activeBrowserScopes.delete(sourceIndex);
    }
    return outcome;
  }

  private static notifyProgress(report: LocalRuleSourceBulkTestReport,
    onProgress?: LocalRuleSourceBulkTestProgressHandler, testedSource?: LocalRuleSource): void {
    if (onProgress !== undefined) {
      onProgress(LocalRuleSourceBulkTestProgress.copy(report, testedSource));
    }
  }
}

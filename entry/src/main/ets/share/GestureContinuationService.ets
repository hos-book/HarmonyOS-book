import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { taskpool, util } from '@kit.ArkTS';
import { systemShare } from '@kit.ShareKit';
import { continuationTransfer } from 'libhsda_core.so';
import { Book } from '../model/Book';
import { PlayerState } from '../model/PlayerState';
import { TextReadingPosition } from '../model/TextReading';
import { DataService } from '../service/DataService';
import { AudioService } from '../service/AudioService';
import { AVSessionService } from '../service/AVSessionService';
import { PreferenceService, PlayProgress } from '../service/PreferenceService';
import { SourceDataService } from '../service/SourceDataService';
import { TextReadingProgressService } from '../service/text/TextReadingProgressService';
import { TextToSpeechService } from '../service/text/TextToSpeechService';
import { LocalRuleSourceRepository } from '../service/rulesource/LocalRuleSourceRepository';
import { LocalRuleSourceCodec } from '../service/rulesource/LocalRuleSourceCodec';
import { LocalRuleSourceImportParser } from '../service/rulesource/LocalRuleSourceImportParser';
import { LocalRuleSourceImportService } from '../service/rulesource/LocalRuleSourceImportService';
import { SearchCache } from '../utils/SearchCache';
import { GestureShareProvider } from './GestureShareProvider';
import { GestureShareManager } from './GestureShareManager';
import { transferContinuationPackage } from './ContinuationPackageWorker';

export class ContinuationContent {
  version: number = 1;
  sourceRoot: string = '';
  sourceDefinition: string = '';
  book: Book;
  target: string;
  position: TextReadingPosition | null = null;
  playback: PlayProgress | null = null;
  wasPlaying: boolean = false;
  comicMode: number = 0;
  speed: number = 1;

  constructor(book: Book, target: string) { this.book = book; this.target = target; }
}

class ContinuationPackageRequest {
  operation: string;
  path: string;
  root: string;
  data: ContinuationContent | null;

  constructor(operation: string, path: string, root: string, data: ContinuationContent | null = null) {
    this.operation = operation; this.path = path; this.root = root; this.data = data;
  }
}

export class ContinuationDestination {
  target: string;
  bookId: string;
  constructor(target: string, bookId: string) { this.target = target; this.bookId = bookId; }
}

/** Keep content files ready before the system's gesture callback. Capture the live position on grab. */
export class GestureContinuationService implements GestureShareProvider {
  static readonly TYPE: string = 'com.huan.listenbook.jtcontinue';
  private bookId: string = '';
  private path: string = '';
  private ready: boolean = false;
  private visible: boolean = false;
  private sourceDefinition: string = '';
  private root: string = '';
  private capture: (() => ContinuationContent) | null = null;
  private preparing: Promise<void> = Promise.resolve();

  setContent(context: common.Context, book: Book, capture: () => ContinuationContent): void {
    if (!canIUse('SystemCapability.Collaboration.HarmonyShare')) return;
    this.capture = capture;
    if (this.bookId === book.id) return;
    this.dispose();
    this.capture = capture;
    this.bookId = book.id;
    this.root = context.filesDir;
    this.path = `${context.cacheDir}/continuation_${util.generateRandomUUID(true)}.jtcontinue`;
    const path = this.path;
    const data = this.content();
    this.preparing = this.prepare(book, data, path).catch((): void => {
      console.warn('[GestureContinuation] content preparation failed');
    });
  }

  private async prepare(book: Book, data: ContinuationContent, path: string): Promise<void> {
    if (book.sourceUrl) {
      const source = await LocalRuleSourceRepository.getByUrl(book.sourceUrl);
      data.sourceDefinition = source ? LocalRuleSourceCodec.stringify(source) : '';
    }
    await taskpool.execute(transferContinuationPackage,
      JSON.stringify(new ContinuationPackageRequest('prepare', path, data.sourceRoot, data)));
    if (this.path === path) {
      this.sourceDefinition = data.sourceDefinition;
      this.ready = true;
    } else {
      await fileIo.unlink(path);
    }
  }

  setVisible(context: common.Context, visible: boolean): void {
    if (this.visible === visible) return;
    this.visible = visible;
    if (visible) GestureShareManager.getInstance().enable(context, this);
    else GestureShareManager.getInstance().disable(this);
  }

  dispose(): void {
    GestureShareManager.getInstance().disable(this);
    this.visible = false;
    this.ready = false;
    this.bookId = '';
    this.capture = null;
    this.sourceDefinition = '';
    const path = this.path;
    this.path = '';
    if (path) this.preparing.finally((): void => {
      fileIo.unlink(path).catch((): void => {});
    });
  }

  private content(): ContinuationContent {
    const data = this.capture!();
    data.sourceRoot = this.root;
    data.sourceDefinition = this.sourceDefinition;
    return data;
  }

  canShare(): boolean { return this.visible && this.ready && this.capture !== null; }

  getFileShareData(): systemShare.SharedData | undefined {
    if (!this.canShare()) return undefined;
    continuationTransfer(JSON.stringify(new ContinuationPackageRequest('update', this.path, this.root, this.content())));
    return new systemShare.SharedData({ utd: GestureContinuationService.TYPE, uri: fileUri.getUriFromPath(this.path) });
  }

  static async receive(context: common.UIAbilityContext, uri: string,
    state: PlayerState): Promise<ContinuationDestination> {
    const path = `${context.cacheDir}/continuation_receive_${util.generateRandomUUID(true)}.jtcontinue`;
    const input = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const output = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try { await fileIo.copyFile(input.fd, output.fd); }
      finally { await fileIo.close(output); }
      const raw = String(await taskpool.execute(transferContinuationPackage,
        JSON.stringify(new ContinuationPackageRequest('restore', path, context.filesDir))));
      const data: ContinuationContent = JSON.parse(raw);
      const book = data.book;
      if (data.sourceDefinition && !await LocalRuleSourceRepository.getByUrl(book.sourceUrl)) {
        const sources = LocalRuleSourceImportParser.parse(data.sourceDefinition).sources;
        await LocalRuleSourceImportService.importSources(sources);
        SourceDataService.invalidateLocalSources();
      }
      if (book.id.startsWith('import_')) await DataService.addImportedBook(book);
      else await DataService.upsertCachedBook(book);
      SearchCache.put(book);
      if (data.target === 'comicReader') await PreferenceService.setComicReadingMode(data.comicMode, book.id);
      if (data.target === 'player') await GestureContinuationService.restorePlayback(context, data, state);
      if (data.position) await TextReadingProgressService.save(context, data.position);
      return new ContinuationDestination(data.target, book.id);
    } finally {
      await fileIo.close(input);
      await fileIo.unlink(path).catch((): void => {});
    }
  }

  private static async restorePlayback(context: common.UIAbilityContext,
    data: ContinuationContent, state: PlayerState): Promise<void> {
    const book = data.book;
    TextToSpeechService.getInstance().stop(false, true);
    const audio = AudioService.getInstance();
    audio.bind(state, context);
    await audio.stopForClear();
    audio.unfreezePersist();
    if (book.contentType === 'text' && data.position) {
      const speech = TextToSpeechService.getInstance();
      await speech.initialize(context);
      speech.restoreSelection(book, data.position.resourceIndex, data.position.charOffset, false);
      speech.setSpeed(data.speed);
      if (data.wasPlaying) await speech.start(book, data.position.resourceIndex, data.position.charOffset, false);
      return;
    }
    const progress = data.playback;
    if (!progress) return;
    const speed = progress.speed ?? 1;
    const chapter = book.chapters.find((item): boolean => item.id === progress.chapterId)!;
    await PreferenceService.saveProgress(progress);
    await PreferenceService.setLastPlayed(book.id, chapter.id, progress.positionMs,
      chapter.title, progress.durationMs, speed);
    await PreferenceService.saveSkipConfig(book.id, book.skipIntro ?? 0, book.skipOutro ?? 0);
    state.currentBook = book;
    state.currentChapter = chapter;
    state.progressMs = progress.positionMs;
    state.durationMs = progress.durationMs;
    state.savedDurationMs = progress.durationMs;
    state.speed = speed;
    state.isPlaying = false;
    if (data.wasPlaying) {
      await audio.playChapterAndSeek(book, chapter, progress.positionMs);
      await audio.setSpeed(speed);
    } else {
      await AVSessionService.getInstance().updateMetadata(book, chapter);
      await AVSessionService.getInstance().updatePlaybackState(false, progress.positionMs, speed, progress.durationMs);
    }
  }
}

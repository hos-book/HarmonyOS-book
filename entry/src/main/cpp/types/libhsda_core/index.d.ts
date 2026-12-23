/** 0: local HTML, 1: local entities, 2: HTML encode, 3: HTML decode, 4: EPUB XML, 5: reader text, 6: speech text. */
export const transformText: (input: string, operation: number) => string;
/** Prepare and restore the current book's cross-device content package. */
export const continuationTransfer: (request: string) => string;
export const zipFooter: (data: Uint8Array, part: number) => ArrayBuffer;
export const mobiHeader: (data: Uint8Array, count: number, maximum: number) => ArrayBuffer;
export const mobiCount: (data: Uint8Array, size: number) => number;
export const medalProgress: (records: Float64Array, localSeconds: number, remoteSeconds: number, awardedAt: number) => ArrayBuffer;
export const medalContributions: (keys: string[], seconds: Float64Array) => ArrayBuffer;
export const zipDirectory: (data: Uint8Array, count: number) => ArrayBuffer;
export const mobiOffsets: (table: Uint8Array, size: number) => ArrayBuffer;
export const mobiMetadata: (header: Uint8Array, length: number) => ArrayBuffer;
export const mobiRecordSpans: (data: Uint8Array, lengths: Uint32Array, flags: number) => ArrayBuffer;
export const mobiFlows: (data: Uint8Array, maximum: number) => ArrayBuffer;
export const importSections: (content: string) => ArrayBuffer;
export const importImages: (html: string, hybrid: boolean) => ArrayBuffer;
export const downloadPayload: (data: Uint8Array) => number;
export const downloadBatchSize: (pending: number, running: number, limit: number) => number;
export const mobiFilePositions: (html: string, positions: Float64Array, utf8: boolean) => ArrayBuffer;
export const readerHeadingEnd: (prefix: string, title: string, length: number) => number;
export const readerBottomAlignment: (parts: Float64Array, height: number) => ArrayBuffer;
export const readerFlow: (parts: Float64Array, height: number, tailStart: number, card: number) => ArrayBuffer;
export const readerPageLayout: (pages: Uint32Array, ranges: Uint32Array, lines: Float64Array, geometry: Float64Array, indents: Uint32Array, displayLen: number, sourceLen: number, stacked: boolean) => ArrayBuffer;
export const usageTotals: (rows: Float64Array, lifetimeSeconds: Float64Array, today: number, year: number) => ArrayBuffer;
export const cacheEvictionOrder: (times: Float64Array) => ArrayBuffer;
export const speechPrefetchCount: (durations: Float64Array, target: number, concurrency: number) => number;
export const downloadStatus: (states: Uint8Array, paused: boolean) => number;
export const sourceUnique: (keys: string[], tiers: Uint8Array) => ArrayBuffer;
export const sourceArithmetic: (names: string[], rule: string, values: Float64Array) => number;
export const sourceTocMode: (title: string, url: string) => number;
export class NativePlayerMotion {
  fraction: number;
  velocityY: number;
  finished: boolean;
}
export const playerMotion: (startY: number, velocityY: number, travel: number, expand: boolean,
  elapsedMs: number) => NativePlayerMotion;
export const transformHtmlBounded: (input: string, encode: boolean, timeoutMs: number) => string;
/** Wait on the task's shared reply/cancellation flags within its remaining deadline. */
export const waitRuleHostReply: (control: Int32Array, timeoutMs: number) => void;
/** Wake waiting host calls after publishing a reply or cancellation flag. */
export const notifyRuleHostReply: () => void;
/** Clean HTML and resolve image placeholders within one native call. */
export const cleanEpubHtml: (html: string, prefix: string, images: string[]) => string;
/** Call from an existing background task. */
export const cleanHtmlBatch: (input: string[]) => string[];
export const comicImageRows: (paths: string[], needSize: Uint8Array) => ArrayBuffer;
export const comicImageTiles: (width: number, height: number, targetWidth: number) => ArrayBuffer;
export const replaceReaderLiterals: (rules: string[], text: string) => (string | ArrayBuffer)[];
export const dialogueOffsets: (text: string, pairs: string) => ArrayBuffer;
/** Returns UTF-16 code unit offsets, including overlapping matches. */
export const searchOffsets: (text: string, keyword: string, limit: number) => Uint32Array;
/** Packed Uint32 pairs: batch chapter index, UTF-16 match offset. */
export const searchBatchOffsets: (texts: string[], keyword: string, limit: number) => ArrayBuffer;
/** Packed UTF-16 end offsets from system line metrics and the chapter heading height. */
export const readerPageEnds: (lines: Float64Array, length: number, height: number, heading: number, tailOffset: number, card: number) => ArrayBuffer;
export const readerScrollOffsets: (lines: Float64Array, indents: Uint32Array) => ArrayBuffer;
/** Five values per opening tag: start, tag end, name end, element end, generic match. */
export const sourceDocumentIndex: (html: string) => ArrayBuffer;
/** UTF-16 title and href ranges for each chapter. Zero ranges select ordinary field evaluation. */
export const sourceTocAnchors: (items: string[], nested: boolean) => ArrayBuffer;
export const detectWhiteBorder: (pixels: Uint8Array, width: number, height: number) => number[];
export const encodeWave: (samples: Float32Array, sampleRate: number) => ArrayBuffer;
export class NativeSpeechStreamStatus {
  rate: number;
  channels: number;
  queued: number;
  duration: number;
  done: boolean;
  error: string;
}
export const createSpeechStream: () => Object;
export const feedSpeechStream: (stream: Object, data: ArrayBuffer, sampleRate: number) => void;
export const finishSpeechStream: (stream: Object) => void;
export const startSpeechStream: (stream: Object) => void;
export const cancelSpeechStream: (stream: Object) => void;
export const readSpeechPcm: (stream: Object, buffer: ArrayBuffer) => number;
export const speechStreamStatus: (stream: Object) => NativeSpeechStreamStatus;
/** Background ZIP reads; each entry supplies offset, compressed size, expanded size and method. */
export const readEpubEntries: (fd: number, fileSize: number, entries: number[]) => Promise<ArrayBuffer[]>;
export const extractZipEntry: (fd: number, fileSize: number, entry: number[], destination: number) => Promise<ArrayBuffer[]>;
/** Native asynchronous work; each handle belongs to one sequential import. */
export const createMobiHuff: (records: Uint8Array[], capacity: number) => Promise<Object>;
export const decodeMobiBatch: (records: Uint8Array[], capacity: number,
  huff: Object | undefined) => Promise<Uint8Array[]>;
export const releaseMobiHuff: (huff: Object) => void;
/** INDX/TAGX parsing and fragment assembly on native asynchronous work. */
export const rebuildKf8: (skeletons: Uint8Array[], fragments: Uint8Array[],
  body: Uint8Array) => Promise<Uint8Array[]>;

export class TxtImportSection {
  title: string;
  content: string;
  preserveChapter: boolean;
}
/** One sequential import owns the parser and awaits each background feed before release. */
export const createTxtImporter: (title: string) => Object;
export const feedTxtImporter: (parser: Object, content: string, finalChunk: boolean) => Promise<TxtImportSection[]>;
export const releaseTxtImporter: (parser: Object) => void;

export class NativeRankingBook {
  id: string;
  platformId: string;
  title: string;
  author: string;
  narrator: string;
  coverUrl: string;
  originalUrl: string;
  intro: string;
  contentType: number;
  rank: number;
  rating: number;
}
export class NativeRankingResult {
  books: NativeRankingBook[];
  fetchedAt: number;
  dataDate: string;
}
/** Parses downloaded ranking pages and cached responses on native asynchronous work. */
export const parseRanking: (platform: string, boardId: string, body: string, glyphs: string,
  cached: boolean, now: number) => Promise<NativeRankingResult>;

export class ReaderDisplay {
  text: string;
  indents: ArrayBuffer;
}
export const indentReaderText: (content: string, hiddenPrefix: number) => ReaderDisplay;
/** Start/end UTF-16 pairs for the existing selector engine's same-tag pattern. */
export const sourceTagPairs: (content: string, tag: string) => ArrayBuffer;

export interface NativeSpeechSegment {
  text: string;
  start: number;
  end: number;
  leadingWhitespace: number;
  paragraphStart: number;
  paragraphEnd: number;
}
export const splitSpeechText: (content: string, boundaries: number[], filter: boolean,
  maxLength: number, hardLimit: number) => NativeSpeechSegment[];

export interface NativeSubtitleUnit {
  text: string;
  startMs: number;
  endMs: number;
  sentenceEnd: boolean;
}
export interface NativeSubtitleCue {
  text: string;
  startMs: number;
  endMs: number;
  continues: boolean;
}
export interface NativeSubtitleChunk {
  index: number;
  annotated: NativeSubtitleUnit[];
  cues: NativeSubtitleCue[];
}
export const createSubtitleDictionary: (words: string[]) => Object;
export const joinSubtitleUnits: (previous: NativeSubtitleUnit[], current: NativeSubtitleUnit[],
  boundaryMs: number) => NativeSubtitleUnit[];
export const punctuateSubtitleUnits: (units: NativeSubtitleUnit[], output: string,
  finalChunk: boolean) => NativeSubtitleUnit[];
export const buildSubtitleTimeline: (chunks: NativeSubtitleChunk[], dictionary: Object | undefined) => NativeSubtitleCue[];
/** Marian inference on native asynchronous work, with retained encoder/decoder sessions. */
export const translateComicOffline: (id: number, directories: string[], models: string[], texts: string[]) => Promise<string[]>;
export const cancelComicOffline: (id: number) => void;
export const releaseComicOffline: () => Promise<void>;

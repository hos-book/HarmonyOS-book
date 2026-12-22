import { ComicImageTiming } from './rulesource/light/upstream/core/book/ComicImagePipeline';

export class ComicFetchTiming extends ComicImageTiming {
  pipelineSyncMs: number = 0;
  cacheRecordMs: number = 0;
}

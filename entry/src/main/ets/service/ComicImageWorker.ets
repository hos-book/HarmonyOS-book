import { comicImageRows } from 'libhsda_core.so';
import { hidebug } from '@kit.PerformanceAnalysisKit';

@Concurrent
export function comicPssKiB(): number {
  return Number(hidebug.getPss());
}

@Concurrent
export function readComicImages(paths: string[], needSize: Uint8Array): ArrayBuffer {
  return comicImageRows(paths, needSize);
}

@Concurrent
export function orderReaderCache(times: Float64Array): ArrayBuffer {
  const order = new Uint32Array(times.length);
  for (let i = 0; i < times.length; i++) order[i] = i;
  order.sort((a: number, b: number): number => times[a] - times[b] || a - b);
  return order.buffer;
}

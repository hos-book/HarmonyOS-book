import { continuationTransfer } from 'libhsda_core.so';

@Concurrent
export function transferContinuationPackage(request: string): string {
  return continuationTransfer(request);
}

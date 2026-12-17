export class SubtitlePcm {
  samples: Float32Array;
  sampleRate: number;
  endMs: number;
}
/** Worker only. Decodes at most 16 seconds from a local, readable audio file. */
export const decodeSubtitleAudio: (path: string, startMs: number, durationMs: number) => SubtitlePcm;
/** Signed 16-bit mono PCM. An empty buffer marks a segment with zero speech. */
export const generateMatchaPcm: (engine: object, text: string) => ArrayBuffer;

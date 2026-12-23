export class MediaVersion {
  label: string = '';
  url: string = '';
}

export class CaptionCue {
  start: number = 0;
  end: number = 0;
  text: string = '';
}

export class PluginMusic {
  cover: string = '';
  artist: string = '';
  album: string = '';
  cues: CaptionCue[] = [];
  versions: MediaVersion[] = [];
  headers?: Record<string, string>;
  trackId?: string;
  description?: string;
  autoNext?: boolean;
}

import { AppStorageV2 } from '@kit.ArkUI';
import { transformText } from 'libhsda_core.so';
import { PlayerState, PLAYER_STATE_KEY } from '../model/PlayerState';
import { Book } from '../model/Book';
import { AudioService } from './AudioService';
import { QingyeRuntime } from './QingyeRuntime';
import { OpenPack } from './OpenPluginService';
import { SearchCache } from '../utils/SearchCache';

class QingyeTrackSource {
  url: string = '';
  headers?: Record<string, string>;
}

class QingyeTrack {
  id: string = '';
  title: string = '';
  artist: string = '';
  album: string = '';
  description: string = '';
  durationMs: number = 0;
  coverUrl?: string;
  url?: string;
  headers?: Record<string, string>;
  source?: QingyeTrackSource;
}

class QingyeAudioSpec {
  id: string = '';
  track?: QingyeTrack;
  tracks?: QingyeTrack[];
  index?: number;
  positionMs?: number;
  speed?: number;
  autoNext?: boolean;
}

class QingyeAudioState {
  active: boolean = false;
  isOwner: boolean = false;
  ownerPluginId: string = '';
  ownerPluginName: string = '';
  state: string = 'idle';
  index: number = 0;
  trackCount: number = 0;
  currentTrack?: QingyeTrack;
  positionMs: number = 0;
  durationMs: number = 0;
  speed: number = 1;
  autoNext: boolean = true;
  timerMinutes: number = 0;
  timerRemainingSeconds: number = 0;
  level: number = 0;
  error: string = '';
}

export class QingyeAudioHost {
  private static get player(): PlayerState { return AppStorageV2.connect(PlayerState, PLAYER_STATE_KEY, () => new PlayerState())!; }

  static state(pack: OpenPack): QingyeAudioState {
    const state = QingyeAudioHost.player;
    const result = new QingyeAudioState();
    const book = state.currentBook;
    const chapter = state.currentChapter;
    const owner = book?.id === 'music:' + pack.id + ':qy';
    if (!owner || !book || !chapter) return result;
    result.active = true; result.isOwner = true; result.ownerPluginId = pack.id; result.ownerPluginName = pack.name;
    result.state = state.isLoading ? 'loading' : state.isPlaying ? 'playing' : 'paused';
    result.index = book.chapters.findIndex(item => item.id === chapter.id); result.trackCount = book.chapters.length;
    result.positionMs = state.progressMs; result.durationMs = state.durationMs; result.speed = state.speed;
    result.timerMinutes = state.sleepMinutes; result.timerRemainingSeconds = Math.ceil(state.sleepRemainingMs / 1000);
    result.autoNext = chapter.music?.autoNext !== false;
    const track = new QingyeTrack();
    track.id = chapter.music?.trackId ?? chapter.id; track.title = chapter.title; track.artist = chapter.music?.artist ?? '';
    track.album = chapter.music?.album ?? ''; track.description = chapter.music?.description ?? '';
    track.durationMs = chapter.duration * 1000; track.coverUrl = chapter.music?.cover ?? '';
    result.currentTrack = track;
    return result;
  }

  private static book(pack: OpenPack, spec: QingyeAudioSpec): Book {
    if (!pack.qy) throw new Error('plugin_inactive');
    const tracks = spec.tracks ?? (spec.track ? [spec.track] : []);
    for (const track of tracks) {
      QingyeRuntime.allowNetwork(pack.qy, track.source?.url ?? track.url ?? '');
      if (track.coverUrl) QingyeRuntime.allowNetwork(pack.qy, track.coverUrl);
    }
    spec.id = pack.id;
    return JSON.parse(transformText(JSON.stringify(spec), 18));
  }

  static async invoke(pack: OpenPack, name: string, args: Object[]): Promise<string> {
    if (!pack.qy?.permissions.includes('audio.playback')) throw new Error('plugin_permission');
    const audio = AudioService.getInstance();
    if (name === 'audio.player.play') {
      const spec: QingyeAudioSpec = JSON.parse(JSON.stringify(args[0]));
      const book = QingyeAudioHost.book(pack, spec);
      const index = Math.max(0, Math.min(book.chapters.length - 1, spec.index ?? 0));
      SearchCache.put(book);
      if (spec.speed !== undefined) await audio.setSpeed(spec.speed);
      await audio.playChapterAndSeek(book, book.chapters[index], spec.positionMs ?? 0);
      return JSON.stringify(QingyeAudioHost.state(pack));
    }
    if (name === 'audio.player.getState') return JSON.stringify(QingyeAudioHost.state(pack));
    const state = QingyeAudioHost.state(pack);
    if (!state.isOwner) return JSON.stringify(state);
    if (name === 'audio.player.pause') await audio.pause();
    else if (name === 'audio.player.resume') await audio.play();
    else if (name === 'audio.player.toggle') await audio.toggle();
    else if (name === 'audio.player.stop') await audio.stopForClear();
    else if (name === 'audio.player.seek') await audio.seek(Number(args[0]));
    else if (name === 'audio.player.seekBy') await audio.seekBy(Number(args[0]));
    else if (name === 'audio.player.next') await audio.playNext();
    else if (name === 'audio.player.previous') await audio.playPrevious();
    else if (name === 'audio.player.setSpeed') await audio.setSpeed(Math.max(0.5, Math.min(3, Number(args[0]))));
    else if (name === 'audio.player.setTimer') audio.setSleepTimer(Math.max(0, Math.min(480, Number(args[0]))));
    else if (name === 'audio.player.jumpTo') {
      const book = QingyeAudioHost.player.currentBook;
      const index = Number(args[0]);
      if (book?.chapters[index]) await audio.playChapterAndSeek(book, book.chapters[index], Number(args[1] ?? 0));
    } else if (name === 'audio.player.setQueue') {
      const spec = new QingyeAudioSpec();
      spec.tracks = JSON.parse(JSON.stringify(args[0]));
      spec.autoNext = state.autoNext;
      const book = QingyeAudioHost.book(pack, spec);
      const index = args[1] === undefined ? book.chapters.findIndex(item => item.music?.trackId === state.currentTrack?.id) : Number(args[1]);
      const current = QingyeAudioHost.player.currentBook;
      if (current && index >= 0 && index < book.chapters.length) {
        current.chapters = book.chapters; current.chapterCount = book.chapterCount; current.totalDuration = book.totalDuration;
        QingyeAudioHost.player.currentChapter = current.chapters[index];
      }
    } else throw new Error('plugin_method: ' + name);
    return JSON.stringify(QingyeAudioHost.state(pack));
  }
}

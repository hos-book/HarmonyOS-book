import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { AppStorageV2 } from '@kit.ArkUI';
import { PlayerState, PLAYER_STATE_KEY } from '../model/PlayerState';
import { OpenPack } from './OpenPluginService';
import { QingyeRuntime } from './QingyeRuntime';
import { BackgroundTaskService } from './BackgroundTaskService';
import { TextToSpeechService } from './text/TextToSpeechService';

class QingyeAmbientSource {
  url: string = '';
  headers?: Record<string, string>;
}

class QingyeAmbientSpec {
  id: string = '';
  title?: string;
  url?: string;
  headers?: Record<string, string>;
  source?: QingyeAmbientSource;
  volume?: number;
  loop?: boolean;
}

class QingyeAmbientTrack {
  spec: QingyeAmbientSpec;
  player: media.AVPlayer;
  constructor(spec: QingyeAmbientSpec, player: media.AVPlayer) { this.spec = spec; this.player = player; }
}

class QingyeAmbientTrackState {
  id: string = '';
  title: string = '';
  volume: number = 0.6;
  loop: boolean = true;
  state: string = '';
}

class QingyeAmbientState {
  active: boolean = false;
  paused: boolean = false;
  isOwner: boolean = false;
  ownerPluginId: string = '';
  ownerPluginName: string = '';
  masterVolume: number = 1;
  followPrimary: boolean = false;
  timerMinutes: number = 0;
  timerRemainingSeconds: number = 0;
  tracks: QingyeAmbientTrackState[] = [];
}

export class QingyeAmbientHost {
  private static owner?: OpenPack;
  private static tracks: Map<string, QingyeAmbientTrack> = new Map();
  private static master: number = 1;
  private static paused: boolean = false;
  private static follow: boolean = false;
  private static timer: number = -1;
  private static endTime: number = 0;
  private static timerMinutes: number = 0;
  private static context?: common.UIAbilityContext;
  private static followTimer: number = -1;

  static state(pack: OpenPack): QingyeAmbientState {
    const result = new QingyeAmbientState();
    if (QingyeAmbientHost.owner?.id !== pack.id) return result;
    result.active = QingyeAmbientHost.tracks.size > 0;
    result.paused = QingyeAmbientHost.paused; result.isOwner = true;
    result.ownerPluginId = pack.id; result.ownerPluginName = pack.name;
    result.masterVolume = QingyeAmbientHost.master; result.followPrimary = QingyeAmbientHost.follow;
    result.timerMinutes = QingyeAmbientHost.timerMinutes;
    result.timerRemainingSeconds = Math.max(0, Math.ceil((QingyeAmbientHost.endTime - Date.now()) / 1000));
    QingyeAmbientHost.tracks.forEach((track: QingyeAmbientTrack): void => {
      const item = new QingyeAmbientTrackState();
      item.id = track.spec.id; item.title = track.spec.title ?? item.id;
      item.volume = track.spec.volume ?? 0.6; item.loop = track.spec.loop !== false;
      item.state = track.player.state; result.tracks.push(item);
    });
    return result;
  }

  private static volume(track: QingyeAmbientTrack): void {
    if (['prepared', 'playing', 'paused', 'completed'].includes(track.player.state)) {
      track.player.setVolume((track.spec.volume ?? 0.6) * QingyeAmbientHost.master);
      track.player.loop = track.spec.loop !== false;
    }
  }

  private static async stop(id?: string): Promise<void> {
    const tracks = QingyeAmbientHost.tracks;
    for (const key of Array.from(tracks.keys())) {
      if (id && key !== id) continue;
      const track = tracks.get(key);
      tracks.delete(key);
      if (track) await track.player.release();
    }
    if (tracks.size === 0) {
      clearTimeout(QingyeAmbientHost.timer); clearInterval(QingyeAmbientHost.followTimer);
      QingyeAmbientHost.endTime = 0; QingyeAmbientHost.timerMinutes = 0;
      QingyeAmbientHost.owner = undefined;
      if (QingyeAmbientHost.context) await BackgroundTaskService.stopAmbient(QingyeAmbientHost.context);
    }
  }

  private static async toggle(paused: boolean): Promise<void> {
    QingyeAmbientHost.paused = paused;
    for (const track of QingyeAmbientHost.tracks.values()) {
      if (paused && track.player.state === 'playing') await track.player.pause();
      else if (!paused && (track.player.state === 'paused' || track.player.state === 'prepared')) await track.player.play();
    }
  }

  private static async play(pack: OpenPack, context: common.UIAbilityContext, spec: QingyeAmbientSpec): Promise<void> {
    if (!pack.qy) throw new Error('plugin_inactive');
    const address = spec.source?.url ?? spec.url ?? '';
    spec.volume = Math.max(0, Math.min(1, spec.volume ?? 0.6));
    QingyeRuntime.allowNetwork(pack.qy, address);
    if (QingyeAmbientHost.owner?.id !== pack.id) await QingyeAmbientHost.stop();
    const previous = QingyeAmbientHost.tracks.get(spec.id);
    if (previous && (previous.spec.source?.url ?? previous.spec.url) === address) {
      previous.spec = spec; QingyeAmbientHost.volume(previous); return;
    }
    if (previous) await QingyeAmbientHost.stop(spec.id);
    if (QingyeAmbientHost.tracks.size >= 4) throw new Error('plugin_audio_tracks');
    QingyeAmbientHost.owner = pack; QingyeAmbientHost.context = context; QingyeAmbientHost.paused = false;
    await BackgroundTaskService.startAmbient(context);
    const player = await media.createAVPlayer();
    const track = new QingyeAmbientTrack(spec, player);
    QingyeAmbientHost.tracks.set(spec.id, track);
    player.on('stateChange', (state: media.AVPlayerState): void => {
      if (state === 'initialized') player.prepare();
      else if (state === 'prepared') {
        player.audioInterruptMode = audio.InterruptMode.SHARE_MODE;
        QingyeAmbientHost.volume(track);
        if (!QingyeAmbientHost.paused) player.play();
      }
    });
    player.on('error', (): void => { QingyeAmbientHost.stop(spec.id); });
    await player.setMediaSource(media.createMediaSourceWithUrl(address, spec.source?.headers ?? spec.headers ?? {}));
  }

  static async invoke(pack: OpenPack, context: common.UIAbilityContext, name: string, args: Object[]): Promise<string> {
    if (!pack.qy?.permissions.includes('audio.ambient')) throw new Error('plugin_permission');
    if (name === 'audio.ambient.play') await QingyeAmbientHost.play(pack, context, JSON.parse(JSON.stringify(args[0])));
    else if (name === 'audio.ambient.getState') return JSON.stringify(QingyeAmbientHost.state(pack));
    else if (QingyeAmbientHost.owner?.id === pack.id) {
      if (name === 'audio.ambient.stop') await QingyeAmbientHost.stop(args[0] === undefined ? undefined : String(args[0]));
      else if (name === 'audio.ambient.pause') await QingyeAmbientHost.toggle(true);
      else if (name === 'audio.ambient.resume') await QingyeAmbientHost.toggle(false);
      else if (name === 'audio.ambient.setVolume') {
        const track = QingyeAmbientHost.tracks.get(String(args[0]));
        if (track) { track.spec.volume = Math.max(0, Math.min(1, Number(args[1]))); QingyeAmbientHost.volume(track); }
      } else if (name === 'audio.ambient.setMasterVolume') {
        QingyeAmbientHost.master = Math.max(0, Math.min(1, Number(args[0])));
        QingyeAmbientHost.tracks.forEach(track => QingyeAmbientHost.volume(track));
      } else if (name === 'audio.ambient.setTimer') {
        clearTimeout(QingyeAmbientHost.timer);
        const minutes = Math.max(0, Math.min(480, Number(args[0])));
        QingyeAmbientHost.timerMinutes = minutes;
        QingyeAmbientHost.endTime = minutes > 0 ? Date.now() + minutes * 60000 : 0;
        if (minutes > 0) QingyeAmbientHost.timer = setTimeout((): void => { QingyeAmbientHost.stop(); }, minutes * 60000);
      } else if (name === 'audio.ambient.setFollowPrimary') {
        QingyeAmbientHost.follow = Boolean(args[0]);
        clearInterval(QingyeAmbientHost.followTimer);
        if (QingyeAmbientHost.follow) QingyeAmbientHost.followTimer = setInterval((): void => {
          const state = AppStorageV2.connect(PlayerState, PLAYER_STATE_KEY, () => new PlayerState())!;
          const speech = TextToSpeechService.getInstance().state;
          if (state.currentBook || speech.active) {
            const paused = !state.isPlaying && !speech.playing;
            if (paused !== QingyeAmbientHost.paused) QingyeAmbientHost.toggle(paused);
          }
        }, 1000);
      } else throw new Error('plugin_method: ' + name);
    }
    return JSON.stringify(QingyeAmbientHost.state(pack));
  }
}

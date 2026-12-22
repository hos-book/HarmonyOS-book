import { media } from '@kit.MediaKit';
import { window } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { PluginNode } from '../service/OpenPluginService';
import { MediaVersion } from '../model/PluginMedia';
import { ReaderBrightnessService } from '../service/text/ReaderBrightnessService';
import { AppColor } from '../theme/Theme';
import { PluginCaptions } from './PluginCaptions';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
export struct PluginVideoPlayer {
  @Require @Param episode: PluginNode;
  @Require @Param pluginId: string;
  @Param expanded: boolean = false;
  @Event onExpand: (value: boolean) => void = (): void => {};
  @Local elapsedMs: number = 0;
  @Local duration: number = 0;
  @Local playing: boolean = false;
  @Local speed: number = 0;
  @Local url: string = '';
  @Local captions: boolean = true;
  @Local failure: boolean = false;
  private readonly rates: media.PlaybackSpeed[] = [media.PlaybackSpeed.SPEED_FORWARD_1_00_X,
    media.PlaybackSpeed.SPEED_FORWARD_1_25_X, media.PlaybackSpeed.SPEED_FORWARD_1_50_X,
    media.PlaybackSpeed.SPEED_FORWARD_2_00_X];
  private readonly labels: string[] = ['1×', '1.25×', '1.5×', '2×'];
  private surface: XComponentController = new XComponentController();
  private player: media.AVPlayer | null = null;
  private screen: window.Window | null = null;
  private orientation: window.Orientation = window.Orientation.UNSPECIFIED;
  private history: preferences.Preferences | null = null;
  private historyKey: string = '';
  private lightControl: ReaderBrightnessService = new ReaderBrightnessService();
  private light: number = 0.5;
  private volume: number = 1;
  private widthVp: number = 1;
  private origin: number = 0;
  private left: boolean = false;
  private dragging: boolean = false;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext()!;
    this.history = preferences.getPreferencesSync(context, { name: 'plugin_video_history' });
    this.lightControl.init(context);
    this.lightControl.setVisible(true);
    window.getLastWindow(context).then((win: window.Window): void => {
      this.screen = win;
      this.orientation = win.getPreferredOrientation();
    });
  }

  aboutToDisappear(): void {
    this.save();
    this.player?.release();
    this.player = null;
    this.lightControl.dispose();
    this.screen?.setPreferredOrientation(this.orientation);
  }

  private save(): void {
    if (!this.historyKey || !this.history) return;
    this.history.putSync(this.historyKey, Math.round(this.elapsedMs));
    this.history.flush();
  }

  @Monitor('episode')
  private changeEpisode(): void {
    this.save();
    this.startEpisode();
  }

  private startEpisode(): void {
    this.historyKey = this.pluginId + ':' + this.episode.id;
    const saved = this.history?.getSync(this.historyKey, 0);
    this.elapsedMs = typeof saved === 'number' ? saved : 0;
    this.duration = 0;
    this.start(this.episode.target);
  }

  private async start(url: string): Promise<void> {
    this.url = url;
    this.failure = false;
    this.playing = false;
    this.player?.release();
    const player = await media.createAVPlayer();
    this.player = player;
    player.on('error', (): void => { this.failure = true; });
    player.on('timeUpdate', (time: number): void => {
      if (!this.dragging) this.elapsedMs = time;
    });
    player.on('stateChange', (state: media.AVPlayerState): void => {
      if (state === 'initialized') {
        player.surfaceId = this.surface.getXComponentSurfaceId();
        player.prepare();
      } else if (state === 'prepared') {
        this.duration = player.duration;
        player.setVolume(this.volume);
        if (this.elapsedMs > 0) player.seek(Math.round(this.elapsedMs), media.SeekMode.SEEK_PREV_SYNC);
        player.setSpeed(this.rates[this.speed]);
        player.play();
      } else if (state === 'completed') {
        this.elapsedMs = 0;
        this.playing = false;
        this.save();
      } else if (state === 'playing' || state === 'paused') {
        this.playing = state === 'playing';
        if (!this.playing) this.save();
      }
    });
    player.url = url;
  }

  private seek(time: number): void {
    this.elapsedMs = Math.max(0, Math.min(this.duration, time));
    this.player?.seek(Math.round(this.elapsedMs), media.SeekMode.SEEK_PREV_SYNC);
    this.dragging = false;
  }

  private clock(time: number): string {
    const seconds = Math.floor(time / 1000);
    return String(Math.floor(seconds / 60)) + ':' + String(seconds % 60).padStart(2, '0');
  }

  @Builder
  private control(label: ResourceStr, selected: boolean, action: () => void): void {
    Button(label).height(32).fontSize(13).backgroundColor(selected ? AppColor.Brand : '#442D3038')
      .fontColor(Color.White).onClick(action)
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.Bottom }) {
        XComponent({ id: 'pluginVideo', type: XComponentType.SURFACE, controller: this.surface })
          .width('100%').height('100%').onLoad((): void => { this.startEpisode(); })
        if (this.captions) {
          PluginCaptions({ cues: this.episode.cues, elapsedMs: this.elapsedMs }).margin({ bottom: 8 })
        }
        if (this.failure) {
          this.control($r('app.string.common_retry'), true, (): void => { this.start(this.url); })
        }
      }.width('100%').layoutWeight(1)
        .onSizeChange((_old: SizeOptions, size: SizeOptions): void => { this.widthVp = Number(size.width); })
        .gesture(GestureGroup(GestureMode.Exclusive,
          PanGesture({ direction: PanDirection.Horizontal })
            .onActionStart((): void => { this.dragging = true; this.origin = this.elapsedMs; })
            .onActionUpdate((event: GestureEvent): void => {
              this.elapsedMs = Math.max(0, Math.min(this.duration, this.origin + event.offsetX * 120000 / this.widthVp));
            })
            .onActionEnd((): void => { this.seek(this.elapsedMs); }),
          PanGesture({ direction: PanDirection.Vertical })
            .onActionStart((event: GestureEvent): void => {
              this.left = event.fingerList[0].localX < this.widthVp / 2;
              this.origin = this.left ? this.light : this.volume;
            })
            .onActionUpdate((event: GestureEvent): void => {
              const level = Math.min(1, Math.max(0, this.origin - event.offsetY / 200));
              if (this.left) { this.light = level; this.lightControl.configure(level); }
              else { this.volume = level; this.player?.setVolume(level); }
            })
        ))
      Row({ space: 6 }) {
        this.control(this.playing ? $r('app.string.jtp_pause') : $r('app.string.jtp_play'), false, (): void => {
          if (this.playing) this.player?.pause();
          else this.player?.play();
        })
        Slider({ value: this.elapsedMs, min: 0, max: Math.max(1, this.duration) }).layoutWeight(1)
          .selectedColor(AppColor.Brand).onChange((value: number, mode: SliderChangeMode): void => {
            this.dragging = true;
            this.elapsedMs = value;
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) this.seek(value);
          })
        Text(this.clock(this.elapsedMs) + ' / ' + this.clock(this.duration)).fontSize(12).fontColor(Color.White)
      }.width('100%')
      Scroll() {
        Row({ space: 6 }) {
          this.control(this.expanded ? $r('app.string.jtp_shrink') : $r('app.string.jtp_expand'), false, (): void => {
            if (this.expanded) this.screen?.setPreferredOrientation(this.orientation);
            this.onExpand(!this.expanded);
          })
          this.control($r('app.string.jtp_rotate'), false, (): void => {
            this.onExpand(true);
            this.screen?.setPreferredOrientation(WindowUtils.getWindowWidthVp() > WindowUtils.getWindowHeightVp() ?
              window.Orientation.PORTRAIT : window.Orientation.LANDSCAPE);
          })
          this.control(this.labels[this.speed], false, (): void => {
            this.speed = (this.speed + 1) % this.rates.length;
            this.player?.setSpeed(this.rates[this.speed]);
          })
          if (this.episode.cues.length) {
            this.control($r('app.string.jtp_subtitles'), this.captions, (): void => { this.captions = !this.captions; })
          }
          if (this.episode.versions.length) {
            this.control($r('app.string.jtp_default_line'), this.url === this.episode.target,
              (): void => { this.start(this.episode.target); })
            ForEach(this.episode.versions, (line: MediaVersion) => {
              this.control(line.label, this.url === line.url, (): void => { this.start(line.url); })
            }, (line: MediaVersion): string => line.url)
          }
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).height(38)
    }.backgroundColor(Color.Black).padding({ bottom: this.expanded ? WindowUtils.getBottomSafeVp() : 0 })
  }
}

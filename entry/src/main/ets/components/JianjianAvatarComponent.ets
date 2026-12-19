import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';

import { AppStorageV2 } from '@kit.ArkUI';
import { GeneralSettings } from '../model/GeneralSettings';
import { PlayerState, PLAYER_STATE_KEY } from '../model/PlayerState';
import { AudioService } from '../service/AudioService';

/** 角色切换通过独立的 Web 生命周期释放上一套动画资源。 */
@ComponentV2
export struct JianjianAvatarComponent {
  @Local settings: GeneralSettings = GeneralSettings.current;
  @Param running: boolean = false;
  @Param reacting: boolean = false;
  @Param reactionIndex: number = -1;
  @Param dragging: boolean = false;
  @Param lookX: number = 48;
  @Param lookY: number = 56;
  @Param avatarHeight: number = 112;

  build() {
    if (this.settings.jianjianLibrarian) {
      CompanionSurface({ librarian: true, running: this.running, reacting: this.reacting,
        reactionIndex: this.reactionIndex, dragging: this.dragging, lookX: this.lookX, lookY: this.lookY, avatarHeight: this.avatarHeight })
    } else {
      CompanionSurface({ running: this.running, reacting: this.reacting,
        reactionIndex: this.reactionIndex, dragging: this.dragging, lookX: this.lookX, lookY: this.lookY, avatarHeight: this.avatarHeight })
    }
  }
}

@ComponentV2
struct CompanionSurface {
  @Local player: PlayerState = AppStorageV2.connect(PlayerState, PLAYER_STATE_KEY, () => new PlayerState())!;
  @Param librarian: boolean = false;
  @Param avatarHeight: number = 112;
  @Param running: boolean = false;
  @Param reacting: boolean = false;
  @Param reactionIndex: number = -1;
  @Param dragging: boolean = false;
  @Param lookX: number = 48;
  @Param lookY: number = 56;
  private controller: webview.WebviewController = new webview.WebviewController();
  private attached: boolean = false;
  private readonly origin: string = 'https://jianjian.local.invalid/';
  private readonly files: string[] = ['index.html', 'companion.js', 'rive.js', 'rive.wasm', 'cat.riv',
    'librarian.html', 'librarian.js', 'librarian-brows.js', 'mochi.js', 'crimson.zip'];

  private page(): string { return this.origin + (this.librarian ? 'librarian.html' : 'index.html'); }

  private readonly onLevel = (values: number[]): void => {
    const peak = Math.max(0, ...values);
    const level = Math.min(1, Math.sqrt(peak > 1 ? peak / 32768 : peak));
    this.controller.runJavaScript(`window.jianjian.voice(${level})`).catch((): void => {});
  };

  aboutToDisappear(): void {
    if (this.attached) {
      AudioService.getInstance().setPlaybackMeter(this.onLevel, false);
      this.controller.runJavaScript('window.jianjian.dispose()').catch((): void => {});
    }
    this.attached = false;
  }

  @Monitor('running', 'reacting', 'reactionIndex', 'dragging', 'player.isPlaying')
  private syncAnimation(): void {
    if (!this.attached) return;
    AudioService.getInstance().setPlaybackMeter(this.onLevel, this.running && this.player.isPlaying);
    this.controller.runJavaScript(
      `window.jianjian.update(${this.running},${this.reacting},${this.reactionIndex},${this.dragging},${this.player.isPlaying})`
    ).catch((error: Error): void => {
      hilog.warn(0xFF00, 'Jianjian', 'Avatar animation update failed: %{public}s', error.message);
    });
  }

  @Monitor('lookX', 'lookY')
  private syncLook(): void {
    if (!this.attached) return;
    this.controller.runJavaScript(`window.jianjian.look(${this.lookX},${this.lookY})`)
      .catch((): void => {});
  }

  private resource(url: string): WebResourceResponse {
    const response = new WebResourceResponse();
    const path = url.startsWith(this.origin) ? url.substring(this.origin.length) : '';
    if (this.files.includes(path)) {
      response.setResponseCode(200);
      response.setReasonMessage('OK');
      response.setResponseMimeType(path.endsWith('.html') ? 'text/html' :
        path.endsWith('.js') ? 'text/javascript' : path.endsWith('.wasm') ? 'application/wasm' :
          'application/octet-stream');
      response.setResponseData($rawfile('jianjian/' + path));
    } else {
      response.setResponseCode(403);
      response.setReasonMessage('Forbidden');
      response.setResponseMimeType('text/plain');
      response.setResponseData('');
    }
    response.setResponseEncoding('utf-8');
    return response;
  }

  build() {
    Web({ src: this.page(), controller: this.controller, incognitoMode: true })
      .width(this.avatarHeight * 6 / 7).height(this.avatarHeight)
      .backgroundColor(Color.Transparent)
      .javaScriptAccess(true).fileAccess(false).domStorageAccess(false).databaseAccess(false)
      // Rive 通过 Blob 解码内嵌贴图，保留图片加载能力。
      .onlineImageAccess(true).mixedMode(MixedMode.None)
      .horizontalScrollBarAccess(false).verticalScrollBarAccess(false)
      .hitTestBehavior(HitTestMode.None).focusable(false).accessibilityLevel('no')
      .onInterceptRequest((event): WebResourceResponse => this.resource(event?.request.getRequestUrl() ?? ''))
      .onLoadIntercept((event): boolean => event?.data.getRequestUrl() !== this.page())
      .onPageEnd((): void => {
        this.attached = true;
        this.syncAnimation();
        this.syncLook();
      })
  }
}

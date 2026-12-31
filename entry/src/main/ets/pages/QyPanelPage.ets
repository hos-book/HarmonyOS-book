import { util } from '@kit.ArkTS';
import { transformText } from 'libhsda_core.so';
import { SourceDataService } from '../service/SourceDataService';
import { BookListService } from '../service/BookListService';
import { common, sendableContextManager } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { PluginFilePicker } from '../service/PluginFilePicker';
import { PluginNetworkDownload } from '../service/PluginNetworkDownload';
import { QyPanel, QyPluginService, QyRequest } from '../service/QyPluginService';
import { QY_ORIGIN, qyBootstrap } from '../service/QyPanelBridge';
import { LocalRuleWebSession } from '../service/rulesource/LocalRuleWebSession';
import { AppColor, AppFont, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';
import { AppLocale } from '../utils/AppLocale';

export class QyPanelRoute {
  id: string;
  panel: QyPanel;
  payload: string;
  readerContext: string;
  onReaderRefresh?: () => void;
  onVisibility: (visible: boolean) => void = (_visible: boolean): void => {};
  onBack: () => boolean = (): boolean => false;
  constructor(id: string, panel: QyPanel, payload: string = '{}', readerContext: string = '{}',
    onReaderRefresh?: () => void) {
    this.id = id;
    this.panel = panel;
    this.payload = payload;
    this.readerContext = readerContext;
    this.onReaderRefresh = onReaderRefresh;
  }
}

class PanelCall {
  op: string = '';
  value: string = '';
  hook: string = '';
  request: QyRequest = new QyRequest();
  panel: QyPanel = new QyPanel();
  replace: boolean = false;
}

class PluginSummary {
  id: string;
  name: string;
  version: string;
  enabled: boolean;
  constructor(pack: OpenPack) {
    this.id = pack.id;
    this.name = pack.name;
    this.version = pack.version;
    this.enabled = pack.active;
  }
}

class Installation extends PluginSummary {
  status: string = 'installed';
  pluginId: string;
  constructor(pack: OpenPack) { super(pack); this.pluginId = pack.id; }
}

@ComponentV2
export struct QyPanelPage {
  @Require @Param navStack: NavPathStack;
  @Require @Param route: QyPanelRoute;
  @Local ready: boolean = false;
  @Local failed: boolean = false;
  private service: QyPluginService = QyPluginService.instance;
  private controller: webview.WebviewController = new webview.WebviewController();
  private download: PluginNetworkDownload = new PluginNetworkDownload();
  private lease: number = 0;
  private alive: boolean = false;
  private generation: number = 0;
  private documentUrl: string = '';
  private html: string = '';
  private resources: Map<string, string> = new Map<string, string>();

  aboutToAppear(): void {
    this.route.onVisibility = (visible: boolean): void => this.setVisible(visible);
    this.route.onBack = (): boolean => { this.back(); return true; };
    this.setVisible(true);
  }

  aboutToDisappear(): void {
    this.setVisible(false);
    this.route.onVisibility = (_visible: boolean): void => {};
    this.route.onBack = (): boolean => false;
  }

  private setVisible(visible: boolean): void {
    if (this.alive === visible) return;
    this.alive = visible;
    this.generation++;
    if (visible) {
      this.failed = false;
      this.load(this.generation);
      return;
    }
    this.download.cancel();
    this.ready = false;
    this.resources.clear();
    this.html = '';
    if (this.lease) {
      try { this.controller.stop(); } catch (_error) {}
      LocalRuleWebSession.release(this.lease);
      this.lease = 0;
    }
  }

  private async load(generation: number): Promise<void> {
    try {
      const id = this.route.id;
      const panel = this.route.panel;
      const path = panel.path.replace(/^\.\//, '');
      const resources = await this.service.panelResources(id);
      const doc = await this.service.readText(id, path);
      if (generation !== this.generation) return;
      const initial = await this.service.invoke(id, panel.handler, this.route.payload, this.route.readerContext,
        this.route.onReaderRefresh, this.sourceHost);
      const boot = qyBootstrap(initial, await this.service.storage(id), await this.service.settings(id),
        panel.handler ?? '', this.route.payload);
      const start = /<meta[^>]+charset[^>]*>/i.exec(doc) ?? /<head[^>]*>/i.exec(doc);
      const at = start ? start.index + start[0].length : 0;
      if (generation !== this.generation) return;
      const lease = await LocalRuleWebSession.acquire(20000);
      if (generation !== this.generation) { LocalRuleWebSession.release(lease); return; }
      this.resources = resources;
      this.html = doc.slice(0, at) + boot + doc.slice(at);
      this.documentUrl = QY_ORIGIN + path;
      this.lease = lease;
      this.ready = true;
    } catch (error) {
      if (generation !== this.generation) return;
      hilog.error(0x0001, 'QyPanel', 'Panel preparation failed %{public}s', String(error));
      this.failed = true;
    }
  }

  private context(): common.UIAbilityContext {
    return sendableContextManager.convertToUIAbilityContext(
      sendableContextManager.convertFromContext(this.getUIContext().getHostContext()!));
  }

  private async install(address: string): Promise<string> {
    const id = this.route.id;
    this.service.requirePermission(id, 'plugin.manage');
    this.service.checkAddress(id, address);
    const context = this.context();
    const name = PluginNetworkDownload.fileName(address);
    const path = context.cacheDir + '/' + name;
    try {
      await this.download.download(context, address, name, (): void => {});
      const pack = await PluginFilePicker.identify(fileUri.getUriFromPath(path));
      if (!pack || pack.entry.kind !== 'open') throw new Error('plugin_package');
      this.service.requirePermission(id, 'plugin.manage');
      const installed = await OpenPluginService.instance.install(pack.documents[0], pack.uri);
      return JSON.stringify(new Installation(installed));
    } finally {
      if (fileIo.accessSync(path)) await fileIo.unlink(path);
    }
  }

  private sourceHost = async (name: string, target: string): Promise<string> => {
    if (!this.alive) throw new Error('plugin_inactive');
    this.service.requirePermission(this.route.id, 'source.manage');
    if (name === 'qy.summary') {
      const sources = await SourceDataService.getSources();
      const shelf = await BookListService.shelf(this.context());
      const origins = shelf.map(item => item.book.sourceUrl);
      return transformText(JSON.stringify({ sources, origins }), 18);
    }
    if (target === 'SearchExploreSettings') this.navStack.pushPathByName('settings', undefined);
    else if (target === 'WebParseNotice') this.navStack.pushPathByName('ruleSourceNotice', undefined);
    else if (!target || target === 'BookSource') this.navStack.pushPathByName('ruleSources', undefined);
    else {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.jtp_route_unavailable') });
      return 'false';
    }
    return 'true';
  };

  private async dispatch(call: PanelCall): Promise<string> {
    const id = this.route.id;
    if (!this.alive) throw new Error('plugin_inactive');
    this.service.pack(id);
    switch (call.op) {
      case 'summary':
        this.service.requirePermission(id, 'plugin.manage');
        return JSON.stringify({ plugins: OpenPluginService.instance.packs.map((p: OpenPack): PluginSummary => new PluginSummary(p)) });
      case 'call': return this.service.invoke(id, call.hook, call.value, this.route.readerContext,
        this.route.onReaderRefresh, this.sourceHost);
      case 'read': return JSON.stringify(await this.service.readText(id, call.value));
      case 'http': return this.service.request(id, call.request);
      case 'storage': this.service.saveStorage(id, call.value); break;
      case 'config': this.service.saveSettings(id, call.value); break;
      case 'panel': {
        const next = new QyPanelRoute(id, call.panel, this.route.payload, this.route.readerContext,
          this.route.onReaderRefresh);
        if (call.replace) this.navStack.replacePathByName('qyPanel', next);
        else this.navStack.pushPathByName('qyPanel', next);
        break;
      }
      case 'toast': this.getUIContext().getPromptAction().showToast({ message: call.value }); break;
      case 'copy':
        this.service.requirePermission(id, 'clipboard.write');
        await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, call.value));
        break;
      case 'plugins': this.navStack.popToName('pluginManagement'); break;
      case 'sources': return this.sourceHost('qy.route', call.value);
      case 'sourceSummary': return this.sourceHost('qy.summary', '');
      case 'close': this.navStack.pop(); break;
      case 'readerRefresh':
        this.service.requirePermission(id, 'reader.content');
        if (!this.route.onReaderRefresh) return 'false';
        this.route.onReaderRefresh();
        return 'true';
      default: throw new Error('plugin_request');
    }
    return 'true';
  }

  private async installFromPanel(raw: string, gesture: boolean): Promise<void> {
    const generation = this.generation;
    let result = 'null';
    let message = '';
    try {
      const call: PanelCall = JSON.parse(raw);
      if (!gesture) throw new Error('plugin_gesture');
      result = await this.install(call.value);
    } catch (error) {
      message = error instanceof Error && error.message === 'plugin_download_failed' ?
        AppLocale.text($r('app.string.plugin_download_failed')) : AppLocale.text($r('app.string.comic_plugin_import_error'));
    }
    if (this.alive && generation === this.generation) {
      this.controller.runJavaScript('window.__qyReply(' + JSON.stringify(message) + ',' + JSON.stringify(result) + ')')
        .catch((): void => {});
    }
  }

  private async call(raw: string, response: WebResourceResponse): Promise<void> {
    try {
      const request: PanelCall = JSON.parse(decodeURIComponent(raw));
      const result = await this.dispatch(request);
      response.setResponseData(new util.TextEncoder().encodeInto(result).buffer);
    } catch (_error) {
      response.setResponseCode(400);
      response.setReasonMessage('Bad Request');
      response.setResponseData(AppLocale.text($r('app.string.comic_plugin_operation_error')));
    } finally { response.setResponseIsReady(true); }
  }

  private intercept(request: WebResourceRequest): boolean {
    const address = request.getRequestUrl();
    const prefix = QY_ORIGIN + '__install?';
    if (request.isMainFrame() && address.startsWith(prefix)) {
      this.installFromPanel(decodeURIComponent(address.substring(prefix.length)), request.isRequestGesture());
    }
    return address !== 'about:blank' && address !== this.documentUrl;
  }

  private response(address: string): WebResourceResponse | null {
    if (address === 'about:blank') return null;
    const response = new WebResourceResponse();
    response.setResponseHeader([{ headerKey: 'Cache-Control', headerValue: 'no-store' }]);
    response.setResponseEncoding('utf-8');
    response.setResponseCode(200);
    response.setReasonMessage('OK');
    if (address === this.documentUrl) {
      response.setResponseMimeType('text/html');
      response.setResponseHeader([{ headerKey: 'Content-Type', headerValue: 'text/html; charset=UTF-8' },
        { headerKey: 'Cache-Control', headerValue: 'no-store' }]);
      response.setResponseData(this.html);
      return response;
    }
    if (!address.startsWith(QY_ORIGIN)) {
      response.setResponseCode(403);
      response.setReasonMessage('Forbidden');
      response.setResponseData('');
      return response;
    }
    const prefix = QY_ORIGIN + '__call?';
    if (address.startsWith(prefix)) {
      response.setResponseMimeType('application/json');
      response.setResponseIsReady(false);
      const generation = this.generation;
      setTimeout((): void => {
        if (generation === this.generation) this.call(address.substring(prefix.length), response);
        else {
          response.setResponseCode(410);
          response.setResponseData('');
          response.setResponseIsReady(true);
        }
      }, 0);
      return response;
    }
    const path = decodeURIComponent(address.substring(QY_ORIGIN.length).split(/[?#]/)[0]);
    response.setResponseMimeType(path.endsWith('.js') ? 'text/javascript' : path.endsWith('.css') ? 'text/css' :
      path.endsWith('.svg') ? 'image/svg+xml' : path.endsWith('.json') ? 'application/json' :
      path.endsWith('.webp') ? 'image/webp' : path.endsWith('.png') ? 'image/png' : 'application/octet-stream');
    const resource = this.resources.get(path);
    if (resource !== undefined) {
      response.setResponseData(resource);
      return response;
    }
    response.setResponseIsReady(false);
    this.service.asset(this.route.id, path).then((bytes: ArrayBuffer): void => {
      response.setResponseData(bytes);
    }).catch((): void => {
      response.setResponseCode(404);
      response.setReasonMessage('Missing');
      response.setResponseData('');
    }).finally((): void => response.setResponseIsReady(true));
    return response;
  }

  private async back(): Promise<void> {
    if (this.ready) {
      try { if (await this.controller.runJavaScript('window.__qyBack()') === 'true') return; } catch (_error) {}
    }
    this.navStack.pop();
  }

  build() {
    Column() {
      Row({ space: AppSpace.Sm }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
        }.width(40).height(40).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.common_back')).onClick((): void => { this.back(); })
        Text(this.route.panel.title).fontSize(AppFont.Title).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').padding({ left: AppSpace.Sm, right: AppSpace.Md,
        top: WindowUtils.getStatusBarHeightVp() + AppSpace.Sm, bottom: AppSpace.Sm })
      if (this.ready) {
        Web({ src: this.documentUrl, controller: this.controller, incognitoMode: true })
          .width('100%').layoutWeight(1).javaScriptAccess(true).fileAccess(false).domStorageAccess(false)
          .databaseAccess(false).mixedMode(MixedMode.None)
          .onErrorReceive((event: OnErrorReceiveEvent): void => {
            hilog.error(0x0001, 'QyPanel', 'Panel load error %{public}d %{public}s',
              event.error.getErrorCode(), event.error.getErrorInfo());
          })
          .onInterceptRequest((event?: OnInterceptRequestEvent): WebResourceResponse | null =>
            event ? this.response(event.request.getRequestUrl()) : null)
          .onOverrideUrlLoading((request: WebResourceRequest): boolean => this.intercept(request))
      } else if (this.failed) {
        Text($r('app.string.comic_plugin_operation_error')).fontColor(AppTheme.TextSecondary).layoutWeight(1)
      } else {
        LoadingProgress().color(AppColor.Brand).width(36).height(36)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.SettingsBackground)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }
}

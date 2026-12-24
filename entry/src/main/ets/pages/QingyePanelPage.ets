import { webview } from '@kit.ArkWeb';
import { rcp } from '@kit.RemoteCommunicationKit';
import { url } from '@kit.ArkTS';
import { sendableContextManager } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { QingyePanelRoute } from '../model/QingyePlugin';
import { AppAppearance } from '../model/AppAppearance';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { QingyeRuntime } from '../service/QingyeRuntime';
import { QingyeWebLogin } from '../service/QingyeWebLogin';
import { QingyeSourceHost } from '../service/QingyeSourceHost';
import { QingyeAudioHost } from '../service/QingyeAudioHost';
import { QingyeAmbientHost } from '../service/QingyeAmbientHost';
import { RuleSourceImportQueue } from '../service/rulesource/RuleSourceImportQueue';
import { EpubArchive } from '../service/text/EpubArchive';
import { AppColor, AppFont, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

const KUNKUN_PLUGIN_ID: string = 'io.community.kunkunrun.library';
const KUNKUN_DOWNLOAD_URL: RegExp = /^https:\/\/kunkunrun\.132316\.xyz\/d\/[A-Za-z0-9_-]+$/;

class QingyePanelBridge {
  private dispatch: (ticket: number, name: string, raw: string) => void = () => {};
  connect(dispatch: (ticket: number, name: string, raw: string) => void): void { this.dispatch = dispatch; }
  request(ticket: number, name: string, raw: string): void { this.dispatch(ticket, name, raw); }
}

class QingyePanelOpen {
  panel: string = '';
  title: string = '';
  handler: string = '';
  data?: Object;
}

class QingyePanelNav {
  title?: string;
  canGoBack?: boolean;
  actions?: QingyePanelNavAction[];
}

class QingyePanelNavAction {
  id: string = '';
  label: string = '';
  icon?: string;
}

@ComponentV2
export struct QingyePanelPage {
  @Require @Param route: QingyePanelRoute;
  @Require @Param navStack: NavPathStack;
  @Local ready: boolean = false;
  @Local failed: boolean = false;
  @Local title: string = '';
  @Local navActions: QingyePanelNavAction[] = [];
  private pack?: OpenPack;
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: QingyePanelBridge = new QingyePanelBridge();
  private assets: Map<string, ArrayBuffer> = new Map();
  private origin: string = 'https://plugin.qingye.local/';
  private initial: string = '{}';
  private canGoBack: boolean = false;
  private active: boolean = false;
  private sourceHost: QingyeSourceHost = new QingyeSourceHost();
  private audioTimer: number = -1;

  aboutToAppear(): void {
    this.active = true;
    this.title = this.route.title;
    this.bridge.connect((ticket: number, name: string, raw: string): void => { this.dispatch(ticket, name, raw); });
    this.load();
  }

  aboutToDisappear(): void { this.active = false; this.assets.clear(); clearInterval(this.audioTimer); }

  private async load(): Promise<void> {
    this.failed = false;
    try {
      const pack = OpenPluginService.instance.packs.find(item => item.id === this.route.id && item.active);
      if (!pack || !pack.qy) throw new Error('plugin_inactive');
      this.pack = pack;
      this.origin = 'https://plugin.qingye.local/' + pack.id + '/';
      const archive = await EpubArchive.open(pack.qy.archive);
      try {
        for (const entry of archive.paths()) {
          if (!entry.startsWith(pack.qy.prefix)) continue;
          const name = entry.slice(pack.qy.prefix.length);
          if ((name.startsWith('assets/') && /\.(html|js|css|json|svg|png|jpg|jpeg|gif|webp|woff2?|ttf|wav|mp3)$/i.test(name)) || /^[^/]+\.html$/i.test(name)) {
            this.assets.set(name, await archive.read(entry));
          }
        }
      } finally { await archive.close(); }
      if (!this.assets.has(this.route.panel)) throw new Error('plugin_panel');
      this.initial = this.route.handler ? await OpenPluginService.instance.callQingye(pack.id, this.route.handler,
        this.route.input, (name: string, args: Object[]): Promise<string> => this.extension(name, args)) : this.route.input;
      this.ready = true;
      if (pack.qy.permissions.includes('audio.playback') || pack.qy.permissions.includes('audio.ambient')) {
        this.audioTimer = setInterval((): void => {
          if (this.active) this.controller.runJavaScript('window.__qyEvent("audioState",' +
            JSON.stringify(QingyeAudioHost.state(pack)) + ');window.__qyEvent("ambientState",' +
            JSON.stringify(QingyeAmbientHost.state(pack)) + ')').catch((): void => {});
        }, 1000);
      }
    } catch (_error) { this.failed = true; }
  }

  private cssColor(color: ResourceStr): string {
    const hex = typeof color === 'string' ? color :
      '#' + (this.getUIContext().getHostContext()!.resourceManager.getColorSync(color.id) >>> 0).toString(16).padStart(8, '0');
    return hex.length === 9 ? '#' + hex.slice(3) + hex.slice(1, 3) : hex;
  }

  private script(): string {
    const theme: Record<string, string> = {
      'page-bg': this.cssColor(AppTheme.SettingsBackground), 'card-bg': this.cssColor(AppTheme.Surface),
      'text': this.cssColor(AppTheme.TextPrimary), 'subtext': this.cssColor(AppTheme.TextSecondary),
      'divider': this.cssColor(AppTheme.Divider), 'accent': this.cssColor(AppColor.Brand),
      'safe-top': '0px', 'safe-bottom': WindowUtils.getBottomSafeVp() + 'px',
      'nav-height': '0px', 'capsule-inset': '0px', 'radius': '14px'
    };
    return `(()=>{let serial=0;const pending=new Map();const hooks={back:[],refresh:[],action:[],message:[],audioState:[],ambientState:[]};
 window.__qyReply=(id,value,error)=>{const p=pending.get(id);if(!p)return;pending.delete(id);error?p.reject(Error(error)):p.resolve(JSON.parse(value));};
 window.__qyEvent=(key,arg)=>{for(const f of hooks[key]||[])f(arg);};
 const send=(name,args)=>new Promise((resolve,reject)=>{const id=++serial;pending.set(id,{resolve,reject});qyHost.request(id,name,JSON.stringify(args));});
 const kunkun=${this.pack?.id === KUNKUN_PLUGIN_ID};
 const downloadUrl=new RegExp(${JSON.stringify(KUNKUN_DOWNLOAD_URL.source)});
 let install;
 const rpc=(name,...args)=>{
   if((name==='source.openRoute'||name==='plugin.openRoute')&&navigator.userActivation?.isActive!==true)return Promise.resolve(false);
   if(kunkun&&name==='plugin.openRoute'&&args[0]==='PluginManager'){
     const request={url:''}; install=request;
     // 坤坤跑路站 1.6.1 在同一次点击中先请求打开插件中心，再传下载链接。
     return Promise.resolve().then(()=>{
       if(install===request)install=undefined;
       return send(name,[args[0],args[1],request.url]);
     });
   }
   if(install&&name==='ui.copyText'&&downloadUrl.test(args[0])){
     install.url=args[0];
     return Promise.resolve(true);
   }
   return send(name,args);
 };
 const ns=(prefix,methods)=>Object.fromEntries(methods.split(' ').map(k=>[k,(...a)=>rpc(prefix+'.'+k,...a)]));
 const on=(key,f)=>{hooks[key].push(f);return()=>{hooks[key]=hooks[key].filter(x=>x!==f)}};
 const proxy=(u,h)=>u&&u.startsWith(${JSON.stringify(this.origin)})?u:${JSON.stringify(this.origin)}+'__proxy_image?url='+encodeURIComponent(u||'')+'&headers='+encodeURIComponent(JSON.stringify(h||{}));
 window.qingye={initData:${this.initial || '{}'},callPlugin:(name,p={})=>rpc('callPlugin',name,p),invoke:(name,...a)=>rpc(name,...a),close:()=>rpc('close'),onMessage:f=>on('message',f),
 env:ns('env','info'),config:ns('config','get set'),kv:ns('kv','get set delete deletePrefix keys usage getMany setMany deleteMany'),secrets:ns('secrets','get set delete'),
 http:{get:(url,o={})=>rpc('http.request',{...o,url,method:'GET'}),post:(url,body,o={})=>rpc('http.request',{...o,url,body,method:'POST'}),request:o=>rpc('http.request',o),batch:(r,o)=>rpc('http.batch',r,o)},
 source:ns('source','list search exploreMenus explore openBook openSearch invalidate openRoute'),plugin:ns('plugin','openRoute'),reader:ns('reader','getBookContext getAnnotations addAnnotation deleteAnnotation invalidateContent'),
 audio:{player:{...ns('audio.player','play pause resume toggle stop seek seekBy next previous jumpTo setQueue setSpeed setTimer getState'),onStateChange:f=>on('audioState',f)},ambient:{...ns('audio.ambient','play setVolume setMasterVolume pause resume stop setFollowPrimary setTimer getState'),onStateChange:f=>on('ambientState',f)}},
 ui:{...ns('ui','toast openPanel setNavigation loginWeb verifyWeb copyText'),setTitle:title=>rpc('ui.setNavigation',{title}),onBack:f=>on('back',f),onRefresh:f=>on('refresh',f),onAction:f=>on('action',f),proxyImageUrl:proxy,proxyImageUrls:(a,h)=>a.map(u=>proxy(u,h))}};
 window.__QINGYE_INIT__=window.qingye.initData;
 const applyTheme=()=>{for(const [k,v] of Object.entries(${JSON.stringify(theme)}))document.documentElement.style.setProperty('--qy-'+k,v)};
 if(document.documentElement)applyTheme();else document.addEventListener('DOMContentLoaded',applyTheme,{once:true});})();`;
  }

  private async dispatch(ticket: number, name: string, raw: string): Promise<void> {
    let value = 'null';
    let error = '';
    try {
      const pack = this.pack;
      if (!this.active || !pack?.qy || !OpenPluginService.instance.packs.some(item => item.active && item.id === pack.id)) throw new Error('plugin_inactive');
      const args: Object[] = JSON.parse(raw);
      if (name === 'callPlugin') value = await OpenPluginService.instance.callQingye(pack.id, String(args[0]),
        JSON.stringify(args[1] ?? {}), (method: string, values: Object[]): Promise<string> => this.extension(method, values));
      else value = await QingyeRuntime.invoke(pack.id, pack.version, pack.qy, name, args,
        (method: string, values: Object[]): Promise<string> => this.extension(method, values));
    } catch (failure) { error = failure instanceof Error ? failure.message : 'plugin_request'; }
    if (this.active) this.controller.runJavaScript(`window.__qyReply(${ticket},${JSON.stringify(value)},${JSON.stringify(error)})`).catch((): void => {});
  }

  private async extension(name: string, args: Object[]): Promise<string> {
    if (name === 'source.openRoute') {
      if (String(args[0]) !== 'BookSource') return 'false';
      this.navStack.pushPathByName('ruleSources', null);
      return 'true';
    }
    if (name === 'plugin.openRoute') {
      if (String(args[0]) !== 'PluginManager') return 'false';
      const address = String(args[2] ?? '');
      if (this.pack?.id === KUNKUN_PLUGIN_ID && this.pack.qy && KUNKUN_DOWNLOAD_URL.test(address)) {
        QingyeRuntime.allowNetwork(this.pack.qy, address);
        RuleSourceImportQueue.plugins.open(this.navStack, address);
      } else {
        this.navStack.pushPathByName('pluginManagement', null);
      }
      return 'true';
    }
    if (name === 'ui.copyText') {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, String(args[0])));
      return 'true';
    }
    if (this.pack && name.startsWith('audio.player.')) return QingyeAudioHost.invoke(this.pack, name, args);
    if (this.pack && name.startsWith('audio.ambient.')) {
      const context = sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(this.getUIContext().getHostContext()!));
      return QingyeAmbientHost.invoke(this.pack, context, name, args);
    }
    if (name.startsWith('source.')) return this.sourceHost.invoke(this.navStack, name, args);
    if (this.pack?.qy && (name === 'ui.loginWeb' || name === 'ui.verifyWeb')) {
      return QingyeWebLogin.request(this.navStack, this.pack.qy, name, args[0]);
    }
    if (name === 'close') { this.navStack.pop(); return 'true'; }
    if (name === 'ui.toast') { this.getUIContext().getPromptAction().showToast({ message: String(args[0]) }); return 'null'; }
    if (name === 'ui.setNavigation') {
      const nav: QingyePanelNav = JSON.parse(JSON.stringify(args[0]));
      if (nav.title !== undefined) this.title = nav.title || this.route.title;
      if (nav.canGoBack !== undefined) this.canGoBack = nav.canGoBack;
      if (nav.actions !== undefined) this.navActions = nav.actions;
      return 'true';
    }
    if (name === 'ui.openPanel') {
      const spec: QingyePanelOpen = JSON.parse(JSON.stringify(args[0]));
      if (!this.assets.has(spec.panel) || !spec.panel.endsWith('.html')) throw new Error('plugin_panel');
      const route = new QingyePanelRoute();
      route.id = this.route.id; route.panel = spec.panel; route.title = spec.title || this.route.title;
      route.handler = spec.handler; route.input = JSON.stringify(spec.data ?? {});
      route.bookContext = this.route.bookContext;
      route.invalidateContent = this.route.invalidateContent;
      this.navStack.pushPathByName('qingyePanel', route);
      return 'true';
    }
    if (name === 'ui.postPanelMessage') {
      this.controller.runJavaScript('window.__qyEvent("message",' + JSON.stringify(args[0]) + ')').catch((): void => {});
      return 'true';
    }
    if (name === 'reader.getBookContext') return this.route.bookContext || 'null';
    if (name === 'reader.invalidateContent' && this.pack?.qy?.permissions.includes('reader.content') &&
      this.pack.qy.contributes['contentProcessor'] && this.route.invalidateContent) {
      const spec: Record<string, Object> = JSON.parse(JSON.stringify(args[0] ?? {}));
      const context: Record<string, Object> = JSON.parse(this.route.bookContext || '{}');
      return JSON.stringify(await this.route.invalidateContent(Number(spec['chapterIndex'] ?? context['chapterIndex'])));
    }
    throw new Error('plugin_method: ' + name);
  }

  private response(address: string): WebResourceResponse {
    const result = new WebResourceResponse();
    const path = address.startsWith(this.origin) ? address.slice(this.origin.length).split(/[?#]/)[0] : '';
    if (path === '__proxy_image') {
      result.setResponseIsReady(false);
      this.image(address, result);
      return result;
    }
    const bytes = this.assets.get(path);
    result.setResponseCode(bytes ? 200 : 403);
    result.setReasonMessage(bytes ? 'OK' : 'Forbidden');
    result.setResponseEncoding('utf-8');
    result.setResponseMimeType(this.mime(path));
    result.setResponseHeader([{ headerKey: 'Content-Security-Policy', headerValue: "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; media-src 'self'; font-src 'self'; connect-src 'none'; frame-src 'none'; form-action 'none'" }]);
    result.setResponseData(bytes ?? '');
    return result;
  }

  private mime(path: string): string {
    if (path.endsWith('.html')) return 'text/html';
    if (path.endsWith('.js')) return 'text/javascript';
    if (path.endsWith('.css')) return 'text/css';
    if (path.endsWith('.svg')) return 'image/svg+xml';
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    if (path.endsWith('.webp')) return 'image/webp';
    if (path.endsWith('.gif')) return 'image/gif';
    if (path.endsWith('.wav')) return 'audio/wav';
    if (path.endsWith('.mp3')) return 'audio/mpeg';
    if (path.endsWith('.json')) return 'application/json';
    return 'application/octet-stream';
  }

  private async image(address: string, result: WebResourceResponse): Promise<void> {
    const client = rcp.createSession();
    try {
      const params = url.URL.parseURL(address).params;
      const target = params.get('url') ?? '';
      if (!this.pack?.qy) throw new Error('plugin_inactive');
      QingyeRuntime.allowNetwork(this.pack.qy, target);
      const headers: Record<string, string> = JSON.parse(params.get('headers') ?? '{}');
      const req = new rcp.Request(target, 'GET', headers);
      req.configuration = { transfer: { autoRedirect: false, timeout: { connectMs: 15000, transferMs: 15000 } },
        security: { remoteValidation: 'system' } };
      const reply = await client.fetch(req);
      if (reply.statusCode !== 200 || !reply.body || reply.body.byteLength > 16 * 1024 * 1024) throw new Error('plugin_image');
      const bytes = new Uint8Array(reply.body);
      const mime = bytes[0] === 0xff && bytes[1] === 0xd8 ? 'image/jpeg' : bytes[0] === 0x89 && bytes[1] === 0x50 ? 'image/png' :
        bytes[0] === 0x47 && bytes[1] === 0x49 ? 'image/gif' : bytes[0] === 0x52 && bytes[1] === 0x49 ? 'image/webp' : '';
      if (!mime) throw new Error('plugin_image');
      result.setResponseCode(200); result.setReasonMessage('OK');
      result.setResponseMimeType(mime); result.setResponseData(reply.body);
    } catch (_error) { result.setResponseCode(403); result.setReasonMessage('Forbidden'); result.setResponseData(''); }
    finally { client.close(); result.setResponseIsReady(true); }
  }

  private back(): void {
    if (this.canGoBack) this.controller.runJavaScript('window.__qyEvent("back",null)').catch((): void => {});
    else this.navStack.pop();
  }

  build() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle }) { SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24) }
          .width(40).height(40).backgroundColor(Color.Transparent).onClick((): void => this.back())
        Text(this.title).fontSize(AppFont.Title).fontColor(AppTheme.TextPrimary).layoutWeight(1).maxLines(1)
        if (this.navActions.length > 0) {
          ForEach(this.navActions, (action: QingyePanelNavAction) => {
            Button(action.label).backgroundColor(Color.Transparent).fontColor(AppColor.Brand)
              .onClick((): void => { this.controller.runJavaScript('window.__qyEvent("action",' + JSON.stringify(action.id) + ')').catch((): void => {}); })
          }, (action: QingyePanelNavAction): string => action.id)
        } else {
          Button($r('app.string.common_retry')).backgroundColor(Color.Transparent).fontColor(AppColor.Brand)
            .onClick((): void => { this.controller.runJavaScript('window.__qyEvent("refresh",null)').catch((): void => {}); })
        }
      }.width('100%').padding({ top: WindowUtils.getStatusBarHeightVp() })
      if (this.ready) {
        Web({ src: this.origin + this.route.panel, controller: this.controller, incognitoMode: true })
          .width('100%').layoutWeight(1).javaScriptAccess(true).domStorageAccess(false).fileAccess(false)
          .darkMode(AppAppearance.current.darkMode ? WebDarkMode.On : WebDarkMode.Off).forceDarkAccess(false)
          .backgroundColor(AppTheme.SettingsBackground)
          .databaseAccess(false).mixedMode(MixedMode.None)
          .javaScriptProxy({ object: this.bridge, name: 'qyHost', methodList: ['request'], controller: this.controller })
          .javaScriptOnDocumentStart([{ script: this.script(), scriptRules: ['https://plugin.qingye.local'] }])
          .onInterceptRequest((event): WebResourceResponse => this.response(event?.request.getRequestUrl() ?? ''))
          .onLoadIntercept((event): boolean => event?.data.getRequestUrl() !== this.origin + this.route.panel)
      } else if (this.failed) {
        Text($r('app.string.comic_plugin_operation_error')).fontColor(AppTheme.TextSecondary)
        Button($r('app.string.common_retry')).backgroundColor(AppColor.Brand).onClick((): void => { this.load(); })
      } else {
        LoadingProgress().width(36).height(36).color(AppColor.Brand)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.SettingsBackground)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

import { webview } from '@kit.ArkWeb';
import { QingyeWebLoginRoute, QingyeWebLoginResult } from '../service/QingyeWebLogin';
import { QingyeRuntime } from '../service/QingyeRuntime';
import { LocalRuleWebSession } from '../service/rulesource/LocalRuleWebSession';
import { AppColor, AppFont, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
export struct QingyeWebLoginPage {
  @Require @Param navStack: NavPathStack;
  @Require @Param route: QingyeWebLoginRoute;
  @Local ready: boolean = false;
  @Local loading: boolean = true;
  @Local address: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();
  private lease: number = 0;
  private alive: boolean = true;
  private finished: boolean = false;

  aboutToAppear(): void { this.prepare(); }

  aboutToDisappear(): void {
    this.alive = false;
    this.release();
    if (!this.finished) {
      this.finished = true;
      this.route.resolve(this.route.verify ? '""' : JSON.stringify(new QingyeWebLoginResult()));
    }
  }

  private async prepare(): Promise<void> {
    const lease = await LocalRuleWebSession.acquire(60000);
    if (!this.alive) { LocalRuleWebSession.release(lease); return; }
    this.lease = lease;
    this.address = this.route.spec.url;
    this.ready = true;
  }

  private release(): void {
    if (this.lease === 0) return;
    try { this.controller.stop(); webview.WebCookieManager.clearAllCookiesSync(true); }
    catch (_error) {}
    finally { LocalRuleWebSession.release(this.lease); this.lease = 0; }
  }

  private allowed(address: string): boolean {
    if (address === 'about:blank') return true;
    try { QingyeRuntime.allowNetwork(this.route.manifest, address); return true; }
    catch (_error) { return false; }
  }

  private async pageEnded(address: string): Promise<void> {
    this.address = address;
    this.loading = false;
    if (!this.route.verify) return;
    const spec = this.route.spec;
    if (spec.callbackUrlPrefix && address.startsWith(spec.callbackUrlPrefix)) await this.complete();
    else if (spec.waitForSelector) {
      const matched = await this.controller.runJavaScript('Boolean(document.querySelector(' + JSON.stringify(spec.waitForSelector) + '))');
      if (matched === 'true') await this.complete();
    }
  }

  private async complete(): Promise<void> {
    if (this.finished || !this.ready || this.loading) return;
    this.loading = true;
    try {
      let result: string;
      if (this.route.verify) {
        result = await this.controller.runJavaScript('document.documentElement.outerHTML.slice(0,524288)');
      } else {
        const reply = new QingyeWebLoginResult();
        reply.completed = true;
        reply.url = this.address;
        const names = this.route.spec.cookieNames ?? [];
        const header = webview.WebCookieManager.fetchCookieSync(this.route.spec.cookieUrl ?? this.route.spec.url, true);
        for (const part of header.split(';')) {
          const split = part.indexOf('=');
          const key = part.slice(0, split).trim();
          if (split > 0 && names.includes(key)) reply.cookies[key] = part.slice(split + 1).trim();
        }
        const keys = this.route.spec.storageKeys ?? [];
        const script = 'JSON.stringify(Object.fromEntries(' + JSON.stringify(keys) +
          '.map(k=>[k,(localStorage.getItem(k)||sessionStorage.getItem(k)||"").slice(0,8192)])))';
        const raw = await this.controller.runJavaScript(script);
        const decoded: string = raw.startsWith('"') ? JSON.parse(raw) : raw;
        reply.storage = JSON.parse(decoded);
        result = JSON.stringify(reply);
      }
      this.finished = true;
      this.release();
      this.navStack.pop();
      this.route.resolve(result);
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    } finally { this.loading = false; }
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle }) { SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22) }
          .width(40).height(40).backgroundColor(Color.Transparent).onClick((): void => { this.navStack.pop(); })
        Column() {
          Text(this.route.spec.title ?? $r('app.string.jtp_account')).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary)
          Text(this.address).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary).maxLines(1)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button($r('app.string.common_done')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
          .enabled(this.ready && !this.loading).onClick((): void => { this.complete(); })
      }.width('100%').padding({ top: WindowUtils.getStatusBarHeightVp() })
      if (this.ready) {
        Web({ src: '', controller: this.controller, incognitoMode: true })
          .width('100%').layoutWeight(1).javaScriptAccess(true).domStorageAccess(true).fileAccess(false)
          .databaseAccess(false).mixedMode(MixedMode.None).multiWindowAccess(false)
          .onControllerAttached((): void => {
            webview.WebCookieManager.clearAllCookiesSync(true);
            this.controller.loadUrl(this.route.spec.url);
          })
          .onOverrideUrlLoading((request: WebResourceRequest): boolean => !this.allowed(request.getRequestUrl()))
          .onPageBegin((): void => { this.loading = true; })
          .onPageEnd((event): void => { if (event?.url !== 'about:blank') this.pageEnded(event?.url ?? this.address); })
      } else {
        LoadingProgress().width(32).height(32).color(AppColor.Brand)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.SettingsBackground)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

import { AppLocale } from '../utils/AppLocale';
import { webview } from '@kit.ArkWeb';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { LocalRuleWebSession } from '../service/rulesource/LocalRuleWebSession';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
export struct OpenPluginAccountPage {
  @Require @Param navStack: NavPathStack;
  @Require @Param pluginId: string;
  @Local loading: boolean = false;
  @Local showingWeb: boolean = false;
  @Local message: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();
  private lease: number = 0;
  private alive: boolean = false;

  private pack(): OpenPack | undefined {
    return OpenPluginService.instance.packs.find((item: OpenPack): boolean => item.id === this.pluginId);
  }

  private loggedIn(): boolean {
    return OpenPluginService.instance.accountCookie(this.pluginId).length > 0;
  }

  aboutToAppear(): void { this.alive = true; }

  aboutToDisappear(): void {
    this.alive = false;
    this.closeWeb();
  }

  private closeWeb(): void {
    if (this.lease > 0) {
      try {
        this.controller.stop();
        webview.WebCookieManager.clearAllCookiesSync(true);
      } catch (_error) {
      }
      LocalRuleWebSession.release(this.lease);
      this.lease = 0;
    }
    this.showingWeb = false;
    this.loading = false;
  }

  private async login(): Promise<void> {
    const account = this.pack()?.account;
    if (!account || this.loading) return;
    this.loading = true;
    this.message = '';
    try {
      const lease = await LocalRuleWebSession.acquire(60000);
      if (!this.alive) {
        LocalRuleWebSession.release(lease);
        return;
      }
      this.lease = lease;
      this.showingWeb = true;
    } catch (_error) {
      this.loading = false;
      this.message = AppLocale.text($r('app.string.jtp_account_open_failed'));
    }
  }

  private async complete(): Promise<void> {
    const account = this.pack()?.account;
    if (!account || !this.showingWeb) return;
    const rawCookie = webview.WebCookieManager.fetchCookieSync(account.cookieUrl, true) || '';
    const cookie = this.filterCookie(rawCookie, account.cookieNames);
    if (cookie.length === 0) {
      this.message = AppLocale.text($r('app.string.jtp_account_pending'));
      return;
    }
    try { await OpenPluginService.instance.saveAccountCookie(this.pluginId, cookie); }
    catch (_error) { this.message = AppLocale.text($r('app.string.comic_plugin_operation_error')); return; }
    this.message = AppLocale.text($r('app.string.jtp_account_saved'));
    this.closeWeb();
  }

  private filterCookie(raw: string, names: string[]): string {
    if (names.length === 0) return raw;
    const allowed: string[] = [];
    for (const part of raw.split(';')) {
      const pair = part.trim();
      const index = pair.indexOf('=');
      if (index <= 0) continue;
      const name = pair.slice(0, index).trim();
      if (names.includes(name)) allowed.push(pair);
    }
    return allowed.join('; ');
  }

  private async logout(): Promise<void> {
    try { await OpenPluginService.instance.clearAccountCookie(this.pluginId); }
    catch (_error) { this.message = AppLocale.text($r('app.string.comic_plugin_operation_error')); return; }
    this.message = AppLocale.text($r('app.string.jtp_account_cleared'));
  }

  build() {
    Column() {
      Row({ space: AppSpace.Sm }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
        }.width(40).height(40).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.common_back')).onClick((): void => { this.navStack.pop(); })
        Text(this.pack()?.name ?? '').fontSize(AppFont.Title).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TextPrimary).layoutWeight(1).maxLines(1)
      }.width('100%').padding({ left: AppSpace.Sm, right: AppSpace.Md,
        top: WindowUtils.getStatusBarHeightVp() + AppSpace.Sm, bottom: AppSpace.Sm })
      if (!this.showingWeb) {
        Column({ space: AppSpace.Md }) {
          Text(this.loggedIn() ? $r('app.string.jtp_account_logged_in') : $r('app.string.jtp_account_logged_out')).fontSize(AppFont.BodyL)
            .fontColor(AppTheme.TextPrimary).width('100%')
          if (this.message) Text(this.message).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
          Button(this.loggedIn() ? $r('app.string.jtp_account_again') : $r('app.string.jtp_account_sign_in')).width('100%').height(46)
            .fontColor(AppColor.OnBrand).backgroundColor(AppColor.Brand)
            .enabled(!this.loading).onClick((): void => { this.login(); })
          if (this.loggedIn()) {
            Button($r('app.string.jtp_account_sign_out')).width('100%').height(46).fontColor(AppColor.Brand)
              .backgroundColor(SecondaryPageTheme.surface()).onClick((): void => { this.logout(); })
          }
        }.width('100%').padding(AppSpace.Md).backgroundColor(SecondaryPageTheme.surface())
          .borderRadius(AppRadius.Lg)
      } else {
        Web({ src: '', controller: this.controller, incognitoMode: true })
          .width('100%').layoutWeight(1).javaScriptAccess(true).domStorageAccess(true)
          .fileAccess(false).databaseAccess(false).geolocationAccess(false).mixedMode(MixedMode.None)
          .onControllerAttached((): void => {
            const account = this.pack()?.account;
            if (!account) return;
            webview.WebCookieManager.clearAllCookiesSync(true);
            this.controller.loadUrl(account.loginUrl);
          })
          .onPageBegin((): void => { this.loading = true; })
          .onPageEnd((): void => { this.loading = false; })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            const url = event.data.getRequestUrl();
            return url.startsWith('https://') === false;
          })
        if (this.message) Text(this.message).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
        Button($r('app.string.jtp_account_finish')).width('calc(100% - 32vp)').height(46).margin({ left: 16, right: 16, bottom: 16 })
          .fontColor(AppColor.OnBrand).backgroundColor(AppColor.Brand).onClick((): void => { this.complete(); })
      }
    }.width('100%').height('100%').backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground))
  }
}

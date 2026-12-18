import { webview } from '@kit.ArkWeb';
import { WebArticleRuntime } from '../service/webarticle/WebArticleRuntime';

/** 网页阅读模式使用的隐身 ArkWeb 宿主，只负责加载与回传页面事件。 */
@ComponentV2
export struct WebArticleHost {
  private controller: webview.WebviewController = new webview.WebviewController();
  private attachRetryId: number = -1;
  private disappearing: boolean = false;

  aboutToAppear(): void {
    this.disappearing = false;
    this.scheduleAttachFallback(0);
  }

  aboutToDisappear(): void {
    this.disappearing = true;
    if (this.attachRetryId >= 0) clearTimeout(this.attachRetryId);
    this.attachRetryId = -1;
    WebArticleRuntime.get().detach(this.controller);
  }

  private attachRuntime(): void {
    if (this.disappearing) return;
    if (this.attachRetryId >= 0) clearTimeout(this.attachRetryId);
    this.attachRetryId = -1;
    WebArticleRuntime.get().attach(this.controller);
  }

  private scheduleAttachFallback(attempt: number): void {
    if (this.disappearing) return;
    this.attachRetryId = setTimeout((): void => {
      if (this.disappearing) return;
      try {
        // getWebId 成功说明控制器已关联到 Web 组件，用于补齐部分隐藏节点的回调缺失。
        this.controller.getWebId();
        this.attachRuntime();
        return;
      } catch (_error) {}
      if (attempt < 100) this.scheduleAttachFallback(attempt + 1);
    }, attempt === 0 ? 0 : 100);
  }

  build() {
    if (canIUse('SystemCapability.Web.Webview.Core')) {
      Web({ src: 'about:blank', controller: this.controller, incognitoMode: true })
        .width(1)
        .height(1)
        .opacity(0.01)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .mixedMode(MixedMode.All)
        .onlineImageAccess(true)
        .onControllerAttached((): void => { this.attachRuntime(); })
        .onPageEnd((event: OnPageEndEvent): void => {
          WebArticleRuntime.get().onPageEnd(this.controller, event?.url ?? '');
        })
    }
  }
}

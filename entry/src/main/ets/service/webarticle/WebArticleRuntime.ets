import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { WebArticleBlock, WebArticleDocument } from '../../model/WebArticle';
import { LocalRuleWebSession } from '../rulesource/LocalRuleWebSession';
import { AppLocale } from '../../utils/AppLocale';

const ATTACH_TIMEOUT_MS: number = 12000;
const PAGE_TIMEOUT_MS: number = 30000;
const SCRIPT_TIMEOUT_MS: number = 20000;
const SETTLE_MS: number = 700;

class WebArticleWakeup {
  resolve: (value: boolean) => void = (_value: boolean): void => {};
}

/** 单任务网页抽取：加载目标页、注入自包含脚本、回传有界 JSON。 */
export class WebArticleRuntime {
  private static instance: WebArticleRuntime | null = null;
  private controller: webview.WebviewController | null = null;
  private attached: boolean = false;
  private active: boolean = false;
  private token: number = 0;
  private waitingPage: boolean = false;
  private pageResolve: ((url: string) => void) | null = null;
  private pageTimer: number = -1;
  private taskResolve: ((value: WebArticleDocument) => void) | null = null;
  private taskReject: ((error: Error) => void) | null = null;
  private phase: ((text: string) => void) | null = null;
  private lease: number = 0;
  private script: string = '';
  private attachWaiters: WebArticleWakeup[] = [];

  static get(): WebArticleRuntime {
    if (WebArticleRuntime.instance === null) WebArticleRuntime.instance = new WebArticleRuntime();
    return WebArticleRuntime.instance;
  }

  isActive(): boolean { return this.active; }

  attach(controller: webview.WebviewController): void {
    this.controller = controller;
    this.attached = true;
    const waiters = this.attachWaiters;
    this.attachWaiters = [];
    for (const waiter of waiters) waiter.resolve(true);
  }

  detach(controller: webview.WebviewController): void {
    if (this.controller !== controller) return;
    this.controller = null;
    this.attached = false;
    this.releasePageWait();
    if (this.active) this.fail(new Error(AppLocale.text($r('app.string.web_article_error_closed'))));
  }

  onPageEnd(controller: webview.WebviewController, url: string): void {
    if (this.controller !== controller || !this.waitingPage) return;
    this.waitingPage = false;
    if (this.pageTimer >= 0) clearTimeout(this.pageTimer);
    this.pageTimer = -1;
    const resolve = this.pageResolve;
    this.pageResolve = null;
    if (resolve !== null) resolve(url);
  }

  extract(context: common.Context, url: string, onPhase: (text: string) => void): Promise<WebArticleDocument> {
    if (this.active) return Promise.reject(new Error(AppLocale.text($r('app.string.web_article_error_busy'))));
    this.active = true;
    this.token++;
    const token = this.token;
    this.phase = onPhase;
    return new Promise<WebArticleDocument>((resolve: (value: WebArticleDocument) => void,
      reject: (error: Error) => void): void => {
      this.taskResolve = resolve;
      this.taskReject = reject;
      this.run(context, url, token).catch((error: Error): void => this.fail(error));
    });
  }

  cancel(): void {
    if (!this.active) return;
    this.token++;
    const controller = this.controller;
    if (controller !== null) {
      try { controller.stop(); } catch (_error) {}
    }
    this.fail(new Error(AppLocale.text($r('app.string.web_article_error_cancelled'))));
  }

  private report(text: string): void {
    const phase = this.phase;
    if (phase !== null) phase(text);
  }

  private ensureRunning(token: number): void {
    if (!this.active || token !== this.token) throw new Error(AppLocale.text($r('app.string.web_article_error_cancelled')));
  }

  private async run(context: common.Context, url: string, token: number): Promise<void> {
    try {
      this.report(AppLocale.text($r('app.string.web_article_phase_open')));
      this.lease = await LocalRuleWebSession.acquire(20000);
      this.ensureRunning(token);
      const ready = await this.waitAttached(token);
      this.ensureRunning(token);
      if (!ready) throw new Error(AppLocale.text($r('app.string.web_article_error_engine')));
      if (this.script.length === 0) {
        const bytes = await context.resourceManager.getRawFileContent('web_article_extract.js');
        this.script = util.TextDecoder.create('utf-8').decodeToString(bytes);
      }
      this.ensureRunning(token);
      this.report(AppLocale.text($r('app.string.web_article_phase_load')));
      const page = this.waitPage();
      const controller = this.controller;
      if (controller === null) throw new Error(AppLocale.text($r('app.string.web_article_error_engine')));
      controller.loadUrl(url);
      await page;
      this.ensureRunning(token);
      await this.sleep(SETTLE_MS);
      this.ensureRunning(token);
      this.report(AppLocale.text($r('app.string.web_article_phase_extract')));
      const active = this.controller;
      if (active === null) throw new Error(AppLocale.text($r('app.string.web_article_error_engine')));
      const raw = await this.withTimeout(active.runJavaScript(this.script), SCRIPT_TIMEOUT_MS, AppLocale.text($r('app.string.web_article_error_timeout')));
      this.ensureRunning(token);
      this.finish(this.parse(raw));
    } catch (error) {
      this.fail(error instanceof Error ? error : new Error(String(error)));
    }
  }

  private parse(raw: string): WebArticleDocument {
    const text = this.unwrap(raw);
    const article: WebArticleDocument = JSON.parse(text);
    if (!article.ok) throw new Error(AppLocale.text($r('app.string.web_article_error_mode')));
    const blocks: WebArticleBlock[] = [];
    for (const block of article.blocks) {
      if (block.kind === 'image') {
        if (block.image.startsWith('http://') || block.image.startsWith('https://')) blocks.push(block);
      } else if (block.text.trim().length > 0) {
        blocks.push(block);
      }
    }
    if (blocks.length === 0) throw new Error(AppLocale.text($r('app.string.web_article_error_empty')));
    article.blocks = blocks;
    if (article.title.trim().length === 0) article.title = article.site;
    return article;
  }

  private unwrap(raw: string): string {
    const value = String(raw || '');
    if (value.startsWith('"') && value.endsWith('"')) {
      try { return String(JSON.parse(value)); } catch (_error) { return value; }
    }
    return value;
  }

  private waitAttached(token: number): Promise<boolean> {
    if (this.attached && this.controller !== null) return Promise.resolve(true);
    return new Promise<boolean>((resolve: (value: boolean) => void): void => {
      const waiter = new WebArticleWakeup();
      waiter.resolve = (value: boolean): void => resolve(value);
      this.attachWaiters.push(waiter);
      setTimeout((): void => {
        const index = this.attachWaiters.indexOf(waiter);
        if (index >= 0) {
          this.attachWaiters.splice(index, 1);
          resolve(false);
        }
      }, ATTACH_TIMEOUT_MS);
      if (token !== this.token) resolve(false);
    });
  }

  private waitPage(): Promise<string> {
    this.waitingPage = true;
    return new Promise<string>((resolve: (url: string) => void): void => {
      this.pageResolve = resolve;
      this.pageTimer = setTimeout((): void => {
        this.pageTimer = -1;
        this.waitingPage = false;
        this.pageResolve = null;
        resolve('');
      }, PAGE_TIMEOUT_MS);
    });
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, ms);
    });
  }

  private withTimeout<T>(task: Promise<T>, ms: number, message: string): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void, reject: (error: Error) => void): void => {
      let settled = false;
      const timer = setTimeout((): void => {
        if (settled) return;
        settled = true;
        reject(new Error(message));
      }, ms);
      task.then((value: T): void => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve(value);
      }).catch((error: Error): void => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        reject(error);
      });
    });
  }

  private finish(document: WebArticleDocument): void {
    if (!this.active) return;
    const resolve = this.taskResolve;
    this.cleanup();
    if (resolve !== null) resolve(document);
  }

  private fail(error: Error): void {
    if (!this.active) return;
    this.token++;
    const reject = this.taskReject;
    this.cleanup();
    if (reject !== null) reject(error);
  }

  private cleanup(): void {
    this.active = false;
    this.taskResolve = null;
    this.taskReject = null;
    this.phase = null;
    this.waitingPage = false;
    if (this.pageTimer >= 0) clearTimeout(this.pageTimer);
    this.pageTimer = -1;
    this.pageResolve = null;
    const lease = this.lease;
    this.lease = 0;
    if (lease !== 0) {
      const released = lease;
      setTimeout((): void => LocalRuleWebSession.release(released), 0);
    }
    const controller = this.controller;
    if (controller !== null) {
      try { controller.loadUrl('about:blank'); } catch (_error) {}
    }
  }

  private releasePageWait(): void {
    if (this.pageTimer >= 0) clearTimeout(this.pageTimer);
    this.pageTimer = -1;
    this.waitingPage = false;
    this.pageResolve = null;
  }
}

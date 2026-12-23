import { LocalImportRouteParams } from '../../utils/FileOpenRouting';

/** 外部文件请求独立于页面参数，页面复用和首次加载均保留待导入的 URI。 */
@ObservedV2
export class RuleSourceImportQueue {
  private static instance: RuleSourceImportQueue = new RuleSourceImportQueue();
  static readonly plugins: RuleSourceImportQueue = new RuleSourceImportQueue('pluginManagement');
  private readonly destination: string;

  constructor(destination: string = 'ruleSources') {
    this.destination = destination;
  }

  @Trace revision: number = 0;
  private requests: LocalImportRouteParams[] = [];
  private consuming: boolean = false;

  static getInstance(): RuleSourceImportQueue {
    return RuleSourceImportQueue.instance;
  }

  open(navStack: NavPathStack, uri: string, fileType: string = ''): void {
    if (uri.length === 0) return;
    const indexes = navStack.getIndexByName(this.destination);
    // 保留最近的管理页；兼容已经积累的重复页面，不清空其他页面。
    if (indexes.length > 1) navStack.removeByIndexes(indexes.slice(0, -1));
    this.requests.push(new LocalImportRouteParams(uri, fileType));
    this.revision++;
    if (indexes.length > 0) {
      navStack.moveToTop(this.destination, false);
    } else {
      navStack.pushPathByName(this.destination, null, false);
    }
  }

  take(): string | undefined {
    return this.takeRequest()?.uri;
  }

  takeRequest(): LocalImportRouteParams | undefined {
    return this.requests.shift();
  }

  hasPending(): boolean {
    return this.requests.length > 0;
  }

  tryBegin(): boolean {
    if (this.consuming) return false;
    this.consuming = true;
    return true;
  }

  finish(): void {
    this.consuming = false;
    if (this.hasPending()) this.revision++;
  }
}


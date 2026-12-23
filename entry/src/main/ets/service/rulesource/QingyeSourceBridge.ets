import { transformText } from 'libhsda_core.so';
import { LocalRuleSource } from '../../model/LocalRuleSource';
import { BookInfo, SearchResult, TocItem } from '../../model/BookSource';
import { LocalRuleControl, LocalRuleExploreResult, LocalRulePanel } from '../../model/LocalRulePanel';
import { LocalRuleContentResult } from './LocalRuleRuntimeTypes';
import { OpenPluginService } from '../OpenPluginService';

class QingyeSourceInput {
  keyword: string = '';
  page: number = 1;
  url: string = '';
  bookUrl: string = '';
  tocUrl: string = '';
  chapterUrl: string = '';
  variable: string = '';
  intent: string = 'open';
}

class QingyeSourceOutput {
  stage: string;
  sourceUrl: string;
  sourceName: string;
  mediaType: string;
  value: Object;
  address: string;
  constructor(source: LocalRuleSource, stage: string, value: Object, input: QingyeSourceInput) {
    this.stage = stage; this.sourceUrl = source.bookSourceUrl; this.sourceName = source.bookSourceName;
    this.mediaType = source.isAudio() ? 'audio' : source.isComic() ? 'comic' : 'text';
    this.value = value; this.address = input.url || input.bookUrl;
  }
}

class QingyeSourceMenu {
  title: string = '';
  url?: string;
  target?: string;
  group?: string;
}

export class QingyeSourceBridge {
  private static async invoke(source: LocalRuleSource, stage: string, args: QingyeSourceInput): Promise<string> {
    const raw = await OpenPluginService.instance.qingyeSource(source.bookSourceUrl, stage, JSON.stringify(args));
    return transformText(JSON.stringify(new QingyeSourceOutput(source, stage, JSON.parse(raw), args)), 16);
  }

  static async search(source: LocalRuleSource, keyword: string, page: number): Promise<SearchResult[]> {
    const input = new QingyeSourceInput(); input.keyword = keyword; input.page = page;
    const result: LocalRuleExploreResult = JSON.parse(await QingyeSourceBridge.invoke(source, 'search', input));
    return result.books;
  }

  static async explore(source: LocalRuleSource, address: string, page: number): Promise<LocalRuleExploreResult> {
    const input = new QingyeSourceInput(); input.url = address; input.page = page;
    return JSON.parse(await QingyeSourceBridge.invoke(source, 'explore', input));
  }

  static async panel(source: LocalRuleSource): Promise<LocalRulePanel> {
    const panel = new LocalRulePanel();
    const entries: QingyeSourceMenu[] = JSON.parse(await OpenPluginService.instance.qingyeSource(source.bookSourceUrl, 'exploreMenus', '{}'));
    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      const control = new LocalRuleControl();
      control.id = String(index); control.title = entry.title; control.url = entry.url ?? entry.target ?? '';
      control.group = entry.group ?? ''; control.type = control.url ? 'button' : 'group';
      panel.entries.push(control);
    }
    return panel;
  }

  static async detail(source: LocalRuleSource, address: string, variables: Record<string, string>): Promise<BookInfo> {
    const input = new QingyeSourceInput(); input.bookUrl = address; input.variable = variables['variable'] ?? '';
    return JSON.parse(await QingyeSourceBridge.invoke(source, 'detail', input));
  }

  static async toc(source: LocalRuleSource, address: string, variables: Record<string, string>): Promise<TocItem[]> {
    const input = new QingyeSourceInput(); input.bookUrl = variables['qyBookUrl'] || address;
    input.tocUrl = address; input.variable = variables['variable'] ?? '';
    return JSON.parse(await QingyeSourceBridge.invoke(source, 'toc', input));
  }

  static async content(source: LocalRuleSource, address: string, variables: Record<string, string>): Promise<LocalRuleContentResult> {
    const input = new QingyeSourceInput(); input.chapterUrl = address; input.bookUrl = variables['qyBookUrl'] ?? '';
    input.variable = variables['variable'] ?? '';
    return JSON.parse(await QingyeSourceBridge.invoke(source, 'content', input));
  }
}

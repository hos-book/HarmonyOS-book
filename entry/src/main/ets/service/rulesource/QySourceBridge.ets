import { LightSourceRequest } from './light/LightSourceRequestPolicy';
import { transformText } from 'libhsda_core.so';
import { LocalRuleSource } from '../../model/LocalRuleSource';
import { QyPluginService, QySource } from '../QyPluginService';

export class QySourceRequest {
  sourceId: string = '';
  sourceKey: string = '';
  mediaType: string = '';
  keyword: string = '';
  page: number = 1;
  url: string = '';
  bookUrl: string = '';
  tocUrl: string = '';
  chapterUrl: string = '';
  variable?: Object;
}

export class QySourceBridge {
  static descriptor(item: QySource): LocalRuleSource {
    const source = LocalRuleSource.descriptor(item.id, item.name);
    source.engine = 'qyplugin';
    source.bookSourceType = item.sourceType;
    source.bookSourceGroup = item.group ?? '';
    source.searchUrl = item.handlers['search'] ?? '';
    source.enabledExplore = item.hasExplore;
    source.exploreUrl = item.handlers['exploreMenus'] ?? '';
    source.rawSourceJson = JSON.stringify({ bookSourceUrl: item.id, bookSourceName: item.name,
      bookSourceType: item.sourceType, pluginVersion: QyPluginService.instance.pack(item.pluginId).version });
    return source;
  }

  static resolve(url: string): LocalRuleSource | undefined {
    const item = QyPluginService.instance.sources.find((s: QySource): boolean => s.id === url);
    return item ? QySourceBridge.descriptor(item) : undefined;
  }

  static async run(url: string, action: string, address: string = '', page: number = 1,
    variables: Record<string, string> = {}, task?: LightSourceRequest): Promise<string> {
    if (task?.isCancelled()) throw new Error('plugin_cancelled');
    const service = QyPluginService.instance;
    const source = service.sources.find((s: QySource): boolean => s.id === url);
    if (!source) throw new Error('plugin_inactive');
    if (!source.handlers[action]) {
      if (action === 'detail') return 'null';
      throw new Error('plugin_request');
    }
    const request = new QySourceRequest();
    request.sourceId = request.sourceKey = source.sourceId;
    request.mediaType = source.mediaType;
    request.page = page;
    if (action === 'search') request.keyword = address;
    request.url = address;
    if (action === 'detail' || action === 'toc') request.tocUrl = address;
    request.bookUrl = variables['qyBookUrl'] ?? request.tocUrl;
    if (action === 'content') request.chapterUrl = address;
    if (variables['qyVariable']) request.variable = JSON.parse(variables['qyVariable']);
    const result = await service.invoke(source.pluginId, source.handlers[action], JSON.stringify(request));
    if (task?.isCancelled()) throw new Error('plugin_cancelled');
    return transformText(JSON.stringify({ source, request, action, result: JSON.parse(result) }), 15);
  }
}

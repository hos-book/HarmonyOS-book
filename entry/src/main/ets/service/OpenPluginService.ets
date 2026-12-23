import { fileIo } from '@kit.CoreFileKit';
import { emitter } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { ReadingAccount } from './ReadingAccount';
import { Book } from '../model/Book';
import { HttpClient, HttpRequestOptions } from './http/HttpClient';
import { CharsetCodec } from '../utils/CharsetCodec';
import { ReaderCommentMessages, ReaderParagraphComment } from '../model/ReaderComment';
import { LightReaderCommentDocument } from './rulesource/light/LightReaderCommentDocument';
import { CaptionCue, MediaVersion } from '../model/PluginMedia';
import { http } from '@kit.NetworkKit';
import { transformText } from 'libhsda_core.so';
import { LocalRuleQuickJsRequest, LocalRuleQuickJsRuntime } from './rulesource/LocalRuleQuickJsRuntime';
import { QingyeManifest, QingyeSource, QingyeReaderContext, QingyeProcessor, QingyeInteraction, QingyePanelRoute, QingyeReaderEvents, QingyeReaderAction } from '../model/QingyePlugin';
import { QingyeHostExtension, QingyeRuntime } from './QingyeRuntime';
import { EpubArchive } from './text/EpubArchive';
import { PluginFilePicker } from './PluginFilePicker';
import { util } from '@kit.ArkTS';
import { LocalRuleSource, LocalRuleSourceType } from '../model/LocalRuleSource';
import { LocalRuleSourceRepository } from './rulesource/LocalRuleSourceRepository';
import { LocalRuleSourceImportService } from './rulesource/LocalRuleSourceImportService';
import { SourceDataService } from './SourceDataService';
import { EVT_HOME_SOURCE_CHANGED } from './PreferenceService';
import { ReaderCommentChapter } from '../model/ReaderComment';
import { ReaderCommentContent } from './text/ReaderCommentContent';
import { ReaderActionMarker } from './rulesource/light/upstream/core/book/ReaderActionMarker';

export const EVT_OPEN_PLUGINS_CHANGED: string = 'app.open.plugins.changed';

export class OpenPack {
  qy?: QingyeManifest;
  id: string = '';
  name: string = '';
  version: string = '';
  capabilities: string[] = [];
  script: string = '';
  active: boolean = false;
  host: string = '';
  commentHosts?: string[];
  storage: boolean = false;
  data: string = '';
}

export class PluginInput {
  author: string = '';
  bookUrl: string = '';
  chapterUrl: string = '';
  capability: string = '';
  action: string = 'home';
  query: string = '';
  book: string = '';
  chapter: string = '';
  chapterIndex: number = 0;
  offset: number = 0;
}

export class PluginRoute {
  id: string;
  input: PluginInput;
  constructor(id: string, input: PluginInput) {
    this.id = id;
    this.input = input;
  }
}

export class PluginNode {
  cover: string = '';
  badge: string = '';
  color: string = '';
  background: string = '';
  radius: number = 12;
  fontSize: number = 16;
  coverWidth: number = 64;
  ratio: number = 0.72;
  artist: string = '';
  album: string = '';
  cues: CaptionCue[] = [];
  versions: MediaVersion[] = [];
  id: string = '';
  type: string = '';
  text: string = '';
  detail: string = '';
  target: string = '';
}

export class PluginLayout {
  title: string = '';
  background: string = '';
  columns: number = 1;
  gap: number = 10;
  children: PluginNode[] = [];
}

class CommentHttpCall {
  host: string = '';
  path: string = '';
  queryValue?: string;
  headers: Record<string, string> = {};
  body?: string;
  charset?: string;
}

class CommentPageResult {
  items: PluginNode[] = [];
  next: string[] = [];
}

class CommentAppend {
  plugin: string;
  page: ReaderCommentMessages;
  result: CommentPageResult;
  constructor(plugin: string, page: ReaderCommentMessages, result: CommentPageResult) {
    this.plugin = plugin;
    this.page = page;
    this.result = result;
  }
}

class CommentBatch {
  id: string = '';
  capability: string = '';
  items: PluginNode[] = [];
}

class CommentRequest {
  content: string = '';
  source: ReaderParagraphComment[] = [];
  batches: CommentBatch[] = [];
}

export class PluginDiscussion {
  paragraphs: ReaderParagraphComment[] = [];
  chapter: ReaderParagraphComment | null = null;
}

class VideoHistoryInput {
  episode: PluginNode;
  previous: PluginNode[];
  constructor(episode: PluginNode, previous: PluginNode[]) {
    this.episode = episode;
    this.previous = previous;
  }
}

class PlaylistInput {
  id: string = '';
  selected: string = '';
  tracks: PluginNode[] = [];
}

export class PluginPlaylist {
  book: Book | null = null;
  index: number = 0;
}

class ScriptOutput {
  children: PluginNode[] = [];
  data: string = '';
}

class PagePayload {
  capability: string;
  children: PluginNode[];
  constructor(capability: string, children: PluginNode[]) {
    this.capability = capability;
    this.children = children;
  }
}

class QingyeContentOutput {
  text?: string;
  content?: string;
  deferred?: QingyeDeferred;
}

class QingyeDeferred {
  handler: string = '';
  payload?: Record<string, Object>;
}

class QingyeProcessEntry {
  pack: OpenPack;
  processor: QingyeProcessor;
  constructor(pack: OpenPack, processor: QingyeProcessor) { this.pack = pack; this.processor = processor; }
}

export function capabilityTitle(key: string): Resource {
  switch (key) {
    case 'ranking': return $r('app.string.jtp_ranking');
    case 'paragraphComment': return $r('app.string.jtp_paragraph');
    case 'chapterComment': return $r('app.string.jtp_chapter');
    case 'bookSource': return $r('app.string.jtp_books');
    case 'music': return $r('app.string.jtp_music');
    case 'tools': return $r('app.string.jtp_features');
    default: return $r('app.string.jtp_video');
  }
}

@ObservedV2
export class OpenPluginService {
  static readonly instance: OpenPluginService = new OpenPluginService();
  @Trace packs: OpenPack[] = [];
  private path: string = '';
  private loading: Promise<void> | null = null;

  initialize(context: common.Context): Promise<void> {
    if (this.loading === null) {
      this.path = context.filesDir + '/open-plugins.json';
      this.loading = this.load(context);
    }
    return this.loading;
  }

  private async load(context: common.Context): Promise<void> {
    if (fileIo.accessSync(this.path)) this.packs = JSON.parse(await fileIo.readText(this.path));
    const sources: LocalRuleSource[] = [];
    for (const pack of this.packs) sources.push(...this.qingyeSources(pack));
    if (sources.length === 0) return;
    await LocalRuleSourceRepository.init(context);
    const missing: LocalRuleSource[] = [];
    const enabled: string[] = [];
    const disabled: string[] = [];
    for (const source of sources) {
      const stored = await LocalRuleSourceRepository.getByUrl(source.bookSourceUrl);
      if (stored === undefined) missing.push(source);
      else if (stored.enabled !== source.enabled) {
        (source.enabled ? enabled : disabled).push(source.bookSourceUrl);
      }
    }
    const inserted = await LocalRuleSourceRepository.upsertImportedBatch(missing);
    const activated = await LocalRuleSourceRepository.setEnabledBatch(enabled, true);
    const deactivated = await LocalRuleSourceRepository.setEnabledBatch(disabled, false);
    if (inserted + activated + deactivated > 0) this.refreshQingyeSources();
  }

  private async write(path: string, content: string): Promise<void> {
    const file = await fileIo.open(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try { await fileIo.write(file.fd, content); }
    finally { await fileIo.close(file); }
  }

  private async save(items: OpenPack[]): Promise<void> {
    await this.write(this.path, JSON.stringify(items));
    this.packs = items;
    emitter.emit(EVT_OPEN_PLUGINS_CHANGED);
  }

  async install(raw: string, uri: string = ''): Promise<void> {
    const header: Record<string, Object> = JSON.parse(raw);
    const qingye = header['format'] === 'qyplugin';
    const pack: OpenPack = JSON.parse(transformText(raw, qingye ? 15 : 7));
    if (pack.qy) await this.installQingye(pack, uri);
    const previous = this.packs.find((item: OpenPack): boolean => item.id === pack.id);
    if (previous && pack.storage && previous.host === pack.host &&
      (previous.commentHosts ?? []).join(',') === (pack.commentHosts ?? []).join(',')) pack.data = previous.data;
    const sources = this.qingyeSources(pack);
    if (sources.length > 0) {
      await LocalRuleSourceImportService.importSources(sources);
      await LocalRuleSourceRepository.setEnabledBatch(sources.map(source => source.bookSourceUrl), pack.active);
    }
    await this.save(this.packs.filter((item: OpenPack): boolean => item.id !== pack.id).concat(pack));
    if (sources.length > 0) this.refreshQingyeSources();
  }

  private async installQingye(pack: OpenPack, uri: string): Promise<void> {
    const qy = pack.qy;
    if (!qy) throw new Error('plugin_package');
    const archive = await EpubArchive.open(uri);
    try {
      const path = PluginFilePicker.qingyeManifestPath(archive);
      qy.prefix = path.slice(0, path.length - 'manifest.json'.length);
      const modules: Record<string, string> = {};
      for (const entry of archive.paths()) {
        if (entry.startsWith(qy.prefix) && entry.endsWith('.js') && !entry.slice(qy.prefix.length).startsWith('assets/')) {
          modules[entry.slice(qy.prefix.length)] = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(await archive.read(entry)));
        }
      }
      if (qy.runtime === 'js' && !modules[qy.main]) throw new Error('plugin_handler');
      qy.modules = JSON.stringify(modules);
      qy.archive = this.path + '.' + pack.id + '.qyplugin';
      const input = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const output = await fileIo.open(qy.archive, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        try { await fileIo.copyFile(input.fd, output.fd); } finally { await fileIo.close(output); }
      } finally { await fileIo.close(input); }
    } finally { await archive.close(); }
  }

  async callQingye(id: string, handler: string, input: string, extension?: QingyeHostExtension): Promise<string> {
    await this.loading;
    const pack = this.packs.find(item => item.id === id && item.active);
    if (!pack || !pack.qy) throw new Error('plugin_inactive');
    return QingyeRuntime.call(pack.id, pack.version, pack.qy, handler, input, (): void => {
      if (!this.packs.some(item => item.id === id && item.active)) throw new Error('plugin_inactive');
    }, async (name: string, args: Object[]): Promise<string> => {
      if (name === 'source.invalidate') { SourceDataService.invalidateLocalSources(); return 'true'; }
      if (name === 'ui.emitSearch') return 'true';
      if (extension) return extension(name, args);
      throw new Error('plugin_method: ' + name);
    });
  }

  static qingyeReaderContext(book: Book, index: number): QingyeReaderContext {
    const context = new QingyeReaderContext();
    context.bookUrl = book.bookUrl || book.id; context.bookName = book.title; context.author = book.author;
    context.name = book.title; context.origin = book.sourceUrl ? 'online' : 'local';
    context.chapterIndex = index; context.chapterTitle = book.chapters[index].title; context.sourceUrl = book.sourceUrl;
    context.chapterUrl = book.chapters[index].originSourceValue ?? book.chapters[index].source.value;
    return context;
  }

  async qingyeReaderEvent(book: Book, index: number, event: string,
    invalidate: (index: number) => Promise<boolean>): Promise<void> {
    const context = OpenPluginService.qingyeReaderContext(book, index);
    context.event = event;
    context.timestamp = Date.now();
    for (const pack of this.packs) {
      if (!pack.active || !pack.qy?.permissions.includes('bookshelf.read') || !pack.qy.contributes['readerEvents']) continue;
      const subscription: QingyeReaderEvents = JSON.parse(JSON.stringify(pack.qy.contributes['readerEvents']));
      if (!subscription.events.includes(event)) continue;
      try {
        await this.callQingye(pack.id, subscription.handler, JSON.stringify(context), async (name: string, args: Object[]): Promise<string> => {
          if (name === 'reader.getBookContext') return JSON.stringify(context);
          if (name === 'reader.invalidateContent' && pack.qy?.permissions.includes('reader.content') && pack.qy.contributes['contentProcessor']) {
            const spec: Record<string, Object> = JSON.parse(JSON.stringify(args[0] ?? {}));
            return JSON.stringify(await invalidate(Number(spec['chapterIndex'] ?? index)));
          }
          throw new Error('plugin_method: ' + name);
        });
      } catch (_error) { continue; }
    }
  }

  qingyeReaderActions(bookType: string): QingyeReaderAction[] {
    const items: QingyeReaderAction[] = [];
    for (const pack of this.packs) {
      if (!pack.active || !pack.qy?.permissions.includes('bookshelf.read') || !pack.qy.contributes['readerActions']) continue;
      const actions: QingyeReaderAction[] = JSON.parse(JSON.stringify(pack.qy.contributes['readerActions']));
      for (const action of actions) {
        if (action.placement === 'menu' && (!action.bookTypes || action.bookTypes.includes(bookType))) {
          action.pluginId = pack.id; items.push(action);
        }
      }
    }
    return items;
  }

  async processQingye(book: Book, index: number, text: string): Promise<ReaderCommentChapter> {
    const entries: QingyeProcessEntry[] = [];
    for (const pack of this.packs) {
      if (pack.active && pack.qy?.permissions.includes('reader.content') && pack.qy.contributes['contentProcessor']) {
        const processor: QingyeProcessor = JSON.parse(JSON.stringify(pack.qy.contributes['contentProcessor']));
        entries.push(new QingyeProcessEntry(pack, processor));
      }
    }
    if (entries.length === 0) {
      const chapter = new ReaderCommentChapter();
      chapter.content = text;
      return chapter;
    }
    entries.sort((a, b): number => (a.processor.order ?? 100) - (b.processor.order ?? 100));
    let rich = text;
    for (const entry of entries) {
      const context = OpenPluginService.qingyeReaderContext(book, index);
      context.text = rich; context.content = rich;
      if (!entry.pack.qy?.permissions.includes('bookshelf.read')) {
        context.bookUrl = ''; context.bookName = ''; context.name = ''; context.origin = ''; context.author = ''; context.chapterTitle = ''; context.chapterUrl = ''; context.sourceUrl = '';
      }
      const host = async (name: string, _args: Object[]): Promise<string> => {
        if (name === 'reader.getBookContext') return JSON.stringify(context);
        if (name === 'reader.getAnnotations') return '[]';
        throw new Error('plugin_method: ' + name);
      };
      try {
        const raw = await this.callQingye(entry.pack.id, entry.processor.handler, JSON.stringify(context), host);
        const output: Object = JSON.parse(raw);
        if (typeof output === 'string') rich = output;
        else {
          const result: QingyeContentOutput = JSON.parse(raw);
          rich = result.text ?? result.content ?? rich;
          if (result.deferred?.handler) {
            const payload: Record<string, Object> = result.deferred.payload ?? {};
            payload['bookUrl'] = context.bookUrl; payload['bookName'] = context.bookName;
            payload['author'] = context.author; payload['chapterIndex'] = index; payload['chapterTitle'] = context.chapterTitle;
            await this.callQingye(entry.pack.id, result.deferred.handler, JSON.stringify(payload), host);
            const next: Object = JSON.parse(await this.callQingye(entry.pack.id, entry.processor.handler, JSON.stringify(context), host));
            if (typeof next === 'string') rich = next;
            else {
              const updated: QingyeContentOutput = JSON.parse(JSON.stringify(next));
              rich = updated.text ?? updated.content ?? rich;
            }
          }
        }
      } catch (_error) { continue; }
    }
    return ReaderCommentContent.parse(ReaderActionMarker.strip(rich), rich);
  }

  qingyeInteraction(address: string, book: Book, index: number): QingyePanelRoute | undefined {
    const prefix = 'plugin-interaction://';
    if (!address.startsWith(prefix)) return undefined;
    const relative = address.slice(prefix.length);
    const slash = relative.indexOf('/');
    const pack = this.packs.find(item => item.active && item.id === relative.slice(0, slash));
    if (!pack?.qy?.contributes['interaction']) return undefined;
    const interaction: QingyeInteraction = JSON.parse(JSON.stringify(pack.qy.contributes['interaction']));
    const route = new QingyePanelRoute();
    route.id = pack.id; route.panel = interaction.panel; route.title = interaction.title;
    route.handler = interaction.panelHandler; route.input = JSON.stringify({ target: relative.slice(slash + 1) });
    route.bookContext = JSON.stringify(OpenPluginService.qingyeReaderContext(book, index));
    return route;
  }

  async activate(id: string, active: boolean): Promise<void> {
    const items: OpenPack[] = JSON.parse(JSON.stringify(this.packs));
    for (const item of items) {
      if (item.id === id) item.active = active;
    }
    const pack = items.find(item => item.id === id);
    const sources = pack ? this.qingyeSources(pack) : [];
    if (sources.length > 0) {
      if (active) {
        await LocalRuleSourceImportService.importSources(sources);
        await LocalRuleSourceRepository.setEnabledBatch(sources.map(source => source.bookSourceUrl), true);
      } else {
        await LocalRuleSourceRepository.setEnabledBatch(await this.registeredSourceUrls(sources), false);
      }
    }
    await this.save(items);
    if (sources.length > 0) this.refreshQingyeSources();
  }

  private refreshQingyeSources(): void {
    SourceDataService.invalidateLocalSources();
    emitter.emit(EVT_HOME_SOURCE_CHANGED);
  }

  private async registeredSourceUrls(sources: LocalRuleSource[]): Promise<string[]> {
    const urls: string[] = [];
    for (const source of sources) {
      if (await LocalRuleSourceRepository.getByUrl(source.bookSourceUrl)) urls.push(source.bookSourceUrl);
    }
    return urls;
  }

  private qingyeSources(pack: OpenPack): LocalRuleSource[] {
    return (pack.qy?.sources ?? []).map((definition: QingyeSource): LocalRuleSource => {
      const source = LocalRuleSource.descriptor(this.qingyeSourceUrl(pack, definition), definition.name);
      source.engine = 'qyplugin';
      source.enabled = pack.active;
      source.bookSourceGroup = definition.group ?? pack.name;
      source.bookSourceType = definition.mediaType === 'audio' ? LocalRuleSourceType.AUDIO :
        definition.mediaType === 'comic' ? LocalRuleSourceType.COMIC : LocalRuleSourceType.TEXT;
      source.nativeSearch = Boolean(definition.handlers['search']);
      source.enabledExplore = definition.hasExplore;
      source.exploreUrl = definition.hasExplore ? 'plugin' : '';
      return source;
    });
  }

  private qingyeSourceUrl(pack: OpenPack, definition: QingyeSource): string {
    return 'plugin://' + pack.id + '/' + (definition.id ?? definition.mediaType);
  }

  async qingyeSource(sourceUrl: string, stage: string, input: string): Promise<string> {
    await this.loading;
    for (const pack of this.packs) {
      if (!pack.active || !pack.qy) continue;
      const source = pack.qy.sources.find(item => this.qingyeSourceUrl(pack, item) === sourceUrl);
      if (!source) continue;
      const handler = source.handlers[stage];
      if (!handler) throw new Error('plugin_handler');
      const args: Record<string, Object> = JSON.parse(input);
      args['sourceId'] = source.id ?? source.mediaType;
      args['mediaType'] = source.mediaType;
      return this.callQingye(pack.id, handler, JSON.stringify(args));
    }
    throw new Error('plugin_inactive');
  }

  async remove(id: string): Promise<void> {
    await this.removeMany([id]);
  }

  async removeMany(ids: string[]): Promise<void> {
    for (const pack of this.packs) {
      if (ids.includes(pack.id) && pack.qy) {
        await LocalRuleSourceRepository.deleteBatch(await this.registeredSourceUrls(this.qingyeSources(pack)));
        for (const path of [pack.qy.archive, pack.qy.archive + '.kv', pack.qy.archive + '.config']) {
          if (fileIo.accessSync(path)) await fileIo.unlink(path);
        }
        QingyeRuntime.forget(pack.qy);
      }
    }
    await this.save(this.packs.filter((item: OpenPack): boolean => !ids.includes(item.id)));
    this.refreshQingyeSources();
  }

  async videoHistory(id: string, episode?: PluginNode): Promise<PluginNode[]> {
    const path = this.path + '.' + id + '.video';
    const previous: PluginNode[] = fileIo.accessSync(path) ? JSON.parse(await fileIo.readText(path)) : [];
    if (!episode) return previous;
    const content = transformText(JSON.stringify(new VideoHistoryInput(episode, previous)), 9);
    await this.write(path, content);
    return JSON.parse(content);
  }

  providers(key: string): OpenPack[] {
    return this.packs.filter((pack: OpenPack): boolean => pack.active && pack.capabilities.includes(key));
  }

  private async commentHttp(pack: OpenPack, call: CommentHttpCall): Promise<string> {
    const hosts = pack.commentHosts ?? [];
    if (typeof call.host !== 'string' || !hosts.includes(call.host) || !call.path.startsWith('/')) {
      throw new Error('plugin_host');
    }
    const account = pack.id === 'io.yg.weread' && call.host === 'weread.qq.com' &&
      ['/web/book/chapterInfos', '/web/book/underlines', '/web/book/readReviews', '/web/review/single']
        .includes(call.path.split('?')[0]);
    if (account) {
      const cookie = await ReadingAccount.cookie();
      if (cookie) call.headers['Cookie'] = cookie;
    }
    const options: HttpRequestOptions = {
      method: call.body === undefined ? 'GET' : 'POST', body: call.body,
      headers: call.headers, charset: call.charset, autoRedirect: false, timeout: 6500
    };
    const suffix = call.queryValue ? CharsetCodec.encodeUriForCharset(call.queryValue, call.charset) : '';
    const response = await HttpClient.request('https://' + call.host + call.path + suffix, options);
    if (account && response.statusCode === 401) await ReadingAccount.logout();
    return response.body;
  }

  private async execute(pack: OpenPack, expression: string, collect: boolean = false): Promise<string> {
    const request = new LocalRuleQuickJsRequest();
    request.sourceUrl = pack.id + '/main.js';
    request.script = '"use strict";\n' + pack.script + '\n' + expression;
    if (collect) {
      let remaining = 12;
      request.timeoutMs = 2000;
      request.hostCheck = (): void => {
        if (!this.packs.includes(pack) || !pack.active) throw new Error('plugin_inactive');
      };
      request.hostHandler = async (name: string, payload: string): Promise<string> => {
        const calls: CommentHttpCall[] = JSON.parse(payload);
        if (name !== 'comments' || !Array.isArray(calls) || calls.length > remaining) throw new Error('plugin_request');
        remaining -= calls.length;
        const bodies = await Promise.all(calls.map((call: CommentHttpCall): Promise<string> =>
          this.commentHttp(pack, call)));
        return JSON.stringify(bodies);
      };
    }
    const result = await LocalRuleQuickJsRuntime.execute(request);
    if (!result.success) throw new Error(result.errorMessage);
    return result.value;
  }

  private async fetchPage(pack: OpenPack, args: string): Promise<string> {
    if (!pack.host) return '';
    const path = await this.execute(pack, 'String(request(' + args + '));');
    if (!path) return '';
    return this.get('https://' + pack.host + '/' + path);
  }

  private async get(url: string): Promise<string> {
    if (!url.startsWith('https://')) throw new Error('plugin_http');
    const client = http.createHttp();
    try {
      const response = await client.request(url, {
        method: http.RequestMethod.GET, expectDataType: http.HttpDataType.STRING
      });
      if (response.responseCode !== 200 || typeof response.result !== 'string') throw new Error('plugin_http');
      return response.result;
    } finally { client.destroy(); }
  }

  static playlist(id: string, selected: PluginNode, tracks: PluginNode[]): PluginPlaylist {
    const input = new PlaylistInput();
    input.id = id;
    input.selected = selected.id;
    input.tracks = tracks;
    return JSON.parse(transformText(JSON.stringify(input), 12));
  }

  async sourceDefinition(id: string): Promise<string> {
    const pack = this.providers('bookSource').find((item: OpenPack): boolean => item.id === id);
    if (!pack) throw new Error('plugin_id');
    return this.execute(pack, 'JSON.stringify(source(' + this.scriptContext(pack) + '));');
  }

  private scriptContext(pack: OpenPack): string {
    return '({storage: JSON.parse(' + JSON.stringify(pack.data || '{}') + ')})';
  }

  async sourceComments(book: Book, index: number, chapter: boolean, offset: number,
    data: ReaderCommentMessages): Promise<ReaderCommentMessages> {
    const input = new PluginInput();
    input.capability = chapter ? 'chapterComment' : 'paragraphComment';
    input.action = 'sourceComments';
    input.book = book.title;
    input.author = book.author;
    input.chapter = book.chapters[index].title;
    input.chapterIndex = index;
    input.offset = offset;
    const args = JSON.stringify(input);
    for (const pack of this.providers(input.capability)) {
      try {
        const output = await this.execute(pack, 'typeof renderSource === "function" ? JSON.stringify(renderSource(' +
          args + ', {comments:' + JSON.stringify(data.items) + '})) : "";');
        if (output) {
          const rendered: ReaderCommentMessages = JSON.parse(LightReaderCommentDocument.parse(output));
          if (rendered.items.length > 0) return rendered;
        }
      } catch (_error) { continue; }
    }
    return data;
  }

  private batchContext(pack: OpenPack): string {
    return 'const jt=' + this.scriptContext(pack) + ';' +
      'jt.batch=calls=>{const reply=JSON.parse(__boundedHost("comments",JSON.stringify(calls)));' +
      'if(reply.error)throw Error(reply.error);return JSON.parse(reply.value)};';
  }

  async more(page: ReaderCommentMessages): Promise<ReaderCommentMessages> {
    const cursor = page.cursors[0];
    const pack = this.packs.find((p: OpenPack): boolean => p.active && p.id === cursor.plugin);
    if (!pack) throw new Error('plugin_inactive');
    const expression = this.batchContext(pack) + 'JSON.stringify(more(JSON.parse(' +
      JSON.stringify(cursor.token) + '),jt));';
    const result: CommentPageResult = JSON.parse(await this.execute(pack, expression, true));
    return JSON.parse(transformText(JSON.stringify(new CommentAppend(pack.id, page, result)), 13));
  }

  private async collectDiscussion(pack: OpenPack, args: string, content: string, paragraphs: boolean): Promise<PluginNode[]> {
    const expression = this.batchContext(pack) + 'JSON.stringify(collect(' + args + ',jt));';
    const groups = await this.execute(pack, expression, true);
    // 正文仅交给独立的本地对齐上下文。
    const aligned = await this.execute(pack, 'JSON.stringify(align(JSON.parse(' + JSON.stringify(groups) +
      '),' + JSON.stringify(content) + ',' + String(paragraphs) + '));');
    return JSON.parse(aligned);
  }

  async discussion(book: Book, index: number, content: string, paragraphs: boolean,
    source: ReaderParagraphComment[], only: string = ''): Promise<PluginDiscussion> {
    const request = new CommentRequest();
    request.source = source;
    const keys = paragraphs ? ['chapterComment', 'paragraphComment'] : ['chapterComment'];
    for (const key of keys) {
      for (const pack of this.providers(key)) {
        if (pack.qy) continue;
        if (only && pack.id !== only) continue;
        const combined = (pack.commentHosts?.length ?? 0) > 0 &&
          pack.capabilities.includes('chapterComment') && pack.capabilities.includes('paragraphComment');
        if (combined && key === 'paragraphComment') continue;
        const input = new PluginInput();
        input.capability = key;
        input.action = 'annotations';
        input.book = book.title;
        input.author = book.author;
        if (book.bookUrl.startsWith('https://')) input.bookUrl = book.bookUrl;
        input.chapterIndex = index;
        input.chapter = book.chapters[index].title;
        const address = book.chapters[index].originSourceValue ?? book.chapters[index].source.value;
        if (address.startsWith('https://')) input.chapterUrl = address;
        try {
          const args = JSON.stringify(input);
          const matches = await this.execute(pack, 'String(typeof match === "function" && match(' + args +
            ',' + this.scriptContext(pack) + ') === true);');
          if (matches !== 'true') continue;
          const batch = new CommentBatch();
          batch.id = pack.id;
          batch.capability = combined ? 'combined' : key;
          batch.items = combined ? await this.collectDiscussion(pack, args, content, paragraphs) :
            (await this.run(pack, args)).children;
          request.batches.push(batch);
        } catch (_error) { continue; }
      }
    }
    if (request.batches.length === 0 && source.length === 0) return new PluginDiscussion();
    if (request.batches.some((batch: CommentBatch): boolean => batch.capability !== 'chapterComment')) {
      request.content = content;
    }
    return JSON.parse(transformText(JSON.stringify(request), 11));
  }

  async render(id: string, input: PluginInput): Promise<PluginLayout> {
    const pack = this.providers(input.capability).find((item: OpenPack): boolean => item.id === id);
    if (!pack) throw new Error('plugin_id');
    const output = await this.run(pack, JSON.stringify(input));
    return JSON.parse(transformText(JSON.stringify(new PagePayload(input.capability, output.children)), 8));
  }

  private async run(pack: OpenPack, args: string): Promise<ScriptOutput> {
    const body = await this.fetchPage(pack, args);
    const network = (pack.commentHosts?.length ?? 0) > 0;
    const context = network ? this.batchContext(pack) : 'const jt=' + this.scriptContext(pack) + ';';
    const expression = context + 'jt.body=' + JSON.stringify(body) + ';const children = render(' + args + ', jt);\n' +
      'JSON.stringify({children, data: JSON.stringify(jt.storage)});';
    const output: ScriptOutput = JSON.parse(await this.execute(pack, expression, network));
    if (pack.storage && pack.data !== output.data && this.packs.includes(pack)) {
      pack.data = output.data;
      await this.save(this.packs.slice());
    }
    return output;
  }
}

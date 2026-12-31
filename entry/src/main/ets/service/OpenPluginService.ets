import { util } from '@kit.ArkTS';
import { SourceDataService } from './SourceDataService';
import { EVT_HOME_SOURCE_CHANGED } from './PreferenceService';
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
import { transformText } from 'libhsda_core.so';
import { LocalRuleQuickJsRequest, LocalRuleQuickJsRuntime } from './rulesource/LocalRuleQuickJsRuntime';
import { QyPluginService, QyManifest } from './QyPluginService';

export const EVT_OPEN_PLUGINS_CHANGED: string = 'app.open.plugins.changed';

export class ShelfStyle {
  sections: string[] = [];
  layout: string = 'grid';
  columns: number = 3;
  gap: number = 12;
  width: number = 104;
  ratio: number = 0.72;
  radius: number = 6;
  shadow: number = 4;
  border: string = '';
  plank: string = '';
  background: string = '';
  gradient: string = '';
  image: string = '';
  decoration: string = '';
  color: string = '';
  accent: string = '';
  fields: string[] = [];
  progress: string = 'bar';
  recentTitle: string = '';
  pressScale: number = 0.96;
  spring: boolean = true;
}

export class RankingStyleSection {
  type: string = '';
  style: string = '';
  layout: string = '';
  count: number = 0;
  columns: number = 1;
  card: string = '';
  showUpdatedAt: boolean = false;
  showCount: boolean = false;
  actions: string[] = [];
}

export class RankingStyleCard {
  cover: string = 'coverUrl';
  title: string = 'title';
  author: string = 'author';
  rank: string = 'rank';
  rating: string = 'rating';
  radius: number = 12;
  surface: string = '@theme.surface';
}

export class RankingStyle {
  background: string = '@theme.background';
  sections: RankingStyleSection[] = [];
  card: RankingStyleCard = new RankingStyleCard();
}

export class OpenPluginAccount {
  loginUrl: string = '';
  cookieUrl: string = '';
  cookieNames: string[] = [];
}

export class OpenPack {
  qy?: QyManifest;
  bookshelf?: ShelfStyle;
  ranking?: PluginLayout;
  rankingStyle?: RankingStyle;
  annotations?: Object[];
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
  account?: OpenPluginAccount;
  accountCookie: string = '';
}

class SourceImportOutput {
  text: string = '';
}

class PluginRegistration {
  id: string;
  active: boolean;
  capabilities: string[];
  qingye: boolean;
  manageSources: boolean;
  reader: boolean;
  order: number;
  constructor(pack: OpenPack) {
    this.id = pack.id;
    this.active = pack.active;
    this.capabilities = pack.capabilities;
    this.qingye = !!pack.qy;
    this.manageSources = !!pack.qy?.permissions?.includes('source.manage');
    this.reader = !!pack.qy?.permissions?.includes('reader.content');
    this.order = pack.qy?.order ?? 0;
  }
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
  bookId: string = '';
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
  annotations?: Object[];
  id: string = '';
  capability: string = '';
  items: PluginNode[] = [];
}

class CommentRequest {
  book: string = '';
  author: string = '';
  chapter: string = '';
  chapterIndex: number = 0;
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
  children: PluginNode[] | PluginLayout;
  constructor(capability: string, children: PluginNode[] | PluginLayout) {
    this.capability = capability;
    this.children = children;
  }
}

export function capabilityTitle(key: string): Resource {
  switch (key) {
    case 'ranking': return $r('app.string.jtp_ranking');
    case 'rankingStyle': return $r('app.string.jtp_ranking');
    case 'bookshelf': return $r('app.string.jtp_bookshelf');
    case 'hotComment': return $r('app.string.jtp_hot');
    case 'paragraphComment': return $r('app.string.jtp_paragraph');
    case 'chapterComment': return $r('app.string.jtp_chapter');
    case 'bookSource': return $r('app.string.jtp_books');
    case 'music': return $r('app.string.jtp_music');
    default: return $r('app.string.jtp_video');
  }
}

@ObservedV2
export class OpenPluginService {
  static readonly instance: OpenPluginService = new OpenPluginService();
  @Trace packs: OpenPack[] = [];
  private path: string = '';
  @Trace private registered: Map<string, OpenPack[]> = new Map();
  private writes: Promise<void> = Promise.resolve();
  private loading: Promise<void> | null = null;

  initialize(context: common.Context): Promise<void> {
    if (this.loading === null) {
      this.path = context.filesDir + '/open-plugins.json';
      QyPluginService.instance.directory = context.filesDir;
      this.loading = this.load().catch((error: Error): void => {
        this.loading = null;
        throw error;
      });
    }
    return this.loading;
  }

  private async load(): Promise<void> {
    const installed: OpenPack[] = fileIo.accessSync(this.path) ? JSON.parse(await fileIo.readText(this.path)) : [];
    const items = installed.filter((pack: OpenPack): boolean =>
      !!pack.qy || !!pack.script || !!pack.bookshelf || !!pack.ranking || !!pack.rankingStyle || !!pack.annotations);
    await QyPluginService.instance.recover(items);
    for (const pack of items) {
      pack.script = pack.script ?? '';
      pack.capabilities = pack.capabilities ?? [];
      pack.accountCookie = '';
      if (pack.account) {
        pack.account.cookieNames = pack.account.cookieNames ?? [];
        try { pack.accountCookie = await ReadingAccount.cookie(this.accountAlias(pack)); }
        catch (_error) { /* A locked asset must not prevent other plugins from loading. */ }
      }
    }
    this.publish(items);
  }

  private registry(items: OpenPack[]): Map<string, OpenPack[]> {
    const byId = new Map<string, OpenPack>();
    const registrations = items.map((item: OpenPack): PluginRegistration => {
      byId.set(item.id, item);
      return new PluginRegistration(item);
    });
    const ids: Record<string, string[]> = JSON.parse(transformText(JSON.stringify(registrations), 16));
    const result = new Map<string, OpenPack[]>();
    for (const key of Object.keys(ids)) {
      result.set(key, ids[key].map((id: string): OpenPack => byId.get(id)!));
    }
    return result;
  }

  private publish(items: OpenPack[], registry: Map<string, OpenPack[]> = this.registry(items)): void {
    const qy = QyPluginService.instance;
    const previous = qy.sources;
    const sourcesChanged = items.some((item: OpenPack): boolean => !!item.qy?.sources?.length && !this.packs.includes(item)) ||
      this.packs.some((item: OpenPack): boolean => !!item.qy?.sources?.length && !items.includes(item));
    this.packs = items;
    this.registered = registry;
    qy.bind(items);
    if (sourcesChanged && (previous.length || qy.sources.length)) {
      SourceDataService.invalidateLocalSources();
      emitter.emit(EVT_HOME_SOURCE_CHANGED);
    }
    emitter.emit(EVT_OPEN_PLUGINS_CHANGED);
  }

  private enqueue(change: () => Promise<void>): Promise<void> {
    const pending = this.writes.then(async (): Promise<void> => {
      if (!this.loading) throw new Error('plugin_init');
      await this.loading;
      await change();
    });
    this.writes = pending.catch((): void => {});
    return pending;
  }

  private async write(path: string, content: string): Promise<void> {
    const temporary = path + '.incoming';
    const bytes = new util.TextEncoder().encodeInto(content);
    const file = await fileIo.open(temporary,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      if (await fileIo.write(file.fd, bytes.buffer) !== bytes.byteLength) throw new Error('plugin_write');
      await fileIo.fsync(file.fd);
    } finally { await fileIo.close(file); }
    await fileIo.rename(temporary, path);
  }

  private async save(items: OpenPack[]): Promise<void> {
    const registry = this.registry(items);
    const records: OpenPack[] = JSON.parse(JSON.stringify(items));
    for (const record of records) record.accountCookie = '';
    await this.write(this.path, JSON.stringify(records));
    this.publish(items, registry);
  }

  private async forgetAccount(pack: OpenPack): Promise<void> {
    if (!pack.account) return;
    try { await ReadingAccount.logout(this.accountAlias(pack)); }
    catch (_error) { console.warn('Plugin account removal failed'); }
  }

  async install(raw: string, uri: string = ''): Promise<OpenPack> {
    const pack: OpenPack = JSON.parse(transformText(raw, 7));
    await this.enqueue(async (): Promise<void> => {
      const previous = this.packs.find((item: OpenPack): boolean => item.id === pack.id);
      const qy = QyPluginService.instance;
      pack.active = previous?.active ?? false;
      if (previous && pack.storage && previous.host === pack.host &&
        (previous.commentHosts ?? []).join(',') === (pack.commentHosts ?? []).join(',')) pack.data = previous.data;
      const sameAccount = !!pack.account && previous?.account?.cookieUrl === pack.account.cookieUrl &&
        JSON.stringify(previous?.account?.cookieNames) === JSON.stringify(pack.account.cookieNames);
      if (sameAccount) pack.accountCookie = previous?.accountCookie ?? '';
      if (pack.qy) {
        qy.validateManifest(pack.qy);
        await qy.stage(pack, uri, previous);
      }
      const items = this.packs.slice();
      if (previous) items[items.indexOf(previous)] = pack;
      else items.push(pack);
      try { await this.save(items); }
      catch (error) {
        if (pack.qy && !this.packs.includes(pack)) await qy.retire(pack, false);
        throw new Error(String(error));
      }
      if (previous?.qy) await qy.retire(previous, !pack.qy);
      if (previous && !sameAccount) await this.forgetAccount(previous);
    });
    return pack;
  }

  private accountAlias(pack: OpenPack): string {
    return 'jianting.plugin.' + pack.id + ':' + pack.host;
  }

  accountCookie(id: string): string {
    return this.packs.find((item: OpenPack): boolean => item.id === id)?.accountCookie ?? '';
  }

  hasAccount(id: string): boolean {
    return this.packs.some((item: OpenPack): boolean => item.id === id && item.account !== undefined);
  }

  async saveAccountCookie(id: string, cookie: string): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      const item = this.packs.find((p: OpenPack): boolean => p.id === id);
      if (!item?.account) throw new Error('plugin_account');
      if (cookie) await ReadingAccount.save(cookie, this.accountAlias(item));
      else await ReadingAccount.logout(this.accountAlias(item));
      item.accountCookie = cookie;
      this.packs = this.packs.slice();
      emitter.emit(EVT_OPEN_PLUGINS_CHANGED);
    });
  }

  async clearAccountCookie(id: string): Promise<void> {
    await this.saveAccountCookie(id, '');
  }

  async activate(id: string, active: boolean): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      const items = this.packs.slice();
      const index = items.findIndex((item: OpenPack): boolean => item.id === id);
      if (index < 0 || items[index].active === active) return;
      const updated: OpenPack = JSON.parse(JSON.stringify(items[index]));
      updated.active = active;
      items[index] = updated;
      await this.save(items);
    });
  }

  async remove(id: string): Promise<void> {
    await this.removeMany([id]);
  }

  async removeMany(ids: string[]): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      const removed = this.packs.filter((item: OpenPack): boolean => ids.includes(item.id));
      await this.save(this.packs.filter((item: OpenPack): boolean => !ids.includes(item.id)));
      for (const pack of removed) {
        if (pack.qy) await QyPluginService.instance.retire(pack, true);
        await this.forgetAccount(pack);
      }
    });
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
    return this.registered.get(key) ?? [];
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
      request.timeoutMs = 10000;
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
    if (!this.packs.includes(pack) || !pack.active) throw new Error('plugin_inactive');
    const result = await LocalRuleQuickJsRuntime.execute(request);
    if (!this.packs.includes(pack) || !pack.active) throw new Error('plugin_inactive');
    if (!result.success) throw new Error(result.errorMessage);
    return result.value;
  }

  private async fetchPage(pack: OpenPack, args: string): Promise<string> {
    if (!pack.host) return '';
    const path = await this.execute(pack, 'String(request(' + args + '));');
    if (!path) return '';
    return this.get(pack, 'https://' + pack.host + '/' + path);
  }

  private async get(pack: OpenPack, url: string): Promise<string> {
    if (!url.startsWith('https://')) throw new Error('plugin_http');
    const headers: Record<string, string> = {};
    if (pack.accountCookie) headers['Cookie'] = pack.accountCookie;
    return HttpClient.get(url, headers);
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
    return '({storage: JSON.parse(' + JSON.stringify(pack.data || '{}') + '),account:{loggedIn:' +
      String((pack.accountCookie ?? '').length > 0) + '}})';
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
      if (!pack.script) continue;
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
    request.book = book.title;
    request.author = book.author;
    request.chapter = book.chapters[index].title;
    request.chapterIndex = index;
    const keys = ['chapterComment', 'hotComment'];
    if (paragraphs) keys.push('paragraphComment');
    for (const key of keys) {
      for (const pack of this.providers(key)) {
        if (only && pack.id !== only) continue;
        if (pack.annotations) {
          const local = new CommentBatch();
          local.id = pack.id;
          local.capability = key;
          local.annotations = pack.annotations;
          request.batches.push(local);
          continue;
        }
        const combined = key !== 'hotComment' && (pack.commentHosts?.length ?? 0) > 0 &&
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
    if (request.batches.some((batch: CommentBatch): boolean =>
      batch.capability === 'paragraphComment' || batch.capability === 'combined')) {
      request.content = content;
    }
    return JSON.parse(transformText(JSON.stringify(request), 11));
  }

  async publishReaderEvent(event: string, payload: string, context: string): Promise<void> {
    for (const pack of this.providers('readerEvents')) {
      if (pack.qy?.readerEvents?.includes(event) === false) continue;
      try {
        await QyPluginService.instance.invoke(pack.id, pack.qy?.readerEventHandler ?? 'onReaderEvent', payload, context);
      } catch (_error) { console.warn('Reader event failed'); }
    }
    if (event !== 'chapterChange') return;
    for (const pack of this.providers('chapterComment')) {
      if (!pack.script.includes('onReaderEvent')) continue;
      const network = (pack.commentHosts?.length ?? 0) > 0;
      const prelude = network ? this.batchContext(pack) : 'const jt=' + this.scriptContext(pack) + ';';
      const args = JSON.stringify({ event: event, payload: JSON.parse(payload) });
      try {
        await this.execute(pack, prelude + 'if(typeof onReaderEvent==="function"){onReaderEvent(' + args + ',jt);} "";', network);
      } catch (_error) { console.warn('Comment event failed'); }
    }
  }

  async contentProcess(pack: OpenPack, payload: string, context: string): Promise<string> {
    if (!this.providers('contentProcessor').includes(pack)) throw new Error('plugin_inactive');
    return QyPluginService.instance.invoke(pack.id, pack.qy?.contentHandler ?? 'contentProcessor', payload, context);
  }

  async prepareSourceImport(raw: string): Promise<string> {
    let text = raw;
    for (const pack of this.providers('sourceManager')) {
      if (!pack.qy?.importHandler || text.length >= 8 * 1024 * 1024) continue;
      try {
        const payload = JSON.stringify({ text: text });
        const result: SourceImportOutput = JSON.parse(await QyPluginService.instance.invoke(pack.id,
          pack.qy.importHandler, payload));
        if (typeof result?.text !== 'string' || !result.text.trim()) continue;
        const parsed: Object = JSON.parse(result.text);
        if (parsed && typeof parsed === 'object') text = result.text;
      } catch (_error) { /* 插件超时、超预算或返回非 JSON 时交给原导入器。 */ }
    }
    return text;
  }

  async readerAction(id: string, handler: string, payload: string, context: string, refresh: () => void): Promise<void> {
    const pack = this.providers('readerActions').find((item: OpenPack): boolean => item.id === id);
    if (!handler || !pack?.qy?.readerActions?.some(item => item.handler === handler)) throw new Error('plugin_action');
    await QyPluginService.instance.invoke(id, handler, payload, context, refresh);
  }

  async render(id: string, input: PluginInput): Promise<PluginLayout> {
    const pack = this.providers(input.capability).find((item: OpenPack): boolean => item.id === id);
    if (!pack) throw new Error('plugin_id');
    if (input.capability === 'ranking' && pack.ranking) {
      return JSON.parse(transformText(JSON.stringify(new PagePayload(input.capability, pack.ranking)), 8));
    }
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
      await this.enqueue(async (): Promise<void> => {
        if (!this.packs.includes(pack)) return;
        const previous = pack.data;
        pack.data = output.data;
        try { await this.save(this.packs.slice()); }
        catch (error) { pack.data = previous; throw new Error(String(error)); }
      });
    }
    return output;
  }
}

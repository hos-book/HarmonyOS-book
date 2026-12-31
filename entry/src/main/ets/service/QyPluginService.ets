import { transformText } from 'libhsda_core.so';
import { UpdateService } from './UpdateService';
import { util, url } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { HttpClient, HttpRequestOptions } from './http/HttpClient';
import type { OpenPack } from './OpenPluginService';
import { LocalRuleQuickJsRequest, LocalRuleQuickJsRuntime } from './rulesource/LocalRuleQuickJsRuntime';
import { EpubArchive } from './text/EpubArchive';

export class QyPanel {
  action: string = '';
  path: string = '';
  title: string = '';
  handler: string = '';
  bookTypes?: string[];
}

export class QyManifest {
  alternateSlot?: boolean;
  format: string = 'qyplugin';
  abi?: string;
  minHostVersion?: string;
  maxHostVersion?: string;
  sources?: QySource[];
  order?: number;
  main: string = '';
  panels: QyPanel[] = [];
  readerActions?: QyPanel[];
  interaction?: QyPanel;
  importHandler?: string;
  contentHandler?: string;
  readerEventHandler?: string;
  readerEvents?: string[];
  domains: string[] = [];
  permissions: string[] = [];
  config: Record<string, Object> = {};
}

export class QySource {
  id: string = '';
  pluginId: string = '';
  sourceId: string = '';
  name: string = '';
  group?: string;
  sourceType: number = 0;
  mediaType: string = '';
  hasExplore: boolean = false;
  handlers: Record<string, string> = {};
}

export class QyRequest {
  url: string = '';
  method: string = 'GET';
  body?: string;
  headers?: Record<string, string>;
  timeoutMs?: number;
}

class QyResponse {
  status: number = 0;
  statusCode: number = 0;
  headers: Record<string, string> = {};
  body: string = '';
  text: string = '';
  data: string = '';
}

export class QyPluginService {
  static readonly instance: QyPluginService = new QyPluginService();
  static readonly HOST_ABI: string = 'qingye-host-v1';
  private readonly modulesByPack: Map<OpenPack, Promise<string>> = new Map();
  directory: string = '';
  packs: OpenPack[] = [];
  sources: QySource[] = [];

  bind(items: OpenPack[]): void {
    this.packs = items.filter((p: OpenPack): boolean => !!p.qy);
    for (const cached of this.modulesByPack.keys()) {
      if (!cached.active || !this.packs.includes(cached)) this.modulesByPack.delete(cached);
    }
    this.sources = [];
    for (const pack of this.packs) {
      if (pack.active && pack.qy?.sources) this.sources.push(...pack.qy.sources);
    }
  }

  private path(id: string): string { return this.directory + '/plugin_' + id + '.qyplugin'; }

  // 清单只引用已写完的槽位，另一个槽位用于下次更新。旧安装默认使用原路径。
  private archivePath(pack: OpenPack): string {
    return this.path(pack.id) + (pack.qy?.alternateSlot ? '.alt' : '');
  }

  async recover(items: OpenPack[]): Promise<void> {
    const keep = new Set<string>();
    for (const pack of items) {
      if (!pack.qy) continue;
      const path = this.archivePath(pack);
      try {
        if (!fileIo.accessSync(path) && fileIo.accessSync(path + '.previous')) {
          await fileIo.rename(path + '.previous', path);
        }
        if (!fileIo.accessSync(path)) throw new Error('qy_missing');
        if (pack.qy.alternateSlot === undefined) {
          // 旧版持久化的清单缺少新增的处理器字段，从原安装包恢复，保留开关。
          const archive = await EpubArchive.open(path);
          try {
            const raw = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(await archive.read('manifest.json')));
            const restored: OpenPack = JSON.parse(transformText(raw, 7));
            if (restored.id !== pack.id || !restored.qy) throw new Error('qy_manifest');
            pack.qy = restored.qy;
            pack.qy.alternateSlot = false;
            pack.capabilities = restored.capabilities;
            pack.version = restored.version;
            pack.name = restored.name;
          } finally { await archive.close(); }
        }
        this.validateManifest(pack.qy);
      } catch (_error) {
        pack.active = false;
        console.warn('Unavailable plugin archive');
      }
      keep.add(path);
      keep.add(this.path(pack.id) + '.json');
      keep.add(this.path(pack.id) + '.settings.json');
    }
    await this.discard(this.directory + '/open-plugins.json.incoming');
    for (const file of await fileIo.listFile(this.directory)) {
      const path = this.directory + '/' + file;
      if (/^plugin_[a-zA-Z0-9_.-]+[.]qyplugin([.](alt|previous|incoming|json|settings[.]json))?$/.test(file) &&
        !keep.has(path)) await this.discard(path);
    }
  }

  private async discard(path: string): Promise<void> {
    try { if (fileIo.accessSync(path)) await fileIo.unlink(path); }
    catch (_error) { /* 下次启动清理不再被清单引用的文件。 */ }
  }

  validateManifest(manifest: QyManifest): void {
    if (manifest.format !== '' && manifest.format !== 'qyplugin') throw new Error('qy_format');
    if (manifest.abi !== undefined && manifest.abi !== '' && manifest.abi !== QyPluginService.HOST_ABI) {
      throw new Error('qy_abi');
    }
    if (transformText(JSON.stringify({ host: UpdateService.getCurrentVersion(),
      minHostVersion: manifest.minHostVersion, maxHostVersion: manifest.maxHostVersion }), 17) !== 'true') {
      throw new Error('qy_host_version');
    }
    if (manifest.main.trim().length === 0) throw new Error('qy_main');
    if (manifest.permissions.some((permission: string): boolean => permission.trim().length === 0)) {
      throw new Error('qy_permission');
    }
    if (manifest.domains.some((domain: string): boolean => domain.trim().length === 0)) {
      throw new Error('qy_domain');
    }
  }

  async stage(pack: OpenPack, uri: string, previous?: OpenPack): Promise<void> {
    if (!pack.qy || !uri) throw new Error('qy_package_uri');
    pack.qy.alternateSlot = !!previous?.qy && !previous.qy.alternateSlot;
    const path = this.archivePath(pack);
    try {
      const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const target = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        try {
          await fileIo.copyFile(source.fd, target.fd);
          await fileIo.fsync(target.fd);
        } finally { await fileIo.close(target); }
      } finally { await fileIo.close(source); }
      const archive = await EpubArchive.open(path);
      try {
        const main = pack.qy.main.replace(/^\.\//, '');
        if (!archive.resourceSize(main)) throw new Error('qy_main');
        for (const panel of pack.qy.panels.concat(pack.qy.readerActions ?? [])) {
          if (panel.path && !archive.has(panel.path.replace(/^\.\//, ''))) throw new Error('qy_panel');
        }
        const interaction = pack.qy.interaction;
        if (interaction && !archive.has(interaction.path.replace(/^\.\//, ''))) throw new Error('qy_panel');
      } finally { await archive.close(); }
    } catch (error) {
      await this.discard(path);
      throw new Error(String(error));
    }
  }

  async retire(pack: OpenPack, removeData: boolean): Promise<void> {
    await this.discard(this.archivePath(pack));
    if (removeData) {
      await this.discard(this.path(pack.id) + '.json');
      await this.discard(this.path(pack.id) + '.settings.json');
    }
  }

  async storage(id: string): Promise<string> {
    const path = this.path(id) + '.json';
    return fileIo.accessSync(path) ? fileIo.readText(path) : '{}';
  }

  saveStorage(id: string, value: string): void {
    this.requirePermission(id, 'storage');
    this.writeSettings(this.path(id) + '.json', value);
  }

  async settings(id: string): Promise<string> {
    const path = this.path(id) + '.settings.json';
    const defaults = this.pack(id).qy!.config;
    const saved: Record<string, Object> = fileIo.accessSync(path) ? JSON.parse(await fileIo.readText(path)) : {};
    const merged: Record<string, Object> = {};
    for (const key of Object.keys(defaults)) merged[key] = defaults[key];
    for (const key of Object.keys(saved)) merged[key] = saved[key];
    return JSON.stringify(merged);
  }

  saveSettings(id: string, value: string): void {
    this.requirePermission(id, 'storage');
    this.writeSettings(this.path(id) + '.settings.json', value);
  }

  private writeSettings(path: string, value: string): void {
    const file = fileIo.openSync(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try { fileIo.writeSync(file.fd, value); } finally { fileIo.closeSync(file); }
  }

  has(id: string): boolean { return this.packs.some((p: OpenPack): boolean => p.id === id && p.active); }

  pack(id: string): OpenPack {
    const item = this.packs.find((p: OpenPack): boolean => p.id === id && p.active);
    if (!item) throw new Error('plugin_inactive');
    return item;
  }

  requirePermission(id: string, permission: string): void {
    if (!this.pack(id).qy?.permissions.includes(permission)) throw new Error('plugin_permission');
  }

  checkAddress(id: string, address: string): void {
    this.requirePermission(id, 'network');
    const parsed = url.URL.parseURL(address);
    const host = parsed.hostname.toLowerCase();
    if (parsed.protocol !== 'https:' || !this.pack(id).qy?.domains.some((d: string): boolean =>
      d.startsWith('*.') ? host.endsWith(d.substring(1).toLowerCase()) : host === d.toLowerCase())) {
      throw new Error('plugin_host');
    }
  }

  async request(id: string, call: QyRequest): Promise<string> {
    this.checkAddress(id, call.url);
    const options: HttpRequestOptions = { method: call.method === 'POST' ? 'POST' : 'GET',
      body: call.body, headers: call.headers, timeout: call.timeoutMs, autoRedirect: false };
    const response = await HttpClient.request(call.url, options);
    const result = new QyResponse();
    result.status = result.statusCode = response.statusCode;
    result.headers = response.headers;
    result.body = result.text = result.data = response.body;
    return JSON.stringify(result);
  }

  async asset(id: string, path: string): Promise<ArrayBuffer> {
    const archive = await EpubArchive.open(this.archivePath(this.pack(id)));
    try { return await archive.read(path); } finally { await archive.close(); }
  }

  async readText(id: string, path: string): Promise<string> {
    return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(await this.asset(id, path)));
  }

  async panelResources(id: string): Promise<Map<string, string>> {
    const archive = await EpubArchive.open(this.archivePath(this.pack(id)));
    const resources = new Map<string, string>();
    try {
      for (const path of archive.paths()) {
        if (path.startsWith('assets/') && (path.endsWith('.js') || path.endsWith('.css'))) {
          resources.set(path, util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(await archive.read(path))));
        }
      }
      return resources;
    } finally { await archive.close(); }
  }

  private async modules(pack: OpenPack, main: string): Promise<string> {
    const cached = this.modulesByPack.get(pack);
    if (cached) return cached;
    if (this.modulesByPack.size >= 4) {
      const oldest = this.modulesByPack.keys().next();
      if (!oldest.done) this.modulesByPack.delete(oldest.value);
    }
    const pending = this.readModules(pack.id, main);
    this.modulesByPack.set(pack, pending);
    try { return await pending; }
    catch (error) {
      if (pending === this.modulesByPack.get(pack)) this.modulesByPack.delete(pack);
      throw new Error(String(error));
    }
  }

  private async readModules(id: string, main: string): Promise<string> {
    const archive = await EpubArchive.open(this.archivePath(this.pack(id)));
    const sources: Record<string, string> = {};
    let total = 0;
    try {
      for (const path of archive.paths()) {
        if (path === main || (path.startsWith('src/') && path.endsWith('.js'))) {
          total += archive.resourceSize(path);
          if (total > 12 * 1024 * 1024) throw new Error('qy_module_size');
          sources[path] = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(await archive.read(path)));
        }
      }
      return JSON.stringify(sources);
    } finally { await archive.close(); }
  }

  private async host(id: string, name: string, payload: string): Promise<string> {
    if (name === 'qy.fs') return this.readText(id, payload);
    if (name === 'qy.http') return this.request(id, JSON.parse(payload));
    if (name === 'qy.batch') {
      const calls: QyRequest[] = JSON.parse(payload);
      if (!Array.isArray(calls) || calls.length > 12) throw new Error('plugin_request');
      const results = await Promise.all(calls.map((call: QyRequest): Promise<string> => this.request(id, call)));
      return '[' + results.join(',') + ']';
    }
    if (name === 'qy.storage') {
      this.saveStorage(id, payload);
      return 'true';
    }
    if (name === 'qy.config') {
      this.saveSettings(id, payload);
      return 'true';
    }
    throw new Error('plugin_request');
  }

  async invoke(id: string, hook: string, payload: string, readerContext: string = '{}',
    refreshReader?: () => void, panelHost?: (name: string, value: string) => Promise<string>): Promise<string> {
    const pack = this.pack(id);
    const main = pack.qy!.main.replace(/^\.\//, '');
    if (!main || !hook) return 'null';
    const req = new LocalRuleQuickJsRequest();
    req.sourceUrl = id + '/invoke.js';
    req.timeoutMs = 5000;
    req.modules = await this.modules(pack, main);
    const kv = await this.storage(id);
    const ctx = pack.qy?.permissions.includes('reader.content') ? readerContext : '{}';
    const canRefresh = !!refreshReader && !!pack.qy?.permissions.includes('reader.content');
    let refreshRequested = false;
    req.script = 'var __qyVersion=' + JSON.stringify(UpdateService.getCurrentVersion()) + ';var __qyContext=' + ctx + ',__qyCanRefresh=' + String(canRefresh) +
      ',__kv=JSON.parse(' + JSON.stringify(kv) + ');' +
      'var __config=JSON.parse(' + JSON.stringify(await this.settings(id)) + ');' + QY_RUNTIME +
      'import(' + JSON.stringify(main) + ').then(async function(mod){const fn=mod[' + JSON.stringify(hook) +
      '];const result=typeof fn==="function"?await fn(JSON.parse(' + JSON.stringify(payload) + ')):null;' +
      'return JSON.stringify(result===undefined?null:result);})';
    const check = (): void => {
      if (this.pack(id) !== pack) throw new Error('plugin_changed');
    };
    req.hostCheck = check;
    req.hostHandler = async (name: string, data: string): Promise<string> => {
      if (panelHost && (name === 'qy.summary' || name === 'qy.route')) {
        this.requirePermission(id, 'source.manage');
        return panelHost(name, data);
      }
      if (name === 'qy.readerRefresh' && canRefresh) {
        refreshRequested = true;
        return 'true';
      }
      return this.host(id, name, data);
    };
    check();
    const result = await LocalRuleQuickJsRuntime.execute(req);
    check();
    if (!result.success) throw new Error(result.errorMessage);
    if (refreshRequested) refreshReader?.();
    return result.value;
  }

}

const QY_RUNTIME: string = `
function persist(){return JSON.parse(__boundedHost('qy.storage',JSON.stringify(__kv)))}
function readText(path){return __boundedHost('qy.fs',String(path))}
function request(method,url,body,options){
  return JSON.parse(__boundedHost('qy.http',JSON.stringify(Object.assign({},options,{method,url,body}))));
}
var qingye={
  config:{get:(k,d)=>__config[k]??d,set(k,v){__config[k]=v;return JSON.parse(__boundedHost('qy.config',JSON.stringify(__config)))}},
  kv:{get:(k,d)=>__kv[k]??d,set(k,v){__kv[k]=v;return persist()},delete(k){delete __kv[k];return persist()},keys:()=>Object.keys(__kv)},
  fs:{readText,read:readText},
  source:{getSummary:()=>JSON.parse(__boundedHost('qy.summary','')),
    openRoute:target=>JSON.parse(__boundedHost('qy.route',String(target)))},
  log:{info(){},warn(){},error(){}},
  env:{info:()=>({hostVersion:__qyVersion,capabilities:{readerInvalidateContent:__qyCanRefresh}})},
  reader:{getBookContext:()=>__qyContext.book||null,getBookInfo:()=>__qyContext.book||null,
    getToc:()=>__qyContext.toc||[],getAnnotations:()=>__qyContext.annotations||[],
    invalidateContent:opts=>__qyCanRefresh&&(!opts||opts.chapterIndex==null||
      Number(opts.chapterIndex)===__qyContext.book.chapterIndex)&&JSON.parse(__boundedHost('qy.readerRefresh',''))},
  http:{get:(u,o)=>request('GET',u,undefined,o),post:(u,b,o)=>request('POST',u,b,o),
    batch:calls=>JSON.parse(__boundedHost('qy.batch',JSON.stringify(calls)))}
};
`;

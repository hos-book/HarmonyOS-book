import { fileIo } from '@kit.CoreFileKit';
import { util, url } from '@kit.ArkTS';
import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { QingyeManifest, QingyeSetting } from '../model/QingyePlugin';
import { AppAppearance } from '../model/AppAppearance';
import { transformText } from 'libhsda_core.so';
import { HttpClient, HttpRequestOptions } from './http/HttpClient';
import { LocalRuleQuickJsRequest, LocalRuleQuickJsRuntime } from './rulesource/LocalRuleQuickJsRuntime';
import { NativeSourceCrypto } from './rulesource/light/upstream/core/nativesource/NativeSourceCrypto';

class QingyeHttpOptions {
  url: string = '';
  method: string = 'GET';
  headers?: Record<string, string>;
  body?: Object;
  timeoutMs?: number;
  charset?: string;
}

class QingyeHttpResult {
  status: number = 0;
  headers: Record<string, string> = {};
  text: string = '';
  url: string = '';
}

class QingyeKvEntry {
  value: Object = '';
  expires: number = 0;
}

class QingyeKvOptions { ttlMs?: number; }

class QingyeSettingInput {
  setting: QingyeSetting;
  value?: Object;
  constructor(setting: QingyeSetting, value?: Object) { this.setting = setting; this.value = value; }
}

export type QingyeHostExtension = (name: string, args: Object[]) => Promise<string>;

export class QingyeRuntime {
  private static readonly stores: Map<string, Map<string, QingyeKvEntry>> = new Map();

  static async call(id: string, version: string, manifest: QingyeManifest, handler: string, input: string,
    check: () => void, extension?: QingyeHostExtension): Promise<string> {
    if (manifest.runtime !== 'js' || !handler) throw new Error('plugin_handler');
    const request = new LocalRuleQuickJsRequest();
    request.sourceUrl = 'package-entry.js';
    request.modules = manifest.modules;
    request.timeoutMs = 5000;
    request.hostCheck = check;
    request.hostHandler = (name: string, payload: string): Promise<string> =>
      QingyeRuntime.invoke(id, version, manifest, name, JSON.parse(payload), extension);
    request.script = QingyeRuntime.prelude() + '\nimport(' + JSON.stringify('./' + manifest.main) +
      ').then(async m=>JSON.stringify((await m[' + JSON.stringify(handler) + '](' + input + ')) ?? null))';
    const result = await LocalRuleQuickJsRuntime.execute(request);
    if (!result.success) throw new Error(result.errorMessage);
    return result.value;
  }

  private static prelude(): string {
    return `globalThis.qingye = (()=>{
 const invoke=(name,...args)=>{ const out=JSON.parse(__boundedHost(name,JSON.stringify(args,(_k,v)=>ArrayBuffer.isView(v)?Array.from(v):v))); if(out.error)throw Error(out.error);return JSON.parse(out.value); };
 const ns=(prefix,methods)=>Object.fromEntries(methods.split(' ').map(k=>[k,(...a)=>invoke(prefix+'.'+k,...a)]));
 const q={env:ns('env','info'),config:ns('config','get set'),kv:ns('kv','get set delete deletePrefix keys usage getMany setMany deleteMany'),secrets:ns('secrets','get set delete'),
 http:{request:o=>invoke('http.request',o),get:(url,o={})=>invoke('http.request',{...o,url,method:'GET'}),post:(url,body,o={})=>invoke('http.request',{...o,url,body,method:'POST'}),batch:(r,o)=>invoke('http.batch',r,o)},
 crypto:ns('crypto','hash base64Encode base64Decode aesEncrypt aesDecrypt'),reader:ns('reader','getBookContext getAnnotations addAnnotation deleteAnnotation invalidateContent'),source:ns('source','list search exploreMenus explore openBook openSearch invalidate'),
 audio:{player:ns('audio.player','play pause resume toggle stop seek seekBy next previous jumpTo setQueue setSpeed setTimer getState'),ambient:ns('audio.ambient','play setVolume setMasterVolume pause resume stop setFollowPrimary setTimer getState')},
 ui:ns('ui','toast openPanel loginWeb verifyWeb emitSearch postPanelMessage'),log:ns('log','debug info warn error'),sleep:ms=>invoke('sleep',ms)};
 for(const k of ['aesEncrypt','aesDecrypt','base64Decode']){const f=q.crypto[k];q.crypto[k]=(...a)=>new Uint8Array(f(...a));}return q;})();\n`;
  }

  private static require(manifest: QingyeManifest, permission: string): void {
    if (!manifest.permissions.includes(permission)) throw new Error('plugin_permission: ' + permission);
  }

  static allowNetwork(manifest: QingyeManifest, address: string): void {
    QingyeRuntime.require(manifest, 'network');
    const parsed = url.URL.parseURL(address);
    const host = parsed.hostname.toLowerCase();
    if (parsed.protocol !== 'https:' || parsed.username || parsed.password ||
      !manifest.domains.some((domain: string): boolean => domain === host ||
        (domain.startsWith('*.') && host.endsWith(domain.slice(1))))) throw new Error('plugin_host');
  }

  private static async request(manifest: QingyeManifest, call: QingyeHttpOptions): Promise<QingyeHttpResult> {
    QingyeRuntime.allowNetwork(manifest, call.url);
    const options: HttpRequestOptions = { method: call.method || 'GET', headers: call.headers, body: call.body,
      charset: call.charset, timeout: call.timeoutMs ?? 15000, autoRedirect: false };
    const response = await HttpClient.request(call.url, options);
    const result = new QingyeHttpResult();
    result.status = response.statusCode;
    result.headers = response.headers;
    result.text = response.body;
    result.url = response.url ?? call.url;
    return result;
  }

  private static async storage(path: string): Promise<Map<string, QingyeKvEntry>> {
    const current = QingyeRuntime.stores.get(path);
    if (current) return current;
    const values = new Map<string, QingyeKvEntry>();
    if (fileIo.accessSync(path)) {
      const stored: Record<string, QingyeKvEntry> = JSON.parse(await fileIo.readText(path));
      for (const key of Object.keys(stored)) values.set(key, stored[key]);
    }
    QingyeRuntime.stores.set(path, values);
    return values;
  }

  private static serialized(values: Map<string, QingyeKvEntry>): string {
    const record: Record<string, QingyeKvEntry> = {};
    values.forEach((value: QingyeKvEntry, key: string): void => { record[key] = value; });
    return JSON.stringify(record);
  }

  private static async save(path: string, values: Map<string, QingyeKvEntry>): Promise<void> {
    const content = QingyeRuntime.serialized(values);
    if (content.length > 8 * 1024 * 1024) throw new Error('plugin_storage');
    const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try { await fileIo.write(file.fd, content); } finally { await fileIo.close(file); }
    QingyeRuntime.stores.set(path, values);
  }

  static forget(manifest: QingyeManifest): void {
    QingyeRuntime.stores.delete(manifest.archive + '.kv');
    QingyeRuntime.stores.delete(manifest.archive + '.config');
  }

  private static async kv(path: string, name: string, args: Object[]): Promise<string> {
    const store = new Map<string, QingyeKvEntry>(await QingyeRuntime.storage(path));
    const key = String(args[0] ?? '');
    store.forEach((item: QingyeKvEntry, k: string): void => {
      if (item.expires > 0 && item.expires <= Date.now()) store.delete(k);
    });
    if (name === 'get') return JSON.stringify(store.get(key)?.value ?? args[1] ?? null);
    if (name === 'keys') return JSON.stringify(Array.from(store.keys()));
    if (name === 'usage') return JSON.stringify({ bytes: QingyeRuntime.serialized(store).length, limitBytes: 8 * 1024 * 1024, keyCount: store.size });
    if (name === 'getMany') {
      const keys: string[] = JSON.parse(JSON.stringify(args[0]));
      const result: Record<string, Object> = {};
      for (const item of keys.slice(0, 500)) {
        const value = store.get(item);
        if (value) result[item] = value.value;
      }
      return JSON.stringify(result);
    }
    let removed = 0;
    if (name === 'set') {
      const entry = new QingyeKvEntry();
      entry.value = args[1];
      const options: QingyeKvOptions = JSON.parse(JSON.stringify(args[2] ?? {}));
      entry.expires = options.ttlMs ? Date.now() + options.ttlMs : 0;
      store.set(key, entry);
    } else if (name === 'setMany') {
      const entries: Record<string, Object> = JSON.parse(JSON.stringify(args[0]));
      const options: QingyeKvOptions = JSON.parse(JSON.stringify(args[1] ?? {}));
      for (const item of Object.keys(entries).slice(0, 500)) {
        const entry = new QingyeKvEntry();
        entry.value = entries[item];
        entry.expires = options.ttlMs ? Date.now() + options.ttlMs : 0;
        store.set(item, entry);
      }
    } else if (name === 'delete') store.delete(key);
    else if (name === 'deleteMany') {
      const keys: string[] = JSON.parse(JSON.stringify(args[0]));
      for (const item of keys.slice(0, 500)) if (store.delete(item)) removed++;
    }
    else if (name === 'deletePrefix') {
      for (const item of Array.from(store.keys())) if (item.startsWith(key) && store.delete(item)) removed++;
    } else throw new Error('plugin_method');
    await QingyeRuntime.save(path, store);
    return name === 'deleteMany' || name === 'deletePrefix' ? JSON.stringify(removed) : 'true';
  }

  private static async config(manifest: QingyeManifest, name: string, args: Object[]): Promise<string> {
    const path = manifest.archive + '.config';
    const stored = new Map<string, QingyeKvEntry>(await QingyeRuntime.storage(path));
    const key = String(args[0] ?? '');
    if (name === 'set') {
      const setting = (manifest.settings ?? []).find(item => item.key === key && item.type !== 'secret');
      if (!setting) throw new Error('plugin_setting');
      const result = new QingyeKvEntry();
      result.value = JSON.parse(transformText(JSON.stringify(new QingyeSettingInput(setting, args[1])), 17));
      stored.set(key, result);
      await QingyeRuntime.save(path, stored);
      return 'true';
    }
    const result: Record<string, Object> = {};
    for (const setting of manifest.settings ?? []) {
      if (setting.type === 'secret') continue;
      const value: Object = JSON.parse(transformText(JSON.stringify(new QingyeSettingInput(setting, stored.get(setting.key)?.value)), 17));
      result[setting.key] = value;
    }
    return JSON.stringify(key ? result[key] ?? null : result);
  }

  private static async secret(id: string, name: string, args: Object[]): Promise<string> {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('jianting.qy.' + id + '.' + String(args[0])));
    if (name === 'set') {
      query.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(String(args[1])));
      query.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(query);
      return 'true';
    }
    try {
      if (name === 'delete') { await asset.remove(query); return 'true'; }
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const rows = await asset.query(query);
      const value = rows[0]?.get(asset.Tag.SECRET);
      return JSON.stringify(value instanceof Uint8Array ? util.TextDecoder.create('utf-8').decodeToString(value) : '');
    } catch (error) {
      const failure: BusinessError = error;
      if (failure.code === 24000002) return '""';
      throw new Error('plugin_secret');
    }
  }

  private static bytes(value: Object): Uint8Array {
    if (typeof value === 'string') return new util.TextEncoder().encodeInto(value);
    const numbers: number[] = JSON.parse(JSON.stringify(value));
    return new Uint8Array(numbers);
  }

  private static hex(value: string): number[] {
    const bytes: number[] = [];
    for (let i = 0; i < value.length; i += 2) bytes.push(parseInt(value.slice(i, i + 2), 16));
    return bytes;
  }

  private static crypto(name: string, args: Object[]): string {
    if (name === 'base64Encode') return JSON.stringify(new util.Base64Helper().encodeToStringSync(QingyeRuntime.bytes(args[0])));
    if (name === 'base64Decode') return JSON.stringify(Array.from(new util.Base64Helper().decodeSync(String(args[0]))));
    if (name === 'hash') {
      const output: number[] = JSON.parse(JSON.stringify(NativeSourceCrypto.run('hash', [args[0], Array.from(QingyeRuntime.bytes(args[1]))])));
      return JSON.stringify(output.map((n: number): string => n.toString(16).padStart(2, '0')).join(''));
    }
    const options: Record<string, string> = JSON.parse(JSON.stringify(args[0]));
    if (name === 'aesEncrypt' || name === 'aesDecrypt') {
      return JSON.stringify(NativeSourceCrypto.run(name === 'aesEncrypt' ? 'encrypt' : 'decrypt',
        ['AES/' + (options['mode'] ?? 'CBC') + '/' + (options['padding'] ?? 'PKCS7'),
          Array.from(QingyeRuntime.bytes(args[1])), QingyeRuntime.hex(options['keyHex']), QingyeRuntime.hex(options['ivHex'] ?? '')]));
    }
    throw new Error('plugin_method');
  }

  static async invoke(id: string, version: string, manifest: QingyeManifest, name: string, args: Object[],
    extension?: QingyeHostExtension): Promise<string> {
    if (name === 'env.info') return JSON.stringify(new QingyeEnvironment(id, version));
    if (name.startsWith('config.')) return QingyeRuntime.config(manifest, name.slice(7), args);
    if (name.startsWith('kv.')) { QingyeRuntime.require(manifest, 'storage'); return QingyeRuntime.kv(manifest.archive + '.kv', name.slice(3), args); }
    if (name.startsWith('secrets.')) { QingyeRuntime.require(manifest, 'secrets'); return QingyeRuntime.secret(id, name.slice(8), args); }
    if (name.startsWith('crypto.')) return QingyeRuntime.crypto(name.slice(7), args);
    if (name === 'http.request') return JSON.stringify(await QingyeRuntime.request(manifest, JSON.parse(JSON.stringify(args[0]))));
    if (name === 'http.batch') {
      const calls: QingyeHttpOptions[] = JSON.parse(JSON.stringify(args[0]));
      const results: QingyeHttpResult[] = [];
      for (let i = 0; i < calls.length; i += 6) results.push(...await Promise.all(calls.slice(i, i + 6).map(call => QingyeRuntime.request(manifest, call))));
      return JSON.stringify(results);
    }
    if (name.startsWith('log.')) return 'null';
    if (name === 'sleep') { await new Promise<void>(resolve => setTimeout(resolve, Math.min(Number(args[0]), 2000))); return 'null'; }
    if (name === 'reader.getBookContext') QingyeRuntime.require(manifest, 'bookshelf.read');
    if (name === 'reader.invalidateContent') QingyeRuntime.require(manifest, 'reader.content');
    if (name === 'source.openRoute') QingyeRuntime.require(manifest, 'source.manage');
    else if (name.startsWith('source.') && name !== 'source.invalidate' && name !== 'source.openSearch') QingyeRuntime.require(manifest, 'source.read');
    if (name === 'plugin.openRoute') QingyeRuntime.require(manifest, 'plugin.manage');
    if (name === 'ui.copyText') QingyeRuntime.require(manifest, 'clipboard.write');
    if (extension) return extension(name, args);
    throw new Error('plugin_method: ' + name);
  }
}

class QingyeCapabilities {
  contentProcessorDeferred: boolean = true;
  readerInvalidateContent: boolean = true;
  kvBatch: boolean = true;
}

class QingyeEnvironment {
  pluginId: string;
  version: string;
  platform: string = 'harmonyos';
  locale: string = 'zh-CN';
  darkMode: boolean = AppAppearance.current.darkMode;
  capabilities: QingyeCapabilities = new QingyeCapabilities();
  constructor(id: string, version: string) { this.pluginId = id; this.version = version; }
}

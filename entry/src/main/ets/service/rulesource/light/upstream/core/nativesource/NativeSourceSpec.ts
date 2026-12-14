/**
 * 原生书源的定义格式：解析、校验，以及与书源表字段之间的打包/还原。
 *
 * 原生书源不新增数据库列：完整定义以 JSON 存进 jsLib 字段（以 "nativeSource" 键开头作为标记），
 * 其余列只保留名称、分组、请求头等列表与请求层需要的信息。这样备份、云同步、导入导出都沿用现有通道。
 *
 * 本文件不依赖系统 API，可直接在 Node 回归脚本中加载。
 */

import { HttpRetryPolicy } from '../http/HttpRetryPolicy';
import type { HttpRetrySpec } from '../http/HttpRetryPolicy';
import { NativeExpr } from './NativeExpr';
import { NativeJsPrelude } from './NativeJsPrelude';
import type { NativeValue } from './NativeExpr';

export interface NativeVarSpec {
  key: string;
  label?: string;
  options?: (string | number)[];
  default?: string | number;
  /** 是否在发现页显示为筛选项。 */
  filter?: boolean;
  /** js 里的函数名：打开书源设置页时运行它取选项列表（例如测速后列出可用线路），失败时用 options。 */
  optionsScript?: string;
  /**
   * 显示条件，= 开头的表达式，只能读 vars（其他变量的当前值）。为假时这一项不出现在发现页筛选栏和书源设置页，
   * 已保存的值保留、规则里照常能读。用来做联动：例如“源站”按“模式”拆成几项，只显示当前模式的那一项。
   */
  when?: string;
  /**
   * 密钥变量（API key 这类）：设置页按密码输入，值和登录凭据存在一起，不随书源导出，也不进备份和云同步。
   * 规则里照常用 vars.名称 读取。不能带 options、filter、optionsScript 或 default（default 会随书源导出）。
   */
  secret?: boolean;
}

/** 听书音色：id 是传给接口的值，name 是显示名。 */
export interface NativeVoiceSpec {
  id: string;
  name: string;
}

export interface NativeRequestSpec {
  url?: string;
  method?: string;
  headers?: Record<string, string>;
  body?: NativeValue;
  /**
   * 用内置浏览器加载并取渲染后的页面，用于必须执行网页自身脚本的站点。
   * 写成对象时可以等指定元素出现再取：{ "waitFor": "选择器", "timeout": 秒 }。
   */
  webView?: boolean | NativeWebViewSpec;
  /** 请求参数与表单的编码，如 gbk；不写为 UTF-8。响应的解码由应用自动识别。 */
  charset?: string;
  /** 请求失败后的重试次数，0 到 3。 */
  retry?: number | HttpRetrySpec;
}

export interface NativeWebViewSpec {
  /** CSS 选择器：等这个元素出现后再取页面。 */
  waitFor?: string;
  /** 最长等待秒数，默认 15，上限 60。 */
  timeout?: number;
}

/** 点一下发一个请求、把结果提示给用户的动作。open 有值时改为在应用内打开这个网页。 */
export interface NativeActionSpec extends NativeRequestSpec {
  label: string;
  /** js 里的函数名：点击后运行它，返回的文字作为提示。写了 script 就不发 url 请求。 */
  script?: string;
  when?: string;
  open?: string;
  /** 请求完成后提示给用户的文字。 */
  message?: string;
}

export interface NativeLoginFieldSpec {
  key: string;
  label?: string;
  /** 为 true 时按密码输入，内容不显示也不保存。 */
  secret?: boolean;
}

export interface NativeLoginSubmitSpec extends NativeRequestSpec {
  /** 求值为真表示登录成功。 */
  ok: string;
  /** 登录成功后要保存的凭据，之后通过 login.token 读取。 */
  token?: string;
  /** 可选：账号显示名，通过 login.user 读取。 */
  user?: string;
  /** 失败时提示给用户的文字。 */
  message?: string;
}

/** 先取一次、之后复用的值（如访问令牌）。只能在这里声明，规则不能随处写入状态。 */
export interface NativeCacheSpec extends NativeRequestSpec {
  /** 从响应里取出要保存的值。 */
  value: string;
  /** 有效期（秒），默认 600。到期后下次用到时重新获取。 */
  ttl?: number;
  when?: string;
}

export interface NativeLoginCheckSpec extends NativeRequestSpec {
  /** 求值为真表示已登录。 */
  ok: string;
  /** 可选：账号显示名。 */
  name?: string;
}

export interface NativeLoginSpec {
  /** 登录页地址，在应用内置浏览器中打开。使用表单登录时可以不写。 */
  url?: string;
  /** 表单登录：要用户填写的项。填写的值在 submit 和 sendCode 里通过 form.名称 读取。 */
  form?: NativeLoginFieldSpec[];
  /** 表单登录：提交登录的请求。 */
  submit?: NativeLoginSubmitSpec;
  /** 脚本登录：js 里的函数名，拿到 ctx.form 自己完成登录，成功时调用 login.save(令牌, 用户名)。代替 submit。 */
  script?: string;
  /** 表单登录：发送验证码之类的辅助请求。 */
  sendCode?: NativeActionSpec;
  /** 登录成功后应当存在的 Cookie 名，用于判断登录状态。 */
  cookies?: string[];
  check?: NativeLoginCheckSpec;
}

export interface NativeScriptLimitsSpec {
  requests?: number;
}

export interface NativeStageSpec extends NativeRequestSpec {
  /**
   * js 里的函数名：由它代替请求取得这个阶段的“页面”，函数里可以同步发请求、读写变量。返回值之后照常
   * 交给 list、fields 等规则；不写 list、fields 时按返回数组的每一项、同名键取值。
   */
  script?: string;
  let?: Record<string, NativeValue>;
  /** 求值结果非空时视为接口报错，文本即错误信息。 */
  fail?: string;
  list?: string;
  fields?: Record<string, NativeValue>;
  /**
   * 这个阶段自己的限流，写法同顶层 rate（"次数/毫秒" 或毫秒间隔）。写了就按阶段单独排队、不占顶层的名额；
   * 写 0 表示这个阶段不限流；不写沿用顶层。阶段里的翻页、附加请求和脚本请求都算这个阶段的。
   */
  rate?: string | number;
}

export interface NativeMenuSpec {
  title: string;
  url?: string;
  when?: string;
  /** 当前分类的列表/字段；未写时分别沿用 explore 的配置。 */
  list?: string;
  fields?: Record<string, NativeValue>;
  /** 只在这个分类的请求上附加的请求头，例如个人书架需要的登录凭据。 */
  headers?: Record<string, string>;
  /** 这个分类自己的请求方法与请求体，不写时沿用 explore 的。body 写空串表示不带请求体。 */
  method?: string;
  body?: NativeValue;
  /** 这个分类最多翻到第几页，不写时沿用 explore.maxPage。 */
  maxPage?: number;
}

export interface NativeDynamicMenuSpec extends NativeRequestSpec {
  /**
   * js 里的函数名：由它代替请求返回分类（数组），不发 url 请求。脚本模式下 list 默认取返回的每一项，
   * title 默认 $.title，target 默认 $.url。
   * 打开分类时地址里的 {{ }} 按当前页求值（page、pageIndex 都是页码，可写 {{page-1}}）；脚本只跑一次，page 固定是 1。
   */
  script?: string;
  list?: string;
  title?: string;
  target?: string;
}

export interface NativeExploreSpec extends NativeStageSpec {
  menus?: NativeMenuSpec[];
  dynamicMenus?: NativeDynamicMenuSpec;
  /** 最多翻到第几页：超过时不发请求、直接当作没有更多。站点分页有固定上限、越界就报错时用。 */
  maxPage?: number;
}

export interface NativeDetailSpec extends NativeStageSpec {
  /** 存入书籍变量，后续阶段通过 book.vars.名称 读取。 */
  keep?: Record<string, NativeValue>;
  /** 主请求之后的附加请求，例如作者在一个接口、最新章节在另一个接口。 */
  fetch?: Record<string, NativeFetchSpec>;
}

export interface NativeTocSpec extends NativeStageSpec {
  nextUrl?: string;
  reverse?: boolean;
  /** nextUrl 列出剩余全部目录页时，同时在途的请求数，1 到 32，默认 4。 */
  batch?: number;
}

export interface NativeFetchSpec extends NativeRequestSpec {
  when?: string;
}

export interface NativeReplaceSpec {
  pattern: string;
  with?: string;
  flags?: string;
}

/** 段评与章末评论入口：书源只给数据和地址，气泡与卡片由应用绘制。 */
export interface NativeCommentPageSpec {
  html: string;
  data?: Record<string, NativeValue>;
  title?: string;
  /** 已停用：评论面板多高由读者在宿主里设置。旧书源写了照样通过校验，读取时忽略。 */
  height?: number;
  /** At most three requests, evaluated only after a click. Results bind directly to their names. */
  fetch?: Record<string, NativeFetchSpec>;
}

/**
 * 按段取热评：只请求评论数最多的前 top 段，同时发出、整体限时，任何一段失败都只是不显示卡片。
 * request 里可用 para.index / para.count / para.text；text、likes 再加上请求结果 res。
 */
export interface NativeHotRequestSpec {
  /** 为假时不发热评请求（例如书源自己的热评开关）。 */
  when?: string;
  request: NativeRequestSpec;
  text: string;
  likes?: string;
}

export interface NativeChapterHotSpec extends NativeHotRequestSpec {
  /** 热评作者昵称（text 只给一条文字时用）。 */
  user?: string;
  /** 本章评论总数，数字或文字。 */
  count?: string;
}

export interface NativeHotCommentsSpec extends NativeHotRequestSpec {
  /** 1 到 12，默认 6。 */
  top?: number;
}

export interface NativeCommentsSpec {
  when?: string;
  /** 评论数统计接口，结果绑定为 stats。 */
  stats?: NativeRequestSpec;
  /** 每段评论数：键（或下标）是正文行号，值是条数。 */
  counts?: string;
  /**
   * 每段热评（可选）。写成表达式时，结果的键（或下标）是段落编号，值是文字或 { text, likes }，也可以是
   * [{ line, text, likes }] 一次给出整章；没有气泡的段落只画热评卡，不需要 counts 和段评地址。
   * 写成对象时按段请求，见 NativeHotCommentsSpec，只给有条数的段落。
   */
  hot?: string | NativeHotCommentsSpec;
  /**
   * 本章说卡片上的热评（可选）。写成表达式时结果是文字、{ text, likes, user }、它们的列表，
   * 或 { count, items }；写成对象时发一个请求，结果绑定为 res。与段落热评同时请求、同样限时。
   */
  chapterHot?: string | NativeChapterHotSpec;
  /** 段评页地址，可用 para.index / para.text / para.count。 */
  paragraphUrl?: string;
  /** 整章评论页地址，可用 total。 */
  chapterUrl?: string;
  page?: NativeCommentPageSpec;
  chapterPage?: NativeCommentPageSpec;
  max?: number;
}

/** 正文末尾的链接按钮，点击后在应用内打开网页（例如视频播放页）。 */
export interface NativeLinkSpec {
  label: string;
  /** 点击后在应用内打开的网页。与 request 二选一。 */
  url?: string;
  when?: string;
  /** 点击后发出的请求（点赞、收藏等），结果用 message 提示。 */
  request?: NativeRequestSpec;
  message?: string;
}

/** 正文图片解密（漫画图片与图文正文里的插图）：密钥和 IV 在取正文时算好，应用下载图片后用系统加密框架解密。 */
export interface NativeImageDecodeSpec {
  /** js 中的字节处理函数，与标准加密字段互斥。 */
  script?: string;
  params?: Record<string, NativeValue>;
  processPlainImages?: boolean;
  /** 如 AES/CBC/PKCS5Padding。 */
  algorithm?: string;
  key?: string;
  iv?: string;
  /** 显式编码时 key 是字面值、模板或表达式；省略时保留旧规则语义。 */
  keyEncoding?: 'hex' | 'utf8';
  /** 每张图片前 16 字节作为 IV，仅支持 AES-CBC，不能同时配置 iv。 */
  ivPrefixBytes?: number;
}

/**
 * 视频 HLS 播放列表交给应用接管：播放列表（含直播反复刷新的 m3u8）由应用取回、补全地址后再交给播放器，
 * 分片仍由播放器直接下载。lowLatency 为 false 时去掉 LL-HLS 的分片预告，按普通 HLS 播放。
 */
export interface NativeVideoPlaylistSpec {
  lowLatency?: boolean;
}

export interface NativeContentSpec extends NativeStageSpec {
  comments?: NativeCommentsSpec;
  links?: NativeLinkSpec[];
  fetch?: Record<string, NativeFetchSpec>;
  text?: string;
  images?: string;
  audio?: string;
  /** 视频类书籍这一集的视频流地址，由应用自带的播放页播放。 */
  video?: string;
  /** 当前集的网页播放页，可与 video 同时配置；不会从章节接口地址猜测。 */
  videoPage?: string;
  /** audio / video 为空时给用户看的原因，可读取附加请求的结果；不写时从接口返回的 code/message 归纳。 */
  mediaError?: string;
  /** 取图片、音频时附带的请求头，例如 Referer。 */
  mediaHeaders?: Record<string, string>;
  /** 视频的 HLS 播放列表由应用接管请求，见 NativeVideoPlaylistSpec。 */
  playlist?: NativeVideoPlaylistSpec;
  /** 正文分页地址：一个地址是下一页，列表或多行文本是本章剩余全部分页。 */
  nextUrl?: string;
  /** nextUrl 列出剩余全部分页时，同时在途的请求数，1 到 32，默认 4。 */
  batch?: number;
  imageDecode?: NativeImageDecodeSpec;
  replace?: NativeReplaceSpec[];
}

/**
 * Literal cover parameters, shared by search, explore and detail. IV is hex or a 16-byte file prefix.
 * script names a js function (bytes, ctx) => bytes for formats AES cannot describe; it runs in the same
 * image-only sandbox as content.imageDecode.script and excludes the AES fields.
 */
export interface NativeCoverDecodeSpec {
  algorithm?: string;
  key?: string;
  keyEncoding?: 'hex' | 'utf8';
  iv?: string;
  ivPrefixBytes?: number;
  script?: string;
  params?: Record<string, NativeValue>;
}

export interface NativeSourceDefinition {
  coverDecode?: NativeCoverDecodeSpec;
  /** 封面专用请求头，覆盖顶层 headers，支持模板/表达式。 */
  coverHeaders?: Record<string, string>;
  nativeSource: number;
  name: string;
  url: string;
  group?: string;
  comment?: string;
  /** text | audio | comic | video */
  type?: string;
  enabled?: boolean;
  enabledExplore?: boolean;
  rate?: string;
  headers?: Record<string, string>;
  /** 所有请求参数与表单的默认编码，如 gbk；阶段（或脚本请求）上写的 charset 优先。 */
  charset?: string;
  vars?: NativeVarSpec[];
  /** 函数库：用 fn 定义的纯计算函数，供表达式调用。 */
  lib?: string;
  /** JS 函数库：顶层定义的函数可在表达式里按名调用，函数里通过 native.名称 使用内置函数。只做纯计算。 */
  js?: string;
  /** 脚本阶段的预算：每次阶段运行最多发多少个请求（默认 30，上限 100）。 */
  scriptLimits?: NativeScriptLimitsSpec;
  login?: NativeLoginSpec;
  /** 可选的听书音色。用户在听书页选中的 id 存在书籍变量里，规则通过 book.vars.custom 读取。 */
  voices?: NativeVoiceSpec[];
  cache?: Record<string, NativeCacheSpec>;
  /** 书源设置页里的动作按钮（签到、打开个人中心等）。 */
  actions?: NativeActionSpec[];
  let?: Record<string, NativeValue>;
  search?: NativeStageSpec;
  explore?: NativeExploreSpec;
  detail?: NativeDetailSpec;
  toc?: NativeTocSpec;
  content?: NativeContentSpec;
}

export class NativeSourceSpec {
  static readonly FORMAT: string = 'native';
  static readonly VERSION: number = 1;
  static readonly SEARCH_MARKER: string = 'native:search';
  /** 可以写 script 的阶段。 */
  static readonly SCRIPT_STAGES: string[] = ['search', 'explore', 'detail', 'toc', 'content'];

  /** 定义里所有指向 js 函数的地方：阶段 script、脚本分类、动作按钮、动态选项、脚本登录。 */
  static scriptRefs(definition: NativeSourceDefinition): Array<{ path: string, fn: NativeValue }> {
    const refs: Array<{ path: string, fn: NativeValue }> = [];
    if (definition.coverDecode && definition.coverDecode.script !== undefined) {
      refs.push({ path: 'coverDecode.script', fn: definition.coverDecode.script });
    }
    if (definition.content?.imageDecode?.script !== undefined) {
      refs.push({ path: 'content.imageDecode.script', fn: definition.content.imageDecode.script });
    }
    const raw = definition as NativeValue as Record<string, NativeValue>;
    for (const name of NativeSourceSpec.SCRIPT_STAGES) {
      const stage = raw[name] as NativeStageSpec | undefined;
      if (stage && stage.script !== undefined) refs.push({ path: `${name}.script`, fn: stage.script });
    }
    (Array.isArray(definition.actions) ? definition.actions : []).forEach((action: NativeActionSpec, i: number): void => {
      if (action && action.script !== undefined) refs.push({ path: `actions[${i}].script`, fn: action.script });
    });
    for (const item of Array.isArray(definition.vars) ? definition.vars : []) {
      if (item && item.optionsScript !== undefined) refs.push({ path: `vars.${item.key}.optionsScript`, fn: item.optionsScript });
    }
    const dynamicMenus = definition.explore ? definition.explore.dynamicMenus : undefined;
    if (dynamicMenus && typeof dynamicMenus === 'object' && dynamicMenus.script !== undefined) {
      refs.push({ path: 'explore.dynamicMenus.script', fn: dynamicMenus.script });
    }
    const login = definition.login;
    if (login && typeof login === 'object') {
      if (login.script !== undefined) refs.push({ path: 'login.script', fn: login.script });
      if (login.sendCode && login.sendCode.script !== undefined) {
        refs.push({ path: 'login.sendCode.script', fn: login.sendCode.script });
      }
    }
    return refs;
  }

  /** 定义里所有 script 指向的函数名（去重），导入时检查它们在 js 里存在。 */
  static scriptFunctions(definition: NativeSourceDefinition): string[] {
    const names: string[] = [];
    for (const ref of NativeSourceSpec.scriptRefs(definition)) {
      const fn = typeof ref.fn === 'string' ? ref.fn.trim() : '';
      if (fn && names.indexOf(fn) < 0) names.push(fn);
    }
    return names;
  }
  static readonly EXPLORE_MARKER: string = 'native:explore';

  private static unpackCache: Map<string, NativeSourceDefinition> = new Map();

  /** jsLib 字段里存的是不是原生书源定义。 */
  static isPacked(jsLib: string): boolean {
    return /^\s*\{\s*"nativeSource"\s*:/.test(jsLib || '');
  }

  /** 导入的 JSON 对象是不是原生书源。 */
  static isDefinitionObject(value: NativeValue): boolean {
    if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
    return value['sourceFormat'] === NativeSourceSpec.FORMAT || typeof value['nativeSource'] === 'number';
  }

  /** 从导入对象整理出定义；不合法时抛出带原因的错误。 */
  static fromObject(value: NativeValue): NativeSourceDefinition {
    if (!NativeSourceSpec.isDefinitionObject(value)) throw new Error('不是原生书源：缺少 "sourceFormat": "native"');
    const raw = value as Record<string, NativeValue>;
    const version = Number(raw['version'] || raw['nativeSource'] || NativeSourceSpec.VERSION);
    if (version > NativeSourceSpec.VERSION) {
      throw new Error(`该原生书源需要更新版本的应用（格式版本 ${version}）`);
    }
    const definition: Record<string, NativeValue> = { nativeSource: NativeSourceSpec.VERSION };
    for (const key of Object.keys(raw)) {
      if (key === 'sourceFormat' || key === 'version' || key === 'nativeSource') continue;
      definition[key] = raw[key];
    }
    definition['name'] = String(raw['name'] || '').trim();
    definition['url'] = String(raw['url'] || '').trim();
    const errors = NativeSourceSpec.validate(definition as NativeSourceDefinition);
    if (errors.length > 0) throw new Error(errors.slice(0, 5).join('；'));
    return definition as NativeSourceDefinition;
  }

  /** 导出给用户的对象：把内部标记换回 sourceFormat/version。 */
  static toExportObject(definition: NativeSourceDefinition): Record<string, NativeValue> {
    const out: Record<string, NativeValue> = {
      sourceFormat: NativeSourceSpec.FORMAT,
      version: definition.nativeSource || NativeSourceSpec.VERSION
    };
    const raw = definition as NativeValue as Record<string, NativeValue>;
    for (const key of Object.keys(raw)) {
      if (key !== 'nativeSource') out[key] = raw[key];
    }
    return out;
  }

  static pack(definition: NativeSourceDefinition): string {
    const ordered: Record<string, NativeValue> = { nativeSource: definition.nativeSource || NativeSourceSpec.VERSION };
    const raw = definition as NativeValue as Record<string, NativeValue>;
    for (const key of Object.keys(raw)) {
      if (key !== 'nativeSource') ordered[key] = raw[key];
    }
    return JSON.stringify(ordered);
  }

  static unpack(jsLib: string): NativeSourceDefinition | null {
    if (!NativeSourceSpec.isPacked(jsLib)) return null;
    const cached = NativeSourceSpec.unpackCache.get(jsLib);
    if (cached) return cached;
    try {
      const parsed = JSON.parse(jsLib) as NativeSourceDefinition;
      if (NativeSourceSpec.unpackCache.size >= 64) NativeSourceSpec.unpackCache.clear();
      NativeSourceSpec.unpackCache.set(jsLib, parsed);
      return parsed;
    } catch (e) {
      return null;
    }
  }

  static bookSourceType(definition: NativeSourceDefinition): number {
    const type = String(definition.type || 'text').toLowerCase();
    if (type === 'audio') return 1;
    if (type === 'comic' || type === 'image') return 2;
    return 0;
  }

  /** Decoded AES key length in bytes, or -1 when the key or its encoding is malformed. */
  static coverKeyBytes(spec: NativeCoverDecodeSpec): number {
    if (typeof spec.key !== 'string' || !spec.key || spec.key.length > 128) return -1;
    if (spec.keyEncoding === 'utf8') {
      // Same byte count util.TextEncoder produces (lone surrogates become U+FFFD), without a platform import.
      let bytes = 0;
      for (let i = 0; i < spec.key.length; i++) {
        const code = spec.key.charCodeAt(i);
        const next = spec.key.charCodeAt(i + 1);
        if (code < 0x80) bytes += 1;
        else if (code < 0x800) bytes += 2;
        else if (code >= 0xD800 && code <= 0xDBFF && next >= 0xDC00 && next <= 0xDFFF) { bytes += 4; i++; }
        else bytes += 3;
      }
      return bytes;
    }
    if (spec.keyEncoding !== undefined && spec.keyEncoding !== 'hex') return -1;
    return /^(?:[a-f0-9]{2})+$/i.test(spec.key) ? spec.key.length / 2 : -1;
  }

  static validate(definition: NativeSourceDefinition): string[] {
    const errors: string[] = [];
    const cover = definition.coverDecode;
    if (cover && cover.script !== undefined) {
      if ([cover.algorithm, cover.key, cover.iv, cover.keyEncoding, cover.ivPrefixBytes]
        .some((value: NativeValue): boolean => value !== undefined)) {
        errors.push('coverDecode.script 不能与 algorithm/key/iv/keyEncoding/ivPrefixBytes 混用');
      }
      if (cover.params !== undefined && (!cover.params || typeof cover.params !== 'object' || Array.isArray(cover.params))) {
        errors.push('coverDecode.params 必须是对象');
      }
    } else if (cover !== undefined) {
      if (cover && cover.params !== undefined) errors.push('coverDecode.params 需要 script');
      if (!cover || !/^AES\/CBC\/(?:PKCS5|PKCS7|No)Padding$/i.test(cover.algorithm || '') ||
        ![16, 24, 32].includes(NativeSourceSpec.coverKeyBytes(cover)) ||
        (cover.ivPrefixBytes === 16 ? !!cover.iv :
          (cover.ivPrefixBytes !== undefined && cover.ivPrefixBytes !== 0) || !/^[a-f0-9]{32}$/i.test(cover.iv || ''))) {
        errors.push('coverDecode 需要 AES/CBC/PKCS7Padding 或 AES/CBC/NoPadding、16/24/32 字节的 key，以及 iv 或 ivPrefixBytes:16');
      }
    }
    if (!definition.name) errors.push('缺少书源名称 name');
    if (!/^https?:\/\//i.test(definition.url || '')) errors.push('书源地址 url 必须以 http:// 或 https:// 开头');
    if (!definition.search && !definition.explore) errors.push('至少需要 search 或 explore 其中之一');
    const type = String(definition.type || 'text').toLowerCase();
    if (['text', 'audio', 'comic', 'image', 'video'].indexOf(type) < 0) {
      errors.push('type 只能是 text、audio、comic 或 video');
    }

    const keys: Set<string> = new Set();
    for (const item of definition.vars || []) {
      if (!item || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(item.key || '')) {
        errors.push('vars 里的 key 只能用字母、数字和下划线');
        continue;
      }
      if (keys.has(item.key)) errors.push(`vars 里的 key 重复：${item.key}`);
      keys.add(item.key);
      if (item.options !== undefined && !Array.isArray(item.options)) errors.push(`vars.${item.key}.options 必须是数组`);
      if (Array.isArray(item.options) && item.options.some((option: string | number): boolean =>
        typeof option !== 'string' && (typeof option !== 'number' || !Number.isFinite(option)))) {
        errors.push(`vars.${item.key}.options 每一项必须是字符串或有限数字`);
      }
      if (item.default !== undefined && typeof item.default !== 'string' &&
        (typeof item.default !== 'number' || !Number.isFinite(item.default))) errors.push(`vars.${item.key}.default 必须是字符串或有限数字`);
      if (item.secret !== undefined && typeof item.secret !== 'boolean') errors.push(`vars.${item.key}.secret 必须是 true 或 false`);
      if (item.secret === true) {
        if (item.options !== undefined || item.filter !== undefined || item.optionsScript !== undefined) {
          errors.push(`vars.${item.key} 是密钥变量（secret），不能带 options、filter 或 optionsScript`);
        }
        if (item.default !== undefined) errors.push(`vars.${item.key} 是密钥变量（secret），不能写 default：默认值会随书源导出`);
      }
      if (item.when !== undefined) {
        // 显示条件在筛选栏里同步求值，只认表达式，不能是选择器或模板。
        if (typeof item.when !== 'string' || item.when.trim().charAt(0) !== '=') {
          errors.push(`vars.${item.key}.when 必须是 = 开头的表达式，例如 "= vars.mode == '小说'"`);
        } else {
          const whenError = NativeExpr.check(item.when.trim().substring(1));
          if (whenError) errors.push(`vars.${item.key}.when：${whenError}`);
        }
      }
    }

    if (definition.lib !== undefined && typeof definition.lib !== 'string') {
      errors.push('lib 必须是字符串');
    } else if (definition.lib) {
      const problem = NativeExpr.checkLibrary(definition.lib);
      if (problem) errors.push(`lib：${problem}`);
    }
    if (definition.js !== undefined && typeof definition.js !== 'string') {
      errors.push('js 必须是字符串');
    } else if (definition.js && definition.js.length > NativeJsPrelude.MAX_CODE_LENGTH) {
      errors.push(`js 太长：上限 ${Math.round(NativeJsPrelude.MAX_CODE_LENGTH / 1024)} KB`);
    }
    if (typeof definition.js !== 'string' || !definition.js.trim()) {
      // 函数名写错或漏定义时运行到才报错，有的位置（cache 等）出错还会被吞掉，所以导入时就拦下。
      for (const call of NativeSourceSpec.undefinedCalls(definition).slice(0, 5)) {
        errors.push(`${call.path}：没有名为 “${call.name}” 的函数，lib 和内置函数里都没有`);
      }
    }
    for (const ref of NativeSourceSpec.scriptRefs(definition)) {
      if (typeof ref.fn !== 'string' || !NativeJsPrelude.isIdentifier(ref.fn.trim())) {
        errors.push(`${ref.path} 必须是 js 里的函数名`);
      } else if (!definition.js || !definition.js.trim()) {
        errors.push(`${ref.path} 需要在 js 里定义函数 ${ref.fn.trim()}`);
      }
    }
    if (definition.scriptLimits !== undefined) {
      const limits = definition.scriptLimits;
      const requests = limits && typeof limits === 'object' ? limits.requests : undefined;
      if (!limits || typeof limits !== 'object' || (requests !== undefined &&
        !(Number.isInteger(requests) && requests >= 1 && requests <= 100))) {
        errors.push('scriptLimits.requests 必须是 1 到 100 的整数');
      }
    }
    if (definition.voices !== undefined) {
      if (!Array.isArray(definition.voices)) {
        errors.push('voices 必须是数组');
      } else if (definition.voices.some((voice: NativeVoiceSpec): boolean =>
        !voice || String(voice.id === undefined ? '' : voice.id) === '' || !voice.name)) {
        errors.push('voices 的每一项都需要 id 和 name');
      }
    }
    NativeSourceSpec.checkValues(definition.let, 'let', errors);
    NativeSourceSpec.checkValues(definition.headers, 'headers', errors);
    if (definition.coverHeaders !== undefined && (!definition.coverHeaders ||
      typeof definition.coverHeaders !== 'object' || Array.isArray(definition.coverHeaders) ||
      Object.values(definition.coverHeaders).some((value: string): boolean => typeof value !== 'string'))) {
      errors.push('coverHeaders 必须是请求头名称到字符串的对象');
    }
    NativeSourceSpec.checkValues(definition.coverHeaders, 'coverHeaders', errors);
    if (definition.cache !== undefined) {
      if (!definition.cache || typeof definition.cache !== 'object' || Array.isArray(definition.cache)) {
        errors.push('cache 必须是对象');
      } else {
        for (const name of Object.keys(definition.cache)) {
          const entry = definition.cache[name];
          if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) errors.push(`cache 的名称只能用字母、数字和下划线：${name}`);
          if (!entry || !entry.url || !entry.value) errors.push(`cache.${name} 需要 url 和 value`);
        }
        NativeSourceSpec.checkValues(definition.cache, 'cache', errors);
      }
    }
    if (definition.actions !== undefined) {
      if (!Array.isArray(definition.actions)) {
        errors.push('actions 必须是数组');
      } else {
        for (const action of definition.actions) {
          if (!action || !action.label || (!action.url && !action.open && !action.script)) {
            errors.push('actions 的每一项都需要 label，以及 url、open 或 script');
          }
        }
        NativeSourceSpec.checkValues(definition.actions, 'actions', errors);
      }
    }
    if (definition.login !== undefined) {
      const login = definition.login;
      if (!login || typeof login !== 'object') {
        errors.push('login 必须是对象');
      } else if (!login.url && !login.submit && !login.script) {
        errors.push('login 需要 url（网页登录）、submit（表单登录）或 script（脚本登录）');
      } else if (login.url && !/^https?:\/\//i.test(String(login.url))) {
        errors.push('login.url 必须是以 http:// 或 https:// 开头的登录页地址');
      } else {
        if (login.submit) {
          if (!login.submit.url || !login.submit.ok) errors.push('login.submit 需要 url 和 ok');
          if (!Array.isArray(login.form) || login.form.length === 0) errors.push('表单登录需要 login.form');
          NativeSourceSpec.checkValues(login.submit, 'login.submit', errors);
        }
        for (const field of Array.isArray(login.form) ? login.form : []) {
          if (!field || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(field.key || '')) {
            errors.push('login.form 里的 key 只能用字母、数字和下划线');
          }
        }
        if (login.sendCode) {
          if (!login.sendCode.url && !login.sendCode.script) errors.push('login.sendCode 需要 url 或 script');
          NativeSourceSpec.checkValues(login.sendCode, 'login.sendCode', errors);
        }
        if (login.cookies !== undefined && !Array.isArray(login.cookies)) errors.push('login.cookies 必须是数组');
        if (login.check) {
          if (!login.check.url || !login.check.ok) errors.push('login.check 需要 url 和 ok');
          NativeSourceSpec.checkValues(login.check, 'login.check', errors);
        }
      }
    }
    const stages: Array<[string, NativeStageSpec | undefined]> = [
      ['search', definition.search], ['explore', definition.explore], ['detail', definition.detail],
      ['toc', definition.toc], ['content', definition.content]
    ];
    if (definition.charset !== undefined && typeof definition.charset !== 'string') {
      errors.push('charset 必须是字符串，例如 "gbk"');
    }
    for (const entry of stages) {
      if (entry[1] === undefined) continue;
      if (!entry[1] || typeof entry[1] !== 'object' || Array.isArray(entry[1])) {
        errors.push(`${entry[0]} 必须是对象`);
        continue;
      }
      NativeSourceSpec.checkValues(entry[1], entry[0], errors);
    }
    if (definition.search) {
      if (!definition.search.url && !definition.search.script) errors.push('search 缺少 url');
      NativeSourceSpec.requireBookFields(definition.search, 'search', errors);
    }
    if (definition.explore) {
      const explore = definition.explore;
      if ((!explore.menus || explore.menus.length === 0) && !explore.dynamicMenus) {
        errors.push('explore 需要 menus 或 dynamicMenus');
      }
      if (explore.menus !== undefined && !Array.isArray(explore.menus)) errors.push('explore.menus 必须是数组');
      NativeSourceSpec.checkMaxPage(explore.maxPage, 'explore.maxPage', errors);
      const dynamic = explore.dynamicMenus;
      if (dynamic && (typeof dynamic !== 'object' || Array.isArray(dynamic))) {
        errors.push('explore.dynamicMenus 必须是对象');
      } else if (dynamic && dynamic.script !== undefined) {
        if (dynamic.url) errors.push('explore.dynamicMenus 写了 script 就不要写 url');
      } else if (dynamic && (!dynamic.url || !dynamic.list || !dynamic.title || !dynamic.target)) {
        errors.push('explore.dynamicMenus 需要 url、list、title 和 target，或者写 script');
      }
      if (explore.dynamicMenus || !Array.isArray(explore.menus) || explore.menus.length === 0) {
        NativeSourceSpec.requireBookFields(explore, 'explore', errors);
      }
      for (const [index, menu] of (Array.isArray(explore.menus) ? explore.menus : []).entries()) {
        if (!menu || typeof menu !== 'object' || Array.isArray(menu)) {
          errors.push(`explore.menus[${index}] 必须是对象`);
          continue;
        }
        if (menu.list !== undefined && typeof menu.list !== 'string') errors.push(`explore.menus[${index}].list 必须是字符串`);
        NativeSourceSpec.checkMaxPage(menu.maxPage, `explore.menus[${index}].maxPage`, errors);
        if (menu.fields !== undefined && (!menu.fields || typeof menu.fields !== 'object' || Array.isArray(menu.fields))) {
          errors.push(`explore.menus[${index}].fields 必须是对象`);
        }
        if (menu.url) NativeSourceSpec.requireBookFields(Object.assign({}, explore, {
          list: menu.list === undefined ? explore.list : menu.list,
          fields: menu.fields === undefined ? explore.fields : menu.fields
        }), `explore.menus[${index}]`, errors);
      }
    }
    if (definition.toc) {
      // 脚本阶段可以不写 list 和 fields（按返回数组的每项、同名键取值）；写了 fields 就要写全。
      const scripted = !!definition.toc.script;
      const fields = definition.toc.fields || {};
      if (!definition.toc.list && !scripted) errors.push('toc 缺少 list');
      if (!scripted || definition.toc.fields) {
        if (!fields['title']) errors.push('toc.fields 缺少 title');
        if (!fields['url']) errors.push('toc.fields 缺少 url');
      }
      NativeSourceSpec.checkBatch(definition.toc.batch, 'toc.batch', errors);
    }
    for (const stageName of NativeSourceSpec.RATE_STAGES) {
      const stage = (definition as NativeValue as Record<string, NativeValue>)[stageName];
      if (!stage || typeof stage !== 'object' || Array.isArray(stage)) continue;
      const rate = (stage as Record<string, NativeValue>)['rate'];
      if (rate === undefined) continue;
      if ((typeof rate !== 'string' && typeof rate !== 'number') || !NativeSourceSpec.isRateText(String(rate))) {
        errors.push(`${stageName}.rate 写法不对：写成“次数/毫秒”（如 "8/1000"）或毫秒间隔（如 "1000"），` +
          `写 0 表示这个阶段不限流`);
      }
    }
    if (definition.content) {
      const content = definition.content;
      if (content.videoPage !== undefined && typeof content.videoPage !== 'string') {
        errors.push('content.videoPage 必须是字符串规则');
      }
      if (!content.text && !content.images && !content.audio && !content.video && !content.videoPage && !content.script) {
        errors.push('content 需要 text、images、audio、video、videoPage 或 script 之一');
      }
      if (content.playlist !== undefined) {
        const playlist = content.playlist as NativeValue;
        if (!playlist || typeof playlist !== 'object' || Array.isArray(playlist)) {
          errors.push('content.playlist 必须是对象');
        } else {
          const record = playlist as Record<string, NativeValue>;
          if (record['lowLatency'] !== undefined && typeof record['lowLatency'] !== 'boolean') {
            errors.push('content.playlist.lowLatency 必须是 true 或 false');
          }
          const unknown = Object.keys(record).filter((key: string): boolean => key !== 'lowLatency');
          if (unknown.length > 0) errors.push(`content.playlist 不支持字段：${unknown.join('、')}`);
        }
      }
      if (content.replace !== undefined && !Array.isArray(content.replace)) errors.push('content.replace 必须是数组');
      NativeSourceSpec.checkBatch(content.batch, 'content.batch', errors);
      if (content.links !== undefined) {
        if (!Array.isArray(content.links)) {
          errors.push('content.links 必须是数组');
        } else if (content.links.some((link: NativeLinkSpec): boolean =>
          !link || !link.label || (!link.url && !(link.request && link.request.url)))) {
          errors.push('content.links 的每一项都需要 label，以及 url 或 request');
        }
      }
      if (content.imageDecode !== undefined) {
        const decode = content.imageDecode;
        if (decode && decode.script !== undefined) {
          if ([decode.algorithm, decode.key, decode.iv, decode.keyEncoding, decode.ivPrefixBytes]
            .some((value: NativeValue): boolean => value !== undefined)) {
            errors.push('content.imageDecode.script 不能与 algorithm/key/iv/keyEncoding/ivPrefixBytes 混用');
          }
          if (decode.params !== undefined && (!decode.params || typeof decode.params !== 'object' || Array.isArray(decode.params))) {
            errors.push('content.imageDecode.params 必须是对象');
          }
          if (decode.processPlainImages !== undefined && typeof decode.processPlainImages !== 'boolean') {
            errors.push('content.imageDecode.processPlainImages 必须是布尔值');
          }
        } else {
          if (decode && (decode.params !== undefined || decode.processPlainImages !== undefined)) {
            errors.push('content.imageDecode.params/processPlainImages 需要 script');
          }
          if (!decode || !decode.algorithm || !decode.key) {
            errors.push('content.imageDecode 需要 algorithm 和 key');
          } else if (!/^(aes|desede|3des)\//i.test(String(decode.algorithm))) {
            errors.push('content.imageDecode.algorithm 只支持 AES 和 3DES，例如 AES/CBC/PKCS5Padding');
          }
          if (decode && decode.keyEncoding !== undefined && !['hex', 'utf8'].includes(decode.keyEncoding)) {
            errors.push('content.imageDecode.keyEncoding 只支持 hex 或 utf8');
          }
          if (decode && decode.keyEncoding !== undefined && typeof decode.key === 'string' &&
            !decode.key.trim().startsWith('=') && !decode.key.includes('{{')) {
            const length = NativeSourceSpec.coverKeyBytes({ algorithm: decode.algorithm || '', key: decode.key, keyEncoding: decode.keyEncoding });
            const sizes = /^aes\//i.test(decode.algorithm || '') ? [16, 24, 32] : [24];
            if (!sizes.includes(length)) errors.push(`content.imageDecode.key 需要 ${sizes.join('/')} 字节的有效密钥`);
          }
          if (decode && decode.ivPrefixBytes !== undefined) {
            if (decode.ivPrefixBytes !== 16) errors.push('content.imageDecode.ivPrefixBytes 只允许 16');
            if (decode.iv !== undefined) errors.push('content.imageDecode 的 iv 与 ivPrefixBytes 不能同时配置');
            if (!/^AES\/CBC\/PKCS(?:5|7)Padding$/i.test(decode.algorithm || '')) {
              errors.push('content.imageDecode.ivPrefixBytes 需要 AES/CBC/PKCS5Padding 或 PKCS7Padding');
            }
          }
        }
      }
      if (content.comments) {
        const standaloneHot = typeof content.comments.hot === 'string' && !!content.comments.hot;
        if (!content.comments.paragraphUrl && !content.comments.chapterUrl &&
          !content.comments.page && !content.comments.chapterPage && !standaloneHot) {
          errors.push('content.comments 需要 paragraphUrl、chapterUrl、page、chapterPage 或表达式写法的 hot');
        }
        if ((content.comments.paragraphUrl || content.comments.page) && !content.comments.counts) {
          errors.push('content.comments 使用 paragraphUrl/page 时需要 counts');
        }
        const hot = content.comments.hot;
        NativeSourceSpec.checkHotSpec(hot, 'content.comments.hot', errors);
        if (hot && typeof hot === 'object' && !Array.isArray(hot) && hot.top !== undefined &&
          !(Number.isInteger(hot.top) && hot.top >= 1 && hot.top <= 12)) {
          errors.push('content.comments.hot.top 只允许 1 到 12');
        }
        NativeSourceSpec.checkHotSpec(content.comments.chapterHot, 'content.comments.chapterHot', errors);
        NativeSourceSpec.checkCommentPage(content.comments.page, 'content.comments.page', errors);
        NativeSourceSpec.checkCommentPage(content.comments.chapterPage, 'content.comments.chapterPage', errors);
      }
      for (const rule of Array.isArray(content.replace) ? content.replace : []) {
        try {
          new RegExp(rule.pattern || '', rule.flags === undefined ? 'g' : rule.flags);
        } catch (e) {
          errors.push(`content.replace 的正则写法不正确：${rule.pattern}`);
        }
      }
    }
    return errors;
  }

  /**
   * 不影响导入、但会让书源“看起来能用、实际白跑”的写法，在编辑页校验和导入时作为提示列出（不拦截）。
   * 定义不合法时返回空列表，错误由 validate 报。
   */
  static warningsOf(value: NativeValue): string[] {
    let definition: NativeSourceDefinition;
    try {
      definition = NativeSourceSpec.fromObject(value);
    } catch (e) {
      return [];
    }
    const warnings: string[] = [];
    // 分页并发（batch）受所在阶段实际生效的 rate 约束：阶段写了 rate 用阶段的，否则用顶层的。
    const intervalBatches: Map<string, string[]> = new Map<string, string[]>();
    const intervals: Map<string, string> = new Map<string, string>();
    for (const stageName of ['toc', 'content']) {
      const stage = stageName === 'toc' ? definition.toc : definition.content;
      if (!stage || stage.batch === undefined) continue;
      const own = stage.rate !== undefined && stage.rate !== null;
      const rate = (own ? stage.rate : definition.rate) as NativeValue;
      const rateText = rate === undefined || rate === null ? '' : String(rate).trim();
      if (!/^\d+$/.test(rateText) || Number(rateText) <= 0) continue;
      const label = own ? `${stageName}.rate` : 'rate';
      intervals.set(label, rateText);
      intervalBatches.set(label, (intervalBatches.get(label) || []).concat([`${stageName}.batch`]));
    }
    intervalBatches.forEach((batched: string[], label: string): void => {
      warnings.push(`${label} 写成纯数字（每次请求间隔 ${intervals.get(label)} 毫秒）会让 ${batched.join('、')} 的并发失效，` +
        `分页只能一页一页排队；站点要限流时写成“次数/毫秒”，例如 "8/1000"`);
    });
    for (const entry of NativeSourceSpec.selectorRules(definition)) {
      const pseudo = NativeSourceSpec.unsupportedPseudo(entry.rule);
      if (pseudo) warnings.push(`${entry.path}：选择器里的 ${pseudo} 不受支持，会静默取空；` +
        `取第几个用 :eq(n)、:first、:last 或索引写法 .0`);
    }
    return warnings.slice(0, 10);
  }

  /** 会被当作选择器执行的规则（表达式、模板、JSONPath、XPath 之外）。 */
  private static selectorRules(definition: NativeSourceDefinition): Array<{ path: string, rule: string }> {
    const out: Array<{ path: string, rule: string }> = [];
    const add = (path: string, value: NativeValue): void => {
      if (typeof value !== 'string') return;
      const text = value.trim();
      if (!text || /^(=|\$|@json:|@xpath:|\/\/|##|@js:|<js>)/i.test(text) || text.indexOf('{{') >= 0) return;
      out.push({ path: path, rule: text });
    };
    const addMap = (path: string, map: Record<string, NativeValue> | undefined): void => {
      if (!map || typeof map !== 'object' || Array.isArray(map)) return;
      for (const key of Object.keys(map)) add(`${path}.${key}`, map[key]);
    };
    const stages: Array<[string, NativeStageSpec | undefined]> = [
      ['search', definition.search], ['explore', definition.explore], ['detail', definition.detail],
      ['toc', definition.toc], ['content', definition.content]
    ];
    for (const [name, stage] of stages) {
      if (!stage || typeof stage !== 'object') continue;
      add(`${name}.list`, stage.list);
      addMap(`${name}.fields`, stage.fields);
      addMap(`${name}.let`, stage.let);
    }
    if (definition.detail) addMap('detail.keep', definition.detail.keep);
    if (definition.toc) add('toc.nextUrl', definition.toc.nextUrl);
    const content = definition.content;
    if (content) {
      for (const key of ['text', 'images', 'audio', 'video', 'videoPage', 'nextUrl']) {
        add(`content.${key}`, (content as NativeValue as Record<string, NativeValue>)[key]);
      }
    }
    const explore = definition.explore;
    if (explore && Array.isArray(explore.menus)) {
      explore.menus.forEach((menu: NativeMenuSpec, index: number): void => {
        if (!menu || typeof menu !== 'object') return;
        add(`explore.menus[${index}].list`, menu.list);
        addMap(`explore.menus[${index}].fields`, menu.fields);
      });
    }
    if (explore && explore.dynamicMenus && typeof explore.dynamicMenus === 'object') {
      add('explore.dynamicMenus.list', explore.dynamicMenus.list);
      add('explore.dynamicMenus.title', explore.dynamicMenus.title);
    }
    return out;
  }

  private static readonly SUPPORTED_PSEUDO: string[] = ['contains', 'has', 'not', 'first', 'last', 'eq', 'lt', 'gt',
    'nth-child', 'nth-of-type', 'first-child', 'first-of-type'];

  /** 规则里第一个选择器解析不了的伪类，例如 ":last-child"、":nth-child(2n+1)"；没有时返回空串。 */
  static unsupportedPseudo(rule: string): string {
    for (const branch of rule.split(/\|\||&&/)) {
      let selector = branch;
      const replaceAt = selector.indexOf('##');
      if (replaceAt >= 0) selector = selector.substring(0, replaceAt);
      selector = selector.trim().replace(/^@css:/i, '').replace(/\[[^\]]*\]/g, '[]');
      const pattern = /:([A-Za-z][\w-]*)(\(([^()]*)\))?/g;
      let match: RegExpExecArray | null;
      while ((match = pattern.exec(selector)) !== null) {
        const name = match[1].toLowerCase();
        if (NativeSourceSpec.SUPPORTED_PSEUDO.indexOf(name) < 0) return `:${match[1]}${match[2] || ''}`;
        if ((name === 'nth-child' || name === 'nth-of-type') && !/^\s*\d+\s*$/.test(match[3] || '')) {
          return `:${match[1]}${match[2] || ''}`;
        }
      }
    }
    return '';
  }

  private static checkMaxPage(maxPage: number | undefined, path: string, errors: string[]): void {
    if (maxPage !== undefined && !(typeof maxPage === 'number' && Number.isInteger(maxPage) && maxPage >= 1 && maxPage <= 10000)) {
      errors.push(`${path} 必须是 1 到 10000 的整数`);
    }
  }

  /** 可以写自己 rate 的阶段。 */
  static readonly RATE_STAGES: string[] = ['search', 'explore', 'detail', 'toc', 'content'];

  /** rate 的合法写法：空或 0（不限流）、毫秒间隔、“次数/毫秒”。与 BookSourceRateLimiter.parse 认的一致。 */
  private static isRateText(value: string): boolean {
    const text = value.trim();
    return text === '' || /^\d+$/.test(text) || /^\d+\s*\/\s*\d+$/.test(text);
  }

  private static checkBatch(batch: number | undefined, path: string, errors: string[]): void {
    if (batch !== undefined && !(typeof batch === 'number' && Number.isInteger(batch) && batch >= 1 && batch <= 32)) {
      errors.push(`${path} 必须是 1 到 32 的整数`);
    }
  }

  /** hot / chapterHot：表达式字符串，或含 request.url 与 text 的对象。 */
  private static checkHotSpec(hot: string | NativeHotRequestSpec | undefined, path: string, errors: string[]): void {
    if (hot === undefined || typeof hot === 'string') return;
    if (!hot || typeof hot !== 'object' || Array.isArray(hot)) {
      errors.push(`${path} 需要表达式，或含 request 和 text 的对象`);
      return;
    }
    if (!hot.request || typeof hot.request !== 'object' || !hot.request.url) errors.push(`${path} 需要 request.url`);
    if (typeof hot.text !== 'string' || !hot.text) errors.push(`${path} 需要 text`);
  }

  private static checkCommentPage(page: NativeCommentPageSpec | undefined, path: string, errors: string[]): void {
    if (page === undefined) return;
    if (!page || typeof page !== 'object' || Array.isArray(page) || typeof page.html !== 'string' || !page.html.trim()) {
      errors.push(`${path}.html 必须是非空字符串规则`);
      return;
    }
    if (page.title !== undefined && typeof page.title !== 'string') errors.push(`${path}.title 必须是字符串规则`);
    if (page.data !== undefined && (!page.data || typeof page.data !== 'object' || Array.isArray(page.data))) {
      errors.push(`${path}.data 必须是对象`);
    }
    if (page.fetch !== undefined) {
      if (!page.fetch || typeof page.fetch !== 'object' || Array.isArray(page.fetch) || Object.keys(page.fetch).length > 3) {
        errors.push(`${path}.fetch 最多声明 3 个请求`);
      } else {
        for (const name of Object.keys(page.fetch)) {
          const request = page.fetch[name];
          if (!/^[a-zA-Z][a-zA-Z0-9_]*$/.test(name) ||
            ['para', 'total', 'stats', 'book', 'chapter', 'vars', 'login', 'source', 'data', 'body', 'baseUrl'].includes(name)) {
            errors.push(`${path}.fetch 名称无效或占用上下文名称：${name}`);
          }
          if (!request || typeof request.url !== 'string' || !request.url.trim()) errors.push(`${path}.fetch.${name} 需要 url`);
        }
      }
    }
  }

  private static requireBookFields(stage: NativeStageSpec, name: string, errors: string[]): void {
    const fields = stage.fields || {};
    if (!stage.list && !stage.script) errors.push(`${name} 缺少 list`);
    if (stage.script && !stage.fields) return;
    if (!fields['name']) errors.push(`${name}.fields 缺少 name`);
    if (!fields['bookUrl']) errors.push(`${name}.fields 缺少 bookUrl`);
  }

  /**
   * 表达式和 lib 里调用了、但 lib 和内置函数里都没有的函数（按出现位置列出）。书源有 js 时这些名字还要到 js 里找，
   * 导入时由 NativeJsLibrary.check 检查；没有 js 时 validate 直接报错。
   */
  static undefinedCalls(definition: NativeSourceDefinition): Array<{ path: string, name: string }> {
    const found: Array<{ path: string, name: string }> = [];
    const login = definition.login && typeof definition.login === 'object' ? definition.login : undefined;
    const roots: Array<[NativeValue, string]> = [
      [definition.let, 'let'], [definition.headers, 'headers'], [definition.coverHeaders, 'coverHeaders'],
      [definition.cache, 'cache'], [definition.actions, 'actions'], [login ? login.submit : undefined, 'login.submit'],
      [login ? login.sendCode : undefined, 'login.sendCode'], [login ? login.check : undefined, 'login.check'],
      [definition.search, 'search'], [definition.explore, 'explore'], [definition.detail, 'detail'],
      [definition.toc, 'toc'], [definition.content, 'content']
    ];
    for (const root of roots) NativeSourceSpec.checkValues(root[0], root[1], [], found);
    for (const call of NativeExpr.libraryCalls(definition.lib)) found.push({ path: `lib 函数 ${call.fn}`, name: call.name });
    const known = NativeExpr.builtinNames().concat(NativeExpr.libraryFunctionNames(definition.lib));
    return found.filter((call): boolean => known.indexOf(call.name) < 0);
  }

  /** 递归检查每个字符串值：表达式和模板的语法，以及是否混入了脚本。calls 收集表达式里调用的函数名。 */
  private static checkValues(value: NativeValue, path: string, errors: string[],
    calls: Array<{ path: string, name: string }> = []): void {
    if (errors.length >= 20 || value === null || value === undefined) return;
    if (/^(search|explore|detail|toc|content|cache\.[^.]+|actions\[\d+\]|login\.(submit|sendCode|check))(\.(fetch\.[^.]+|dynamicMenus|menus\[\d+\]))?\.retry$/.test(path)) {
      try { HttpRetryPolicy.parse(value); } catch (e) { errors.push(`${path}：${(e as Error).message}`); }
      return;
    }
    if (typeof value === 'string') {
      const text = value.trim();
      let problem = '';
      let names: string[] = [];
      if (text.startsWith('=')) {
        problem = NativeExpr.check(text.substring(1));
        if (!problem) names = NativeExpr.calledNames(text.substring(1));
      } else if (/^@?js\s*:|<js>|@js\s*:/i.test(text)) {
        problem = '原生书源不支持脚本，请改用 = 表达式';
      } else if (text.indexOf('{{') >= 0) {
        problem = NativeExpr.checkTemplate(text);
        if (!problem) names = NativeExpr.calledNames(text, true);
      }
      if (problem) errors.push(`${path}：${problem}`);
      for (const name of names) calls.push({ path: path, name: name });
      return;
    }
    if (Array.isArray(value)) {
      for (let i = 0; i < value.length; i++) NativeSourceSpec.checkValues(value[i], `${path}[${i}]`, errors, calls);
      return;
    }
    if (typeof value === 'object') {
      for (const key of Object.keys(value)) {
        // replace 的 pattern/with 是正则与替换文本，不按规则语法检查。
        if (/\.replace\[\d+\]$/.test(path)) continue;
        NativeSourceSpec.checkValues(value[key], `${path}.${key}`, errors, calls);
      }
    }
  }
}

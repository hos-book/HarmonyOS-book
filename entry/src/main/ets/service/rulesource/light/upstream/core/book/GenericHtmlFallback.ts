import { BookUrlResolver } from './BookUrlResolver';

/**
 * 书源规则取不到目录或正文时，按常见网页结构猜目录链接、正文块的兜底。
 *
 * 这里全是纯字符串函数，不碰界面和数据库，应用里经 GenericHtmlFallbackTask 在 TaskPool 里跑（卡片进程等没注入时
 * 才在当前线程同步跑）。网页可能有一两兆：以前对每个候选名（class/id）各用一条不锚定的正则从头扫整页，
 * 再对每个命中块重扫一遍链接，加起来能在主线程上卡六秒以上。现在整页只扫一遍开始标签和一遍链接：
 * 找 class/id 时只在带 class=/id= 的开始标签里比对，统计某块里的链接时按位置区间筛选。
 * 每次原生正则调用都只覆盖一个标签或一个链接，后台线程上也不会长时间拖住共享堆 GC。
 */

/** 网页超过这个长度就不再猜（字符数）。 */
export const GENERIC_FALLBACK_MAX_BODY: number = 4000000;
/** 一次兜底最多花的时间；超时放弃兜底，按没有结果处理。 */
export const GENERIC_FALLBACK_BUDGET_MS: number = 8000;

const CATALOG_BLOCK_NAMES: string[] = [
  'book-list',
  'chapter-list',
  'chapterlist',
  'catalog-list',
  'catalog',
  'directory',
  'book-chapter-list',
  'chapters',
  'listmain',
  'list',
  'play_0',
  'volume-list',
  'chapter'
];

const CONTENT_BLOCK_NAMES: string[] = [
  'nr1',
  'chaptercontent',
  'chapter-content',
  'chapter_content',
  'reader-content',
  'read-content',
  'article-content',
  'article_content',
  'TxtContent',
  'txtcontent',
  'word_read',
  'readtxt',
  'booktext',
  'BookText',
  'content',
  'post'
];

/** 单页里最多收的链接候选，防止异常网页把内存撑爆。 */
const MAX_LINK_CANDIDATES: number = 200000;

const TIMEOUT_MESSAGE: string = 'generic fallback timed out';

function isTimeout(e: Object): boolean {
  return e instanceof Error && e.message === TIMEOUT_MESSAGE;
}

interface OpenTag {
  start: number;
  text: string;
  lower: string;
}

interface LinkCandidate {
  title: string;
  url: string;
  key: string;
  likely: boolean;
  start: number;
  end: number;
}

interface HtmlRange {
  start: number;
  end: number;
}

/** 整页的开始标签与链接，只建一次。 */
class GenericPageIndex {
  readonly html: string;
  readonly deadline: number;
  private attrTags: OpenTag[] | null = null;

  constructor(html: string, deadline: number) {
    this.html = html;
    this.deadline = deadline;
  }

  checkTime(): void {
    if (Date.now() > this.deadline) throw new Error(TIMEOUT_MESSAGE);
  }

  /** 只留带 class= 或 id= 的开始标签。 */
  private tagsWithAttrs(): OpenTag[] {
    if (this.attrTags) return this.attrTags;
    const tags: OpenTag[] = [];
    const re = /<[a-zA-Z][^>]*>/g;
    let m: RegExpExecArray | null;
    let count = 0;
    while ((m = re.exec(this.html)) !== null) {
      const text = m[0];
      const lower = text.toLowerCase();
      if (lower.indexOf('class=') >= 0 || lower.indexOf('id=') >= 0) {
        tags.push({ start: m.index, text: text, lower: lower });
      }
      if (++count % 2000 === 0) this.checkTime();
    }
    this.attrTags = tags;
    return tags;
  }

  /**
   * 与原来对整页执行 `<tag ... attr="... value ...">`（不区分大小写，value 两侧为单词边界）找第一处结果一致：
   * 那条正则的匹配一定从某个“< + 字母”开始、到其后第一个“>”结束，所以只需逐个开始标签比对；
   * 标签里如果还夹着“<字母”（属性值里写了尖括号），也从那里再试一次。
   */
  findAttrStart(attrName: string, attrValue: string): number {
    const valueLower = attrValue.toLowerCase();
    const attrMarker = `${attrName}=`;
    const re = new RegExp(`^<([a-zA-Z][\\w-]*)([^>]*\\s${attrName}=["'][^"']*\\b` +
      `${escapeRegex(attrValue)}\\b[^"']*["'][^>]*)>`, 'i');
    const tags = this.tagsWithAttrs();
    for (let i = 0; i < tags.length; i++) {
      const tag = tags[i];
      if (tag.lower.indexOf(valueLower) < 0 || tag.lower.indexOf(attrMarker) < 0) continue;
      let offset = 0;
      while (offset >= 0) {
        const text = offset === 0 ? tag.text : tag.text.substring(offset);
        if (re.test(text)) return tag.start + offset;
        offset = nextInnerTagStart(tag.text, offset + 1);
      }
      if (i % 2000 === 0) this.checkTime();
    }
    return -1;
  }

  attrBlock(attrName: string, attrValue: string): HtmlRange | null {
    const start = this.findAttrStart(attrName, attrValue);
    if (start < 0) return null;
    const nameMatch = /^<([a-zA-Z][\w-]*)/.exec(this.html.substring(start, start + 80));
    if (!nameMatch) return null;
    return { start: start, end: this.elementEnd(start, nameMatch[1]) };
  }

  /** 从开始标签起按同名标签的嵌套深度找到对应的结束标签；不配对时到整页末尾。 */
  elementEnd(start: number, tag: string): number {
    const tagRe = new RegExp(`<\\/?${escapeRegex(tag)}(?:\\s[^>]*)?>`, 'gi');
    tagRe.lastIndex = start;
    let depth = 0;
    let count = 0;
    let tm: RegExpExecArray | null;
    while ((tm = tagRe.exec(this.html)) !== null) {
      if (tm[0].startsWith('</')) {
        depth--;
        if (depth === 0) return tagRe.lastIndex;
      } else if (!tm[0].endsWith('/>')) {
        depth++;
      }
      if (++count % 2000 === 0) this.checkTime();
    }
    return this.html.length;
  }

  textOf(range: HtmlRange | null): string {
    return range ? this.html.substring(range.start, range.end) : '';
  }
}

function nextInnerTagStart(text: string, from: number): number {
  let index = text.indexOf('<', from);
  while (index >= 0) {
    const next = text.charCodeAt(index + 1);
    if ((next >= 65 && next <= 90) || (next >= 97 && next <= 122)) return index;
    index = text.indexOf('<', index + 1);
  }
  return -1;
}

export function escapeRegex(value: string): string {
  return (value || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

export function decodeHtmlEntities(value: string): string {
  return (value || '')
    .replace(/&#x([0-9a-fA-F]+);/g, (_: string, hex: string) => String.fromCharCode(parseInt(hex, 16)))
    .replace(/&#(\d+);/g, (_: string, num: string) => String.fromCharCode(parseInt(num, 10)))
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&#39;/g, "'");
}

export function cleanInlineText(value: string): string {
  return decodeHtmlEntities(value || '')
    .replace(/<script[\s\S]*?<\/script>/gi, '')
    .replace(/<style[\s\S]*?<\/style>/gi, '')
    .replace(/<[^>]+>/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

export function cleanChapterTitle(title: string): string {
  const original = cleanInlineText(title || '');
  const cleaned = original
    .replace(/\s+/g, ' ')
    .replace(/[\s·|｜/／-]*上次(?:阅读|閱讀)(?:[\s:：，,。]*.*)?$/g, '')
    .replace(/^上次(?:阅读|閱讀)[\s:：，,。]*/g, '')
    .trim();
  return cleaned || original;
}

export function extractGenericBookKey(url: string): string {
  const clean = (url || '').replace(/[?#].*$/, '').replace(/\.html?$/i, '');
  const segments = clean.split('/').filter(part => part.length > 0);
  if (segments.length === 0) return '';
  const last = segments[segments.length - 1];
  if (/^[A-Za-z0-9_-]{2,60}$/.test(last)) return last;
  return '';
}

function normalizeChapterLinkKey(url: string): string {
  const clean = (url || '').replace(/#[\s\S]*$/, '').replace(/[?&](?:from|spm|utm_[^=]+)=[^&]*/g, '');
  return clean.replace(/[?&]$/g, '').replace(/\/$/g, '');
}

function isLikelyChapterUrl(url: string, baseUrl: string, bookKey: string): boolean {
  const clean = (url || '').replace(/[?#].*$/, '').toLowerCase();
  if (!clean || clean === (baseUrl || '').replace(/[?#].*$/, '').toLowerCase()) return false;
  if (bookKey && clean.includes(`/${bookKey.toLowerCase()}/`)) return true;
  if (/\/(?:chapter|read|content|book)\/[^/]+\/[^/]+/.test(clean)) return true;
  const last = clean.split('/').filter(part => part.length > 0).pop() || '';
  return /^(?:\d+|chapter[_-]?\d+|ch[_-]?\d+|read[_-]?\d+)\.html?$/.test(last);
}

function isLikelyFirstChapterTitle(title: string): boolean {
  const compact = (title || '').replace(/\s+/g, '').toLowerCase();
  return /^chapter0/.test(compact) || /^chapter1/.test(compact) ||
    /^第(一|1|１|壹)[章节節回]/.test(compact) || /^第0[章节節回]/.test(compact) ||
    compact.startsWith('序章') || compact.startsWith('楔子') ||
    compact.startsWith('引子') || compact.startsWith('前言');
}

function isLikelyChapterTitle(title: string): boolean {
  const compact = (title || '').replace(/\s+/g, '').toLowerCase();
  return /^chapter\d+/.test(compact) || /^ch\.\d+/.test(compact) ||
    /^第[\d一二三四五六七八九十百千万零〇壹贰叁肆伍陆柒捌玖拾兩两]+[章节節回卷]/.test(compact) ||
    compact.startsWith('序章') || compact.startsWith('楔子') || compact.startsWith('引子') ||
    compact.startsWith('前言') || compact.startsWith('番外');
}

function isNavigationTitle(title: string): boolean {
  const compact = (title || '').replace(/\s+/g, '');
  return !compact || compact === '開始閱讀' || compact === '开始阅读' || compact === '最近閱讀' ||
    compact === '最近阅读' || compact === '上次閱讀' || compact === '上次阅读' ||
    compact === '阅读记录' || compact === '書頁/目錄' || compact === '书页/目录' ||
    compact === '上一章' || compact === '下一章' || compact === '上一頁' || compact === '下一頁' ||
    compact === '上一页' || compact === '下一页' || compact === '首頁' || compact === '首页' ||
    compact === '返回目录' || compact === '返回目錄' || compact === '書庫' || compact === '书库' ||
    compact === '作者' || compact === '目录' || compact === '目錄' || compact === '首页';
}

/** 整页的章节链接候选（已滤掉导航链接），带位置，供各个候选块按区间筛选。 */
function collectLinkCandidates(index: GenericPageIndex, baseUrl: string, bookKey: string): LinkCandidate[] {
  const links: LinkCandidate[] = [];
  const re = /<a\b([^>]*)>([\s\S]*?)<\/a>/gi;
  let match: RegExpExecArray | null;
  let count = 0;
  while ((match = re.exec(index.html)) !== null) {
    if (++count % 500 === 0) index.checkTime();
    const attrs = match[1] || '';
    const hrefMatch = attrs.match(/\shref\s*=\s*["']([^"']+)["']/i);
    if (!hrefMatch || !hrefMatch[1]) continue;
    const url = BookUrlResolver.resolve(decodeHtmlEntities(hrefMatch[1]), baseUrl);
    const chapterKey = normalizeChapterLinkKey(url);
    if (!chapterKey) continue;
    const titleMatch = attrs.match(/\stitle\s*=\s*["']([^"']+)["']/i);
    const title = cleanInlineText(titleMatch && titleMatch[1] ? titleMatch[1] : match[2]);
    if (!title || isNavigationTitle(title)) continue;
    links.push({
      title: title,
      url: url,
      key: chapterKey,
      likely: isLikelyChapterTitle(title) || isLikelyChapterUrl(url, baseUrl, bookKey),
      start: match.index,
      end: re.lastIndex
    });
    if (links.length >= MAX_LINK_CANDIDATES) break;
  }
  return links;
}

/** 等同于以前对这一段 HTML 单独收链接：区间外的不要；不在目录块里时只要像章节的。最多 20001 条。 */
function selectLinks(candidates: LinkCandidate[], range: HtmlRange | null, inCatalogBlock: boolean): LinkCandidate[] {
  const picked: LinkCandidate[] = [];
  for (const link of candidates) {
    if (range && (link.start < range.start || link.end > range.end)) continue;
    if (!inCatalogBlock && !link.likely) continue;
    picked.push(link);
    if (picked.length > 20000) break;
  }
  return picked;
}

function pickCatalogRange(index: GenericPageIndex, candidates: LinkCandidate[]): HtmlRange | null {
  let best: HtmlRange | null = null;
  let bestCount = 0;
  for (const name of CATALOG_BLOCK_NAMES) {
    index.checkTime();
    const range = index.attrBlock('class', name) || index.attrBlock('id', name);
    if (!range) continue;
    const count = selectLinks(candidates, range, true).length;
    if (count > bestCount) {
      best = range;
      bestCount = count;
    }
  }
  if (bestCount < 3 || !best) return null;
  // 命中的块就是整页时按“没有目录块”处理，与以前比较字符串是否等于整页一致。
  if (best.start === 0 && best.end >= index.html.length) return null;
  return best;
}

function trimLeadingTeaserLinks(links: LinkCandidate[]): LinkCandidate[] {
  if (links.length < 6) return links;
  for (let i = 0; i < links.length; i++) {
    if (isLikelyFirstChapterTitle(links[i].title)) {
      const remain = links.length - i;
      if (i > 0 && remain >= 3) return links.slice(i);
      return links;
    }
  }
  return links;
}

function extractGenericChapterOrdinal(title: string): number {
  const compact = (title || '').replace(/\s+/g, '').toLowerCase();
  const chineseStyle = compact.match(/^第(\d+)[章节節回卷]/);
  if (chineseStyle) return parseInt(chineseStyle[1]);
  const westernStyle = compact.match(/^(?:chapter|ch\.?)(\d+)/);
  if (westernStyle) return parseInt(westernStyle[1]);
  return -1;
}

function normalizeGenericChapterOrder(links: LinkCandidate[]): LinkCandidate[] {
  const ordinals: number[] = [];
  for (const link of links) {
    const ordinal = extractGenericChapterOrdinal(link.title);
    if (ordinal >= 0) ordinals.push(ordinal);
  }
  if (ordinals.length < 4) return links;
  let ascending = 0;
  let descending = 0;
  for (let index = 1; index < ordinals.length; index++) {
    if (ordinals[index] > ordinals[index - 1]) ascending++;
    if (ordinals[index] < ordinals[index - 1]) descending++;
  }
  // Only reverse when the evidence is strong. Volume resets and numbered side stories can create
  // occasional decreases in an otherwise ascending catalog and must not flip the whole book.
  if (descending >= 3 && descending > ascending * 2 && ordinals[0] > ordinals[ordinals.length - 1]) {
    return links.slice().reverse();
  }
  return links;
}

function normalizeGenericChapterLinks(links: LinkCandidate[]): LinkCandidate[] {
  // Pages commonly render a short "latest chapters" block before the complete catalog. Keep
  // duplicate URLs until this point so trimming the leading teaser cannot also discard the same
  // chapters from the complete list.
  const withoutTeaser = trimLeadingTeaserLinks(links);
  const unique: LinkCandidate[] = [];
  const seen = new Set<string>();
  for (const link of withoutTeaser) {
    const key = link.key || normalizeChapterLinkKey(link.url);
    if (!key || seen.has(key)) continue;
    seen.add(key);
    unique.push(link);
  }
  if (unique.length < 3) return [];

  let likelyCount = 0;
  for (const link of unique) {
    if (link.likely) likelyCount++;
  }
  if (likelyCount < 3 && unique.length > likelyCount * 2) return [];
  return normalizeGenericChapterOrder(unique);
}

/**
 * 从目录页猜章节链接。返回 [{title, url}]，title 未经 cleanChapterTitle；不足 3 条、网页过大或超时返回空数组。
 */
export function buildGenericCatalogLinks(body: string, baseUrl: string, bookKey: string,
  deadline: number): Record<string, string>[] {
  if (!body || body.length > GENERIC_FALLBACK_MAX_BODY) return [];
  try {
    const index = new GenericPageIndex(body, deadline);
    const candidates = collectLinkCandidates(index, baseUrl, bookKey);
    const range = pickCatalogRange(index, candidates);
    let links = selectLinks(candidates, range, range !== null);
    if (range !== null) {
      const bodyLinks = selectLinks(candidates, null, false);
      // A named catalog container can itself be the short "latest chapters" widget. Prefer the
      // full-page candidate when it contains substantially more chapter-like links.
      if (links.length < 3 || bodyLinks.length > links.length * 2) links = bodyLinks;
    }
    links = normalizeGenericChapterLinks(links);
    if (links.length < 3) return [];
    return links.map((link: LinkCandidate): Record<string, string> => {
      const item: Record<string, string> = { 'title': link.title, 'url': link.url };
      return item;
    });
  } catch (e) {
    if (isTimeout(e as Object)) {
      console.warn(`[GenericHtmlFallback] catalog guess timed out, body=${body.length}`);
      return [];
    }
    throw e as Error;
  }
}

function repairReversedLine(line: string): string {
  const value = line.trim();
  if (!/^[。！？!?，,、；;：:）」』”]/.test(value)) return value;
  let reversed = '';
  for (let i = value.length - 1; i >= 0; i--) {
    reversed += value.charAt(i);
  }
  return reversed
    .replace(/([㐀-鿿])\s+(?=[㐀-鿿])/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}

function isNoiseLine(line: string): boolean {
  const compact = (line || '').replace(/\s+/g, '');
  return !compact || compact === 'A-AA+' || compact === '默認米黃護眼' || compact === '默认米黄护眼' ||
    compact.includes('檢舉本章錯誤') || compact.includes('检举本章错误') ||
    compact.includes('猜你喜歡') || compact.includes('猜你喜欢') ||
    compact.includes('確認檢舉') || compact.includes('确认检举') ||
    compact.includes('請選擇檢舉原因') || compact.includes('请选择检举原因') ||
    compact.includes('版權所有') || compact.includes('版权所有') ||
    compact.includes('如果被转码') || compact.includes('如果被轉碼') ||
    compact.includes('阅读模式') || compact.includes('閱讀模式') ||
    compact.includes('本章没完') || compact.includes('本章未完') ||
    compact.includes('继续阅读') || compact.includes('繼續閱讀') ||
    compact.includes('上一章') || compact.includes('下一章') ||
    compact.includes('上一頁') || compact.includes('下一頁') ||
    compact.includes('书页/目录') || compact.includes('書頁/目錄');
}

function cleanReadableContentText(html: string): string {
  if (!html) return '';
  const raw = decodeHtmlEntities(html)
    .replace(/<script[\s\S]*?<\/script>/gi, '')
    .replace(/<style[\s\S]*?<\/style>/gi, '')
    .replace(/<iframe[\s\S]*?<\/iframe>/gi, '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/p>/gi, '\n')
    // A number of novel sites use one <div> per paragraph. Keep a blank line
    // so the reader's soft-line normalizer cannot merge adjacent paragraphs.
    .replace(/<\/div>/gi, '\n\n')
    .replace(/<\/li>/gi, '\n')
    .replace(/<h[1-6][^>]*>[\s\S]*?<\/h[1-6]>/gi, '\n')
    .replace(/<[^>]+>/g, '\n')
    .replace(/\r\n?/g, '\n');
  const lines: string[] = [];
  for (const sourceLine of raw.split('\n')) {
    let line = sourceLine.replace(/\s+/g, ' ').trim();
    if (!line || isNoiseLine(line)) continue;
    line = repairReversedLine(line);
    if (line && !isNoiseLine(line)) lines.push(line);
    if (lines.length > 4000) break;
  }
  return lines.join('\n\n')
    .replace(/\(本章完\)/g, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function isUsableReadableContent(text: string): boolean {
  if (!text || text.length < 30) return false;
  const compact = text.replace(/\s+/g, '');
  if (compact.includes('搜尋書名或作者') && compact.length < 200) return false;
  if (compact.includes('請輸入書名') && compact.length < 300) return false;
  if (compact.includes('请输入书名') && compact.length < 300) return false;
  return true;
}

function scoreReadableContent(text: string): number {
  if (!isUsableReadableContent(text)) return 0;
  const lines = text.split('\n').filter(line => line.trim().length > 0).length;
  return text.length + lines * 80;
}

function tagBlock(index: GenericPageIndex, tagName: string): HtmlRange | null {
  const tag = escapeRegex(tagName);
  const re = new RegExp(`<${tag}(?:\\s[^>]*)?>`, 'i');
  const m = re.exec(index.html);
  if (!m) return null;
  return { start: m.index, end: index.elementEnd(m.index, tagName) };
}

/** 从正文页猜正文。网页过大、超时或猜不出时返回空串。 */
export function extractGenericReadableContent(body: string, deadline: number): string {
  if (!body || body.length > GENERIC_FALLBACK_MAX_BODY) return '';
  try {
    const index = new GenericPageIndex(body, deadline);
    const blocks: string[] = [];
    for (const name of CONTENT_BLOCK_NAMES) {
      index.checkTime();
      blocks.push(index.textOf(index.attrBlock('id', name)));
      blocks.push(index.textOf(index.attrBlock('class', name)));
    }
    blocks.push(index.textOf(tagBlock(index, 'article')));

    let best = '';
    let bestScore = 0;
    for (const block of blocks) {
      if (!block) continue;
      index.checkTime();
      const text = cleanReadableContentText(block);
      const score = scoreReadableContent(text);
      if (score > bestScore) {
        best = text;
        bestScore = score;
      }
    }

    if (!best) {
      index.checkTime();
      const text = cleanReadableContentText(body);
      if (isUsableReadableContent(text)) best = text;
    }
    return best;
  } catch (e) {
    if (isTimeout(e as Object)) {
      console.warn(`[GenericHtmlFallback] content guess timed out, body=${body.length}`);
      return '';
    }
    throw e as Error;
  }
}

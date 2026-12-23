import { ReaderRegionStyle } from '../../model/ReaderRegionStyle';
import { text as graphicsText } from '@kit.ArkGraphics2D';
import { ReaderDialogueHighlighter, ReaderDialogueRange } from './ReaderDialogueHighlighter';
import { ReaderDialogueRules } from '../../model/ReaderDialogueRules';
import { LocalTextImage } from './LocalTextImage';
import { DiagnosticLogService } from '../DiagnosticLogService';
import { transformText, indentReaderText, readerPageEnds, readerScrollOffsets, readerFlow,
  readerHeadingEnd, readerPageLayout, readerBottomAlignment } from 'libhsda_core.so';

export class OnlineTextPaintState {
  color: string = '';
  lines: graphicsText.TextLine[] = [];
}

export class OnlineTextPage {
  hasDiscussion: boolean = false;
  isHeading: boolean = false;
  headingTop: number = 0;
  headingColor: string = '';
  insetLeft: number = 0;
  insetRight: number = 0;
  dialogueRanges: ReaderDialogueRange[] = [];
  parts: OnlineTextPage[] = [];
  flowSpacing: number = 0;
  columns: OnlineTextPage[] = [];

  static spreads(content: string, pages: OnlineTextPage[]): OnlineTextPage[] {
    const spreads: OnlineTextPage[] = [];
    for (let index = 0; index < pages.length; index += 2) {
      const columns = pages.slice(index, index + 2);
      const spread = OnlineTextPage.of(content, columns[0].startOffset, columns[columns.length - 1].endOffset);
      spread.columns = columns;
      spreads.push(spread);
    }
    return spreads;
  }

  imageUrl: string = '';
  imageWidth: number = 0;
  firstLine: number = 0;
  // 绘制、选区和段评共用段距及底部对齐产生的行偏移。
  lineShifts: number[] = [];
  commentLineExtra: number[] = [];
  trailingSpacing: number = 0;
  lineMetrics: graphicsText.LineMetrics[] = [];
  lineSourceOffsets?: Uint32Array;
  paintState: OnlineTextPaintState = new OnlineTextPaintState();
  text: string = '';
  // Keep the measured paragraph: slicing text and laying it out again loses justification.
  paragraph: graphicsText.Paragraph | null = null;
  displayStart: number = 0;
  layoutTop: number = 0;
  layoutHeight: number = 0;
  layoutWidth: number = 0;
  layoutKey: number = 0;
  // Offsets refer to normalized source text, excluding display-only indentation.
  startOffset: number = 0;
  endOffset: number = 0;

  static of(content: string, startOffset: number, endOffset: number): OnlineTextPage {
    const page = new OnlineTextPage();
    page.startOffset = Math.max(0, Math.min(startOffset, content.length));
    page.endOffset = Math.max(page.startOffset, Math.min(endOffset, content.length));
    page.text = content.substring(page.startOffset, page.endOffset);
    return page;
  }
}

/** Display indentation and collapsed blank paragraphs map back to existing reading positions. */
export class OnlineTextIndentedContent {
  text: string = '';
  hiddenPrefix: number = 0;
  private sourceLength: number = 0;
  // Rust 按原文段首、正文起点、显示段首连续存储每个自然段。
  private indents: Uint32Array = new Uint32Array(0);
  private static readonly INDENT: string = '\u3000\u3000';

  static fromNormalized(content: string, hiddenPrefix: number = 0): OnlineTextIndentedContent {
    const result = new OnlineTextIndentedContent();
    result.sourceLength = content.length;
    result.hiddenPrefix = hiddenPrefix;
    const displayed = indentReaderText(content, hiddenPrefix);
    result.indents = new Uint32Array(displayed.indents);
    result.text = displayed.text;
    return result;
  }

  appendToBuilder(builder: graphicsText.ParagraphBuilder, textStyle: graphicsText.TextStyle): void {
    const measureStyle: graphicsText.ParagraphStyle = { textStyle: textStyle, align: graphicsText.TextAlign.LEFT };
    const measureBuilder = new graphicsText.ParagraphBuilder(measureStyle, graphicsText.FontCollection.getGlobalInstance());
    measureBuilder.pushStyle(textStyle);
    measureBuilder.addText('  ');
    measureBuilder.popStyle();
    const measure = measureBuilder.build();
    measure.layoutSync(Math.max(1, (textStyle.fontSize ?? 1) * 10));
    const indentStyle: graphicsText.TextStyle = {
      fontSize: textStyle.fontSize,
      fontWeight: textStyle.fontWeight,
      fontFamilies: textStyle.fontFamilies,
      fontVariations: textStyle.fontVariations,
      heightScale: textStyle.heightScale,
      heightOnly: textStyle.heightOnly,
      locale: textStyle.locale,
      letterSpacing: ((textStyle.fontSize ?? 1) * 2 - measure.getMaxIntrinsicWidth()) / 2
    };
    for (let index = 2; index < this.indents.length; index += 3) {
      const start = this.indents[index] + OnlineTextIndentedContent.INDENT.length;
      const end = index + 3 < this.indents.length ? this.indents[index + 3] : this.text.length;
      // Keep the 2em indent inside each paragraph so wrapping and display offsets share the same text.
      builder.pushStyle(indentStyle);
      builder.addText('  ');
      builder.popStyle();
      builder.addText(this.text.substring(start, end));
    }
  }

  sourceOffsetForDisplay(displayOffset: number): number {
    const offset = Math.max(0, Math.min(displayOffset, this.text.length));
    if (offset === 0) return 0;
    if (offset === this.text.length) return this.sourceLength;
    let low = 0;
    let high = this.indents.length / 3;
    while (low < high) {
      const middle = Math.floor((low + high) / 2);
      if (this.indents[middle * 3 + 2] <= offset) low = middle + 1;
      else high = middle;
    }
    if (low === 0) return Math.min(offset, this.sourceLength);
    const index = (low - 1) * 3;
    const relativeOffset = offset - this.indents[index + 2];
    if (relativeOffset < OnlineTextIndentedContent.INDENT.length) return this.indents[index];
    return Math.min(this.sourceLength,
      this.indents[index + 1] + relativeOffset - OnlineTextIndentedContent.INDENT.length);
  }

  scrollOffsets(lines: Float64Array): Uint32Array {
    return new Uint32Array(readerScrollOffsets(lines, this.indents));
  }

  scrollParagraphs(): OnlineTextPage[] {
    const pages: OnlineTextPage[] = [];
    let start = 0;
    for (let index = 5; index < this.indents.length; index += 3) {
      const end = this.indents[index];
      pages.push(OnlineTextPage.of(this.text, start, end));
      start = end;
    }
    pages.push(OnlineTextPage.of(this.text, start, this.text.length));
    return pages;
  }

  plan(pages: OnlineTextPage[], layout: OnlineTextLayout, stacked: boolean): Float64Array {
    const bounds = new Uint32Array(pages.length * 2);
    for (let i = 0; i < pages.length; i++) {
      bounds[i * 2] = pages[i].startOffset;
      bounds[i * 2 + 1] = pages[i].endOffset;
    }
    const ranges = new Uint32Array(layout.dialogueRanges.length * 2);
    for (let i = 0; i < layout.dialogueRanges.length; i++) {
      ranges[i * 2] = layout.dialogueRanges[i].start;
      ranges[i * 2 + 1] = layout.dialogueRanges[i].end;
    }
    return new Float64Array(readerPageLayout(bounds, ranges, layout.lines, layout.geometry, this.indents,
      this.text.length, this.sourceLength, stacked));
  }
}

export class OnlineTextNavigationTarget {
  chapterIndex: number = 0;
  pageIndex: number = 0;
  openLastPage: boolean = false;
  moved: boolean = false;

  static of(chapterIndex: number, pageIndex: number,
    openLastPage: boolean, moved: boolean): OnlineTextNavigationTarget {
    const target = new OnlineTextNavigationTarget();
    target.chapterIndex = Math.max(0, chapterIndex);
    target.pageIndex = Math.max(0, pageIndex);
    target.openLastPage = openLastPage;
    target.moved = moved;
    return target;
  }
}

export class OnlineTextPageNavigator {
  static previous(chapterIndex: number, pageIndex: number): OnlineTextNavigationTarget {
    if (pageIndex > 0) {
      return OnlineTextNavigationTarget.of(chapterIndex, pageIndex - 1, false, true);
    }
    if (chapterIndex > 0) {
      return OnlineTextNavigationTarget.of(chapterIndex - 1, 0, true, true);
    }
    return OnlineTextNavigationTarget.of(chapterIndex, pageIndex, false, false);
  }

  static next(chapterIndex: number, pageIndex: number,
    pageCount: number, chapterCount: number): OnlineTextNavigationTarget {
    const safePageCount = Math.max(1, pageCount);
    const safeChapterCount = Math.max(1, chapterCount);
    if (pageIndex + 1 < safePageCount) {
      return OnlineTextNavigationTarget.of(chapterIndex, pageIndex + 1, false, true);
    }
    if (chapterIndex + 1 < safeChapterCount) {
      return OnlineTextNavigationTarget.of(chapterIndex + 1, 0, false, true);
    }
    return OnlineTextNavigationTarget.of(chapterIndex, pageIndex, false, false);
  }
}

class OnlineTextLayout {
  commentLineExtra: number[] = [];
  source: string = '';
  key: string = '';
  serial: number = 0;
  width: number = 0;
  displayed: OnlineTextIndentedContent = new OnlineTextIndentedContent();
  paragraph: graphicsText.Paragraph | null = null;
  metrics: graphicsText.LineMetrics[] = [];
  lines: Float64Array = new Float64Array(0);
  geometry: Float64Array = new Float64Array(0);
  paintState: OnlineTextPaintState = new OnlineTextPaintState();
  dialogueQuotePairs: string | null = null;
  dialogueRanges: ReaderDialogueRange[] = [];
}

export class OnlineTextPaginator {
  private static layouts: OnlineTextLayout[] = [];

  static invalidateLayouts(): void { OnlineTextPaginator.layouts = []; }

  /** 分栏组合前按单栏实测高度对齐，章末与图片收尾的页面保留自然排版。 */
  static alignBottom(pages: OnlineTextPage[], heightPx: number): void {
    const rows: number[] = [];
    const blocks: OnlineTextPage[] = [];
    for (let index = 0; index < pages.length - 1; index++) {
      const page = pages[index];
      const parts = page.parts.length > 0 ? page.parts : [page];
      if (parts[parts.length - 1].imageUrl.length > 0) continue;
      for (const part of parts) {
        if (part.isHeading || part.lineShifts.length === 0) continue;
        rows.push(index, page.layoutHeight, part.lineShifts.length);
        blocks.push(part);
      }
    }
    if (blocks.length === 0) return;
    const plan = new Float64Array(readerBottomAlignment(new Float64Array(rows), heightPx));
    for (let i = 0; i < blocks.length; i++) {
      const part = blocks[i];
      const page = pages[rows[i * 3]];
      const before = plan[i * 3];
      const growth = plan[i * 3 + 1];
      const step = plan[i * 3 + 2];
      part.flowSpacing += before;
      part.layoutHeight += growth;
      if (part !== page) page.layoutHeight += before + growth;
      for (let line = 1; line < part.lineShifts.length; line++) {
        part.lineShifts[line] += line * step;
      }
    }
  }

  private static layoutSerial: number = 0;
  private static measuredLines(paragraph: graphicsText.Paragraph): graphicsText.LineMetrics[] {
    const metrics: graphicsText.LineMetrics[] = [];
    const count = paragraph.getLineCount();
    for (let index = 0; index < count; index++) {
      const metric = paragraph.getLineMetrics(index);
      if (metric !== undefined) metrics.push(metric);
    }
    return metrics;
  }

  static normalizeContent(content: string): string {
    return transformText(content, 5);
  }

  static paginate(content: string, widthPx: number, heightPx: number,
    fontSizePx: number, lineHeight: number, fontFamily: string = '', fontWeight: number = 400,
    alignment: string = 'justify', paragraphSpacing: number = 0, letterSpacingPx: number = 0,
    headingTitle: string = '', headingSizePx: number = fontSizePx, headingStyle: string = 'plain',
    commentOffsets: number[] = [], commentSizePx: number = 0,
    dialogueQuotePairs: string = ReaderDialogueRules.DEFAULT, headingLayout: ReaderRegionStyle = new ReaderRegionStyle(),
    continuous: boolean = false, cardHeight: number = 0, hotOffsets: number[] = [], hotSizePx: number = 0): OnlineTextPage[] {
    const heading = headingTitle.trim();
    const hiddenPrefix = OnlineTextPaginator.repeatedHeadingEnd(content, heading);
    const images = LocalTextImage.pattern();
    let match = images.exec(content);
    if (match !== null) {
      const pages: OnlineTextPage[] = [];
      let start = hiddenPrefix;
      while (match !== null) {
        OnlineTextPaginator.appendImageText(pages, content, start, match.index, widthPx, 1,
          fontSizePx, lineHeight, fontFamily, fontWeight, alignment, paragraphSpacing, letterSpacingPx, commentOffsets, commentSizePx, dialogueQuotePairs, continuous, hotOffsets, hotSizePx);
        const page = OnlineTextPage.of(content, match.index, images.lastIndex);
        page.imageUrl = LocalTextImage.resolve(match[1]);
        if (!page.imageUrl) {
          start = images.lastIndex;
          match = images.exec(content);
          continue;
        }
        page.text = '';
        const size = LocalTextImage.size(match[1]);
        const naturalWidth = size !== undefined && size.width > 0 ? size.width : Math.min(widthPx, fontSizePx * 6);
        const naturalHeight = size !== undefined && size.height > 0 ? size.height : fontSizePx * 4;
        const scale = Math.min(1, Math.max(1, widthPx) / naturalWidth,
          heightPx > 1 ? heightPx / naturalHeight : 1);
        page.imageWidth = naturalWidth * scale;
        page.layoutHeight = naturalHeight * scale;
        page.layoutWidth = widthPx;
        page.trailingSpacing = fontSizePx * Math.max(0, Math.min(2, paragraphSpacing));
        pages.push(page);
        start = images.lastIndex;
        match = images.exec(content);
      }
      OnlineTextPaginator.appendImageText(pages, content, start, content.length, widthPx, 1,
        fontSizePx, lineHeight, fontFamily, fontWeight, alignment, paragraphSpacing, letterSpacingPx, commentOffsets, commentSizePx, dialogueQuotePairs, continuous, hotOffsets, hotSizePx);
      const last = pages[pages.length - 1];
      if (last?.imageUrl && cardHeight > 0 && last.layoutHeight + cardHeight > heightPx) {
        const available = Math.max(1, heightPx - cardHeight);
        last.imageWidth *= available / last.layoutHeight;
        last.layoutHeight = available;
      }
      const result = OnlineTextPaginator.composeHeading(content, pages, widthPx, heightPx, heading, headingSizePx, fontFamily, headingStyle, headingLayout, cardHeight);
      // 纯图片页在阅读视口内居中，图文混排仍按原顺序自然流动。
      if (heightPx > 1) {
        for (const item of result) {
          const images = item.parts.filter((part: OnlineTextPage): boolean => part.imageUrl.length > 0);
          if (images.length === 1 && item.parts.every((part: OnlineTextPage): boolean => part.isHeading || part.imageUrl.length > 0)) {
            const reserve = item === result[result.length - 1] ? cardHeight : 0;
            const extra = Math.max(0, (heightPx - reserve - item.layoutHeight) / 2);
            images[0].flowSpacing += extra;
            item.layoutHeight += extra;
          }
        }
      }
      return result;
    }
    const stackLines = continuous || heading.length > 0;
    const layout = OnlineTextPaginator.measure(content, widthPx, fontSizePx, lineHeight, fontFamily, fontWeight,
      alignment, paragraphSpacing, letterSpacingPx, commentOffsets, commentSizePx, hiddenPrefix, stackLines, hotOffsets, hotSizePx);
    const displayed = layout.displayed;
    const metrics = layout.metrics;
    // 先计入标题占用的高度，由原生层一次划分正文页，直接按页建立绘制数据。
    const headings: OnlineTextPage[] = heading ? OnlineTextPaginator.composeHeading(content, [], widthPx, 1,
      heading, headingSizePx, fontFamily, headingStyle, headingLayout) : [];
    let occupied = 0;
    for (const part of headings) {
      if (occupied + part.headingTop + part.layoutHeight > heightPx) occupied = 0;
      occupied += part.headingTop + part.layoutHeight + part.trailingSpacing;
    }
    const nativeStart = DiagnosticLogService.isEnabled() ? Date.now() : 0;
    const sourceOffsets = continuous ? displayed.scrollOffsets(layout.lines) : undefined;
    const pages = continuous ? displayed.scrollParagraphs() :
      OnlineTextPaginator.paginateMeasuredLines(displayed.text, layout.lines, heightPx, occupied, cardHeight);
    const splitMs = nativeStart ? Date.now() - nativeStart : 0;
    if (layout.dialogueQuotePairs !== dialogueQuotePairs) {
      layout.dialogueRanges = ReaderDialogueHighlighter.ranges(displayed.text, dialogueQuotePairs);
      layout.dialogueQuotePairs = dialogueQuotePairs;
    }
    const layoutStart = nativeStart ? Date.now() : 0;
    const plan = displayed.plan(pages, layout, stackLines);
    if (nativeStart) DiagnosticLogService.info('reader.rust',
      `lines=${metrics.length} continuous=${continuous} splitMs=${splitMs} layoutBridgeMs=${Date.now() - layoutStart}`);
    let cursor = 0;
    for (const page of pages) {
      page.paragraph = layout.paragraph;
      page.paintState = layout.paintState;
      page.layoutKey = layout.serial;
      page.displayStart = page.startOffset;
      page.layoutWidth = layout.width;
      page.startOffset = plan[cursor++];
      page.endOffset = plan[cursor++];
      page.firstLine = plan[cursor++];
      const endLine = plan[cursor++];
      page.layoutTop = plan[cursor++];
      page.layoutHeight = plan[cursor++];
      page.trailingSpacing = plan[cursor++];
      const dialogueCount = plan[cursor++];
      for (let line = page.firstLine; line < endLine; line++) page.lineShifts.push(plan[cursor++]);
      page.commentLineExtra = layout.commentLineExtra.slice(page.firstLine, endLine);
      page.lineMetrics = metrics.slice(page.firstLine, endLine);
      if (sourceOffsets) page.lineSourceOffsets = sourceOffsets.subarray(page.firstLine, endLine);
      for (let i = 0; i < dialogueCount; i++) {
        page.dialogueRanges.push(new ReaderDialogueRange(plan[cursor], plan[cursor + 1]));
        cursor += 2;
      }
    }
    if (!heading) return pages;
    const parts = headings.concat(pages);
    return heightPx <= 1 ? parts : OnlineTextPaginator.flowParts(content, parts, widthPx, heightPx, cardHeight);
  }

  /** 只隐藏章首完整匹配的标题；空白、全半角冒号和拆行不影响匹配，原文坐标保持不变。 */
  static repeatedHeadingEnd(content: string, title: string): number {
    return readerHeadingEnd(content.substring(0, 1025), title, content.length);
  }

  /** 标题只占布局空间，不进入正文、朗读或书签的字符坐标。 */
  private static composeHeading(content: string, parts: OnlineTextPage[], width: number, height: number,
    title: string, size: number, family: string, style: string, layout: ReaderRegionStyle, cardHeight: number = 0): OnlineTextPage[] {
    const headings: OnlineTextPage[] = [];
    if (title.length > 0) {
      const fontSize = Number.isFinite(size) ? Math.max(1, size) : 26;
      const weight = style === 'plain' ? 400 : 700;
      const textStyle: graphicsText.TextStyle = {
        fontSize: fontSize, fontWeight: weight / 100 - 1,
        fontFamilies: family ? [family] : [], fontVariations: [{ axis: 'wght', value: weight }],
        heightScale: 1.4, heightOnly: true, locale: 'zh-Hans'
      };
      const paragraphStyle: graphicsText.ParagraphStyle = {
        textStyle: textStyle, align: style === 'center' ? graphicsText.TextAlign.CENTER : graphicsText.TextAlign.LEFT,
        wordBreak: graphicsText.WordBreak.BREAK_WORD, breakStrategy: graphicsText.BreakStrategy.GREEDY
      };
      const builder = new graphicsText.ParagraphBuilder(paragraphStyle, graphicsText.FontCollection.getGlobalInstance());
      builder.pushStyle(textStyle);
      builder.addText(title);
      builder.popStyle();
      const paragraph = builder.build();
      paragraph.layoutSync(Math.max(1, width - layout.left - layout.right));
      const metrics = OnlineTextPaginator.measuredLines(paragraph);
      const serial = ++OnlineTextPaginator.layoutSerial;
      const paintState = new OnlineTextPaintState();
      for (let index = 0; index < metrics.length; index++) {
        const metric = metrics[index];
        const part = new OnlineTextPage();
        part.isHeading = true;
        part.headingColor = layout.color;
        part.insetLeft = layout.left;
        part.insetRight = layout.right;
        part.headingTop = index === 0 ? layout.top : 0;
        part.text = title.substring(metric.startIndex, metrics[index + 1]?.startIndex ?? title.length);
        part.paragraph = paragraph;
        part.paintState = paintState;
        part.layoutKey = serial;
        part.layoutWidth = width;
        part.layoutTop = metric.baseline - metric.ascent;
        part.layoutHeight = metric.ascent + metric.descent;
        part.firstLine = index;
        part.lineMetrics = [metric];
        part.lineShifts = [0];
        part.trailingSpacing = index === metrics.length - 1 ? fontSize * 0.6 + layout.bottom : 0;
        headings.push(part);
      }
    }
    const all = headings.concat(parts);
    return height <= 1 ? all : OnlineTextPaginator.flowParts(content, all, width, height, cardHeight);
  }

  private static appendImageText(pages: OnlineTextPage[], content: string, start: number, end: number,
    width: number, height: number, fontSize: number, lineHeight: number, family: string, weight: number,
    alignment: string, spacing: number, letterSpacingPx: number, commentOffsets: number[], commentSizePx: number,
    dialogueQuotePairs: string, continuous: boolean, hotOffsets: number[], hotSizePx: number): void {
    const section = content.substring(start, end);
    if (!section.trim()) return;
    const sourceStart = start + section.length - section.trimStart().length;
    const offsets = commentOffsets.filter((offset: number): boolean => offset > sourceStart && offset <= end)
      .map((offset: number): number => offset - sourceStart);
    const hot = hotOffsets.filter((offset: number): boolean => offset > sourceStart && offset <= end)
      .map((offset: number): number => offset - sourceStart);
    const textPages = OnlineTextPaginator.paginate(section.trim(), width, height, fontSize, lineHeight, family, weight, alignment, spacing, letterSpacingPx,
      '', fontSize, 'center', offsets, commentSizePx, dialogueQuotePairs, new ReaderRegionStyle(), continuous, 0, hot, hotSizePx);
    for (const page of textPages) {
      page.startOffset += sourceStart;
      page.endOffset += sourceStart;
      const starts = page.lineSourceOffsets;
      if (starts) {
        for (let i = 0; i < starts.length; i++) starts[i] += sourceStart;
      }
      pages.push(page);
    }
    if (textPages.length > 0) textPages[textPages.length - 1].endOffset = end;
  }

  /** 以正文行和完整插图为单位装页；剩余空间不足才换页，不放大小图。 */
  private static flowParts(content: string, parts: OnlineTextPage[], width: number, height: number, cardHeight: number): OnlineTextPage[] {
    const pages: OnlineTextPage[] = [];
    let page = OnlineTextPage.of(content, 0, 0);
    const geometry = new Float64Array(parts.length * 3);
    for (let i = 0; i < parts.length; i++) {
      geometry[i * 3] = parts[i].headingTop;
      geometry[i * 3 + 1] = parts[i].layoutHeight;
      geometry[i * 3 + 2] = parts[i].trailingSpacing;
    }
    let tailStart = parts.length - 1;
    if (cardHeight > 0 && tailStart > 0 && parts[tailStart].paragraph !== null) {
      const start = content.lastIndexOf('\n', parts[tailStart].startOffset - 1) + 1;
      while (tailStart > 0 && parts[tailStart - 1].paragraph === parts[tailStart].paragraph &&
        parts[tailStart - 1].startOffset >= start) tailStart--;
    }
    const plan = new Float64Array(readerFlow(geometry, height, Math.max(0, tailStart), cardHeight));
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i];
      if (plan[i * 3] === 1) {
        page.endOffset = part.startOffset;
        pages.push(page);
        page = OnlineTextPage.of(content, part.startOffset, part.startOffset);
      }
      part.flowSpacing = plan[i * 3 + 1];
      const previous = page.parts[page.parts.length - 1];
      if (previous !== undefined && part.paragraph !== null && previous.paragraph === part.paragraph) {
        const shift = previous.layoutHeight + part.flowSpacing - (part.layoutTop - previous.layoutTop);
        for (const value of part.lineShifts) previous.lineShifts.push(value + shift);
        previous.lineMetrics.push(...part.lineMetrics);
        previous.commentLineExtra.push(...part.commentLineExtra);
        for (const range of part.dialogueRanges) {
          previous.dialogueRanges.push(new ReaderDialogueRange(previous.text.length + range.start, previous.text.length + range.end));
        }
        previous.text += part.text;
        previous.endOffset = part.endOffset;
        previous.layoutHeight += part.flowSpacing + part.layoutHeight;
        previous.trailingSpacing = part.trailingSpacing;
      } else {
        page.parts.push(part);
      }
      page.layoutWidth = width;
      page.layoutHeight = plan[i * 3 + 2];
      page.endOffset = part.endOffset;
    }
    if (page.parts.length > 0) { page.endOffset = content.length; pages.push(page); }
    return pages;
  }

  private static measure(content: string, widthPx: number, fontSizePx: number, lineHeight: number,
    fontFamily: string, fontWeight: number, alignment: string, paragraphSpacing: number, letterSpacingPx: number,
    commentOffsets: number[], commentSizePx: number, hiddenPrefix: number, withHeading: boolean,
    hotOffsets: number[], hotSizePx: number): OnlineTextLayout {
    const spacing = Number.isFinite(paragraphSpacing) ? Math.max(0, Math.min(2, paragraphSpacing)) : 0;
    const key = `${widthPx}:${fontSizePx}:${lineHeight}:${fontWeight}:${alignment}:${fontFamily}:${spacing}:${letterSpacingPx}:${commentSizePx}:${commentOffsets.join(',')}:${hiddenPrefix}:${withHeading}:${hotSizePx}:${hotOffsets.join(',')}`;
    const cachedIndex = OnlineTextPaginator.layouts.findIndex((item: OnlineTextLayout): boolean =>
      item.key === key && item.source === content);
    if (cachedIndex >= 0) {
      const cached = OnlineTextPaginator.layouts.splice(cachedIndex, 1)[0];
      OnlineTextPaginator.layouts.push(cached);
      return cached;
    }
    const layout = new OnlineTextLayout();
    layout.source = content;
    layout.key = key;
    layout.serial = ++OnlineTextPaginator.layoutSerial;
    // 获取正文时已标准化；替换后的文字必须保持坐标，不能再次 trim/解码/去标签。
    const prepared = OnlineTextPaginator.layouts.find((item: OnlineTextLayout): boolean =>
      item.source === content && item.displayed.hiddenPrefix === hiddenPrefix);
    layout.displayed = prepared?.displayed ?? OnlineTextIndentedContent.fromNormalized(content, hiddenPrefix);
    if (layout.displayed.text.length === 0) return layout;
    const safeWidth = Math.max(1, widthPx);
    const safeFontSize = Math.max(1, fontSizePx);
    const safeLineHeight = Math.max(1, lineHeight);
    const textStyle: graphicsText.TextStyle = {
      fontSize: safeFontSize,
      letterSpacing: letterSpacingPx,
      fontWeight: Math.max(0, Math.min(8, Math.round(fontWeight / 100) - 1)),
      // 空列表由全局字体集合匹配用户当前的系统字体。
      fontFamilies: fontFamily.length > 0 ? [fontFamily] : [],
      fontVariations: [{ axis: 'wght', value: fontWeight }],
      heightScale: safeLineHeight,
      heightOnly: true,
      locale: 'zh-Hans'
    };
    const paragraphStyle: graphicsText.ParagraphStyle = {
      textStyle: textStyle,
      align: OnlineTextPaginator.textAlign(alignment),
      wordBreak: graphicsText.WordBreak.BREAK_WORD,
      breakStrategy: graphicsText.BreakStrategy.GREEDY
    };
    const builder = new graphicsText.ParagraphBuilder(
      paragraphStyle, graphicsText.FontCollection.getGlobalInstance());
    builder.pushStyle(textStyle);
    layout.displayed.appendToBuilder(builder, textStyle);
    builder.popStyle();
    const paragraph = builder.build();
    paragraph.layoutSync(safeWidth);
    const metrics = OnlineTextPaginator.measuredLines(paragraph);
    const lines = new Float64Array(metrics.length * 3);
    layout.geometry = new Float64Array(metrics.length * 3);
    const comments = new Set<number>(commentOffsets);
    const hotCards = new Set<number>(hotOffsets);
    for (let i = 0; i < metrics.length; i++) {
      const metric = metrics[i];
      const next = metrics[i + 1];
      let extra = 0;
      let hotExtra = 0;
      if (comments.size > 0 || hotCards.size > 0) {
        const displayedEnd = next?.startIndex ?? layout.displayed.text.length;
        const body = layout.displayed.text.substring(metrics[i].startIndex, displayedEnd).trimEnd();
        const end = metrics[i].startIndex + body.length;
        const offset = layout.displayed.sourceOffsetForDisplay(end);
        if (body.length > 0 && hotCards.has(offset)) hotExtra = hotSizePx;
        if (body.length > 0 && commentSizePx > 0 && comments.has(offset)) {
          let start = end - 1;
          const low = layout.displayed.text.charCodeAt(start);
          const high = layout.displayed.text.charCodeAt(start - 1);
          if (low >= 0xDC00 && low <= 0xDFFF && high >= 0xD800 && high <= 0xDBFF) start--;
          const boxes = paragraph.getRectsForRange({
            start: start,
            end: end
          }, graphicsText.RectWidthStyle.TIGHT, graphicsText.RectHeightStyle.TIGHT);
          const last = boxes[boxes.length - 1];
          // 仅段尾放不下图标时增加一行图标高度，正文始终使用完整对称宽度。
          if (last && last.rect.right + commentSizePx > safeWidth) extra = commentSizePx;
        }
      }
      layout.commentLineExtra.push(extra);
      layout.geometry[i * 3] = metric.baseline - metric.ascent;
      layout.geometry[i * 3 + 1] = metric.baseline + metric.descent;
      layout.geometry[i * 3 + 2] = extra + hotExtra;
      lines[i * 3] = metric.startIndex;
      lines[i * 3 + 1] = (withHeading ? metric.baseline + metric.descent - (metric.baseline - metric.ascent) :
        Math.max(1, metric.height)) + extra + hotExtra;
      if (next !== undefined && layout.displayed.text.charAt(next.startIndex - 1) === '\n') {
        lines[i * 3 + 2] = safeFontSize * spacing;
      }
    }
    layout.width = safeWidth;
    layout.paragraph = paragraph;
    layout.metrics = metrics;
    layout.lines = lines;
    // Bound retained native layouts by both count and source size; oversized chapters remain uncached.
    if (content.length <= 160000) {
      OnlineTextPaginator.layouts.push(layout);
      let total = OnlineTextPaginator.layouts.reduce((sum: number, item: OnlineTextLayout): number => sum + item.source.length, 0);
      while (OnlineTextPaginator.layouts.length > 4 || total > 160000) {
        const removed = OnlineTextPaginator.layouts.shift();
        if (removed !== undefined) total -= removed.source.length;
      }
    }
    return layout;
  }

  private static textAlign(value: string): graphicsText.TextAlign {
    if (value === 'start') return graphicsText.TextAlign.LEFT;
    if (value === 'center') return graphicsText.TextAlign.CENTER;
    if (value === 'end') return graphicsText.TextAlign.RIGHT;
    return graphicsText.TextAlign.JUSTIFY;
  }

  private static paginateMeasuredLines(content: string, lines: Float64Array,
    heightPx: number, headingHeight: number, cardHeight: number): OnlineTextPage[] {
    const tailOffset = cardHeight > 0 ? content.lastIndexOf('\n') + 1 : content.length;
    const ends = new Uint32Array(readerPageEnds(lines, content.length, heightPx, headingHeight, tailOffset, cardHeight));
    const pages: OnlineTextPage[] = [];
    let start = 0;
    for (let i = 0; i < ends.length; i++) {
      pages.push(OnlineTextPage.of(content, start, ends[i]));
      start = ends[i];
    }
    return pages;
  }

  static pageIndexForOffset(pages: OnlineTextPage[], charOffset: number): number {
    if (pages.length === 0) return 0;
    const offset = Math.max(0, charOffset);
    if (offset === 0) return 0;
    let low = 0;
    let high = pages.length - 1;
    while (low < high) {
      const mid = Math.floor((low + high) / 2);
      if (offset < pages[mid].endOffset) high = mid;
      else low = mid + 1;
    }
    return low;
  }

}

import { ReaderParagraphComment, ReaderCommentChapter } from '../../model/ReaderComment';
import { ReaderTextDocument } from '../../model/ReaderTools';
import { ReaderActionHot, ReaderActionMarker } from '../rulesource/light/upstream/core/book/ReaderActionMarker';
import { ReaderImageMarker } from '../rulesource/light/upstream/core/book/ReaderImageMarker';
import { LocalTextImage } from './LocalTextImage';
import { OnlineTextPaginator } from './OnlineTextPaginator';

/** 将轻页插图和段评接入正文；规范化和替换后仍保持原文坐标。 */
export class ReaderCommentContent {
  static stripActionMarkers(content: string): string {
    return ReaderActionMarker.strip(content);
  }

  static parse(content: string, richContent: string): ReaderCommentChapter {
    const result = new ReaderCommentChapter();
    result.content = OnlineTextPaginator.normalizeContent(content);
    result.commentsLoaded = true;
    const limited = ReaderActionMarker.limit(richContent);
    const imagePattern = /\[\[LEGADO_EPUB_IMAGE:[\s\S]*?\]\]/g;
    const plain = OnlineTextPaginator.normalizeContent(ReaderActionMarker.strip(limited.replace(imagePattern, '')));
    // 只恢复与当前纯正文一致的富文本，防止旧章节的图片和段评串入新正文。
    const rich = limited.replace(imagePattern, (marker: string): string => {
      const info = ReaderImageMarker.parse(marker);
      if (!LocalTextImage.resolve(info.source)) return '';
      if (info.width > 0 && info.height > 0) LocalTextImage.rememberSize(info.source, info.width, info.height);
      return LocalTextImage.token(info.source);
    });
    if (limited.includes(ReaderImageMarker.PREFIX) &&
      plain.replace(/\s/g, '') === result.content.replace(/\s/g, '')) {
      result.content = OnlineTextPaginator.normalizeContent(ReaderActionMarker.strip(rich));
    }
    if (!ReaderActionMarker.has(richContent)) return result;
    let token = '\uE100JT_COMMENT';
    while (rich.includes(token)) token += '_';
    const comments: ReaderParagraphComment[] = [];
    let chapter: ReaderParagraphComment | undefined = undefined;
    const pieces: string[] = [];
    let cursor = 0;
    while (cursor < rich.length) {
      const bounds = ReaderActionMarker.findFirstRawRange(rich, cursor);
      if (bounds.length < 2) { pieces.push(rich.substring(cursor)); break; }
      pieces.push(rich.substring(cursor, bounds[0]));
      const action = ReaderActionMarker.parse(rich.substring(bounds[0], bounds[1]));
      if (action && /本章说|章评|本章想法/.test(action.title + ' ' + action.label)) {
        chapter = new ReaderParagraphComment();
        chapter.offset = result.content.length;
        chapter.label = action.label;
        chapter.title = action.title;
        chapter.url = action.url;
        chapter.chapterCount = action.count;
        chapter.preview = action.hots[0]?.text || (action.preview === action.count ? '' : action.preview);
        chapter.likes = action.likes;
        chapter.hots = action.hots;
        chapter.emojis = action.emojis;
        if (chapter.hots.length === 0 && chapter.preview) {
          const hot = new ReaderActionHot();
          hot.text = chapter.preview;
          hot.likes = action.likes;
          chapter.hots = [hot];
        }
      } else if (action && (action.url.startsWith('plugin-interaction://') || action.cardOnly || ReaderCommentContent.isParagraph(action.label, action.title) ||
        (action.preview && /热评|段评|paragraph/i.test(action.title)))) {
        const comment = new ReaderParagraphComment();
        comment.label = action.label;
        comment.title = action.title;
        comment.url = action.url;
        comment.preview = action.preview;
        comment.likes = action.likes;
        if (action.preview) comment.hotUrl = action.url;
        comment.emojis = action.emojis;
        comment.cardOnly = action.cardOnly;
        pieces.push(token + comments.length + '\uE101');
        comments.push(comment);
      }
      cursor = bounds[1];
    }
    // 临时哨兵只参与规范化，绝不进入缓存、复制或朗读文本。
    const decorated = OnlineTextPaginator.normalizeContent(pieces.join(''));
    const tokenPattern = new RegExp(token + '(\\d+)\uE101', 'g');
    const stripped = decorated.replace(tokenPattern, '');
    if (stripped.replace(/\s/g, '') !== result.content.replace(/\s/g, '')) return result;
    const offsets: number[] = [];
    let removed = 0;
    let match = tokenPattern.exec(decorated);
    while (match !== null) {
      offsets[Number(match[1])] = match.index - removed;
      removed += match[0].length;
      match = tokenPattern.exec(decorated);
    }
    let source = 0;
    let target = 0;
    let lastEnd = 0;
    for (let index = 0; index < comments.length; index++) {
      const end = offsets[index];
      if (end === undefined) continue;
      while (source < end) {
        if (!/\s/.test(stripped.charAt(source))) {
          while (target < result.content.length && /\s/.test(result.content.charAt(target))) target++;
          target++;
          lastEnd = target;
        }
        source++;
      }
      if (lastEnd === 0) continue;
      const comment = comments[index];
      comment.offset = lastEnd;
      const existing = result.comments.findIndex((item: ReaderParagraphComment): boolean => item.offset === lastEnd);
      if (existing < 0) {
        result.comments.push(comment);
      } else {
        const previous = result.comments[existing];
        const bubble = ReaderCommentContent.isParagraph(comment.label, comment.title) ? comment : previous;
        const hot = comment.preview ? comment : previous;
        bubble.preview = hot.preview;
        bubble.likes = hot.likes;
        bubble.hotUrl = hot.hotUrl;
        bubble.emojis = hot.emojis;
        result.comments[existing] = bubble;
      }
    }
    if (chapter) result.comments.unshift(chapter);
    return result;
  }

  static isParagraph(label: string, title: string): boolean {
    const text = title + ' ' + label;
    if (/本章说|章评|chapter/i.test(text) || !/段评|paragraph|comment|review/i.test(text)) return false;
    // 入口存在不代表有评论；无计数的通用“段评”按钮不生成气泡。
    const count = /(?:段评|paragraph|comments?|reviews?)\s*[：:(（·]?\s*(\d+(?:\.\d+)?)\s*([万千kKwW]?)\+?\s*(?:条)?\s*[)）]?\s*$/i.exec(label);
    return count !== null && Number(count[1]) > 0;
  }

  static display(comments: ReaderParagraphComment[], document: ReaderTextDocument): ReaderParagraphComment[] {
    const output: ReaderParagraphComment[] = [];
    for (const item of comments) {
      if (!item.preview && !item.url.startsWith('plugin-interaction://') &&
        !ReaderCommentContent.isParagraph(item.label, item.title)) continue;
      const offset = document.toDisplay(item.offset);
      const before = document.toDisplay(Math.max(0, item.offset - 1));
      if (offset <= before || offset <= 0) continue;
      const comment = new ReaderParagraphComment();
      comment.offset = offset;
      comment.label = item.label;
      comment.title = item.title;
      comment.url = item.url;
      comment.messages = item.messages;
      comment.preview = item.preview;
      comment.likes = item.likes;
      comment.hotUrl = item.hotUrl;
      comment.emojis = item.emojis;
      comment.cardOnly = item.cardOnly;
      output.push(comment);
    }
    return output;
  }
}

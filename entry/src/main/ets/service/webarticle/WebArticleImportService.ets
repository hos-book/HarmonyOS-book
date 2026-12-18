import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { Book, Chapter } from '../../model/Book';
import { WebArticleDocument } from '../../model/WebArticle';
import { DataService } from '../DataService';
import { PreferenceService } from '../PreferenceService';
import { LocalTextImage } from '../text/LocalTextImage';
import { WebArticleFetchService } from './WebArticleFetchService';
import { AppLocale } from '../../utils/AppLocale';

/** 网页阅读成书：保存正文与配图，生成单章本地书并加入书架。 */
export class WebArticleImportService {
  static async importDocument(context: common.Context, document: WebArticleDocument,
    onPhase: (text: string) => void): Promise<string> {
    const id = `import_web_${Date.now().toString()}`;
    const directory = `${context.filesDir}/ebooks/${id}`;
    await fileIo.mkdir(directory, true);
    onPhase(AppLocale.text($r('app.string.web_article_phase_images')));
    const images = await WebArticleFetchService.downloadImages(directory, document.blocks, document.url,
      (done: number, total: number): void => onPhase(AppLocale.text(
        $r('app.string.web_article_phase_images_progress'), done, total)));
    const title = document.title.trim().length > 0 ? document.title.trim() : AppLocale.text($r('app.string.web_article_untitled'));
    const content = WebArticleImportService.compose(document, images);
    if (content.trim().length === 0) throw new Error(AppLocale.text($r('app.string.web_article_error_empty')));
    const chapterPath = `${directory}/0.txt`;
    await WebArticleImportService.writeText(chapterPath, content);
    const book: Book = {
      id: id,
      contentType: 'text',
      title: title,
      author: document.byline.trim().length > 0 ? document.byline.trim() : document.site,
      narrator: '',
      cover: '',
      category: 'import',
      intro: document.site.length > 0 ? `${document.site} · ${document.url}` : document.url,
      totalDuration: 0,
      chapterCount: 1,
      rating: 0,
      tags: ['本地导入'],
      chapters: [],
      bookUrl: `local-text://${id}`,
      sourceUrl: '',
      tocComplete: true
    };
    const chapter: Chapter = {
      id: `${id}-c0`, index: 1, title: title, duration: 0,
      source: { type: 'file', value: chapterPath }
    };
    book.chapters.push(chapter);
    await DataService.addImportedBook(book);
    try {
      if (!await PreferenceService.isFavorite(id)) await PreferenceService.toggleFavorite(id);
    } catch (_error) { /* 收藏失败时书籍仍可打开 */ }
    return id;
  }

  /** 按抽取顺序拼正文，配图以图片标记嵌入原位。 */
  private static compose(document: WebArticleDocument, images: string[]): string {
    const parts: string[] = [];
    const title = document.title.trim();
    let leadingHandled = false;
    if (document.byline.trim().length > 0) parts.push(document.byline.trim());
    if (document.site.length > 0) parts.push(document.site);
    parts.push(document.url);
    for (let index = 0; index < document.blocks.length; index++) {
      const block = document.blocks[index];
      if (!leadingHandled && block.kind !== 'image' && block.text.trim().length > 0) {
        leadingHandled = true;
        if (block.kind === 'heading' && title.length > 0 && block.text.trim() === title) continue;
      }
      if (block.kind === 'image') {
        if (images[index].length > 0) parts.push(LocalTextImage.token(images[index]));
        continue;
      }
      const text = block.text.trim();
      if (text.length === 0) continue;
      if (block.kind === 'item') parts.push(`· ${text}`);
      else parts.push(text);
    }
    return parts.join('\n\n');
  }

  private static async writeText(path: string, text: string): Promise<void> {
    const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY |
      fileIo.OpenMode.TRUNC);
    try {
      await fileIo.write(file.fd, text);
    } finally {
      await fileIo.close(file);
    }
  }
}

import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { ShelfCardBook } from '../widget/ShelfCardBook';
import { DataService } from './DataService';
import { PreferenceService } from './PreferenceService';
import { ReaderWidgetService } from './ReaderWidgetService';
import { WidgetUpdater } from './WidgetUpdater';

export const SCENE_SHELF_CARD = 'SceneShelfCard';

class SceneShelfBinding {
  books: ShelfCardBook[] = [];
  pageLeft: string = '';
  pageRight: string = '';
  chapterTitle: string = '';
}

/** 将现有阅听记录转换为桌面书架的展示数据。 */
export class SceneShelfWidgetService {
  static refresh(context: common.Context, formId: string = '', register: boolean = false): void {
    SceneShelfWidgetService.update(context, formId, register).catch((error: Error): void => {
      hilog.warn(0xFF00, 'SceneShelfWidget', 'refresh failed: %{public}s', error.message);
    });
  }

  private static async update(context: common.Context, formId: string, register: boolean): Promise<void> {
    await PreferenceService.init(context);
    if (register) await PreferenceService.addWidgetFormId(SCENE_SHELF_CARD, formId);
    const ids = formId ? [formId] : await PreferenceService.getWidgetFormIds(SCENE_SHELF_CARD);
    if (ids.length === 0) return;
    DataService.setContext(context);
    const library = await DataService.getBooks(context);
    const favorites = await PreferenceService.getShelfFavorites();
    const reader = await ReaderWidgetService.latest(context);
    const player = await PreferenceService.getWidgetPlayerSnapshot();
    const latestId = player && player.updatedAt > (reader.updatedAt ?? 0) ? player.bookId : reader.bookId;
    const visible = library.filter((book: Book): boolean => !BookPresentation.isHidden(book.id));
    const front = visible.find((book: Book): boolean => book.id === latestId);
    const ordered: Book[] = front ? [front] : [];
    for (const id of favorites) {
      const book = visible.find((item: Book): boolean => item.id === id);
      if (book && book.id !== front?.id) ordered.push(book);
      if (ordered.length === 4) break;
    }
    const data = new SceneShelfBinding();
    if (ordered[0]?.id === reader.bookId) {
      data.pageLeft = (reader.pageText ?? '').substring(0, 110);
      data.pageRight = (reader.pageText ?? '').substring(110, 220);
      data.chapterTitle = reader.chapterTitle;
    }
    const covers = await Promise.all(ordered.map((book: Book): Promise<string | null> =>
      WidgetUpdater.resolveFormCover(context, book.id, book.cover, book.title, book.author, true)));
    const files: fileIo.File[] = [];
    const images: string[] = [];
    try {
      for (let index = 0; index < ordered.length; index++) {
        const book = ordered[index];
        const slot = new ShelfCardBook();
        slot.id = book.id;
        slot.title = book.title;
        slot.target = book.contentType === 'text' ? 'reader' :
          book.contentType === 'comic' ? 'comicReader' : 'shelfPlayer';
        const path = covers[index];
        if (path) {
          const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
          files.push(file);
          const name = `scene_shelf_${Date.now()}_${index}`;
          slot.cover = `memory://${name}`;
          images.push(`"${name}":${file.fd}`);
        }
        data.books.push(slot);
      }
      const pictures = images.length > 0 ? `,"formImages":{${images.join(',')}}` : '';
      const payload = JSON.stringify(data).slice(0, -1) + pictures + '}';
      const binding = formBindingData.createFormBindingData(payload);
      for (const id of ids) await formProvider.updateForm(id, binding);
    } finally {
      for (const file of files) await fileIo.close(file);
    }
  }
}

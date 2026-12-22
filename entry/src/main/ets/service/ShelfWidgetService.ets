import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { ShelfCardBook } from '../widget/ShelfCardBook';
import { DataService } from './DataService';
import { PreferenceService } from './PreferenceService';
import { WidgetUpdater } from './WidgetUpdater';

export const SHELF_CARD = 'ShelfCard';

export class ShelfWidgetService {
  static refresh(context: common.Context, formId: string = '', register: boolean = false): void {
    ShelfWidgetService.update(context, formId, register).catch((error: Error): void => {
      hilog.warn(0xFF00, 'ShelfWidget', 'refresh failed: %{public}s', error.message);
    });
  }

  private static async update(context: common.Context, formId: string, register: boolean): Promise<void> {
    if (formId) DataService.setContext(context);
    await PreferenceService.init(context);
    if (register) await PreferenceService.addWidgetFormId(SHELF_CARD, formId);
    const ids = formId ? [formId] : await PreferenceService.getWidgetFormIds(SHELF_CARD);
    if (ids.length === 0) return;

    const favorites = await PreferenceService.getShelfFavorites();
    const byId = new Map<string, Book>();
    for (const book of await DataService.getBooks(context)) byId.set(book.id, book);
    const books: Book[] = [];
    for (const id of favorites) {
      const book = byId.get(id);
      if (book && !BookPresentation.isHidden(id)) books.push(book);
      if (books.length === 12) break;
    }
    const covers = await Promise.all(books.map((book: Book): Promise<string | null> =>
      WidgetUpdater.resolveFormCover(context, book.id, book.cover, book.title, book.author, true)));
    const files: fileIo.File[] = [];
    const images: string[] = [];
    const slots: ShelfCardBook[] = [];
    const stamp = Date.now();
    try {
      for (let i = 0; i < books.length; i++) {
        const book = books[i];
        const slot = new ShelfCardBook();
        slot.id = book.id;
        slot.title = book.title;
        slot.target = book.contentType === 'text' ? 'reader' :
          book.contentType === 'comic' ? 'comicReader' : 'shelfPlayer';
        const path = covers[i];
        if (path) {
          try {
            const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
            files.push(file);
            const name = `shelf_${stamp}_${i}`;
            slot.cover = `memory://${name}`;
            images.push(`"${name}":${file.fd}`);
          } catch (_) { /* 使用书名封面。 */ }
        }
        slots.push(slot);
      }
      const pictures = images.length > 0 ? `,"formImages":{${images.join(',')}}` : '';
      const binding = formBindingData.createFormBindingData(`{"books":${JSON.stringify(slots)}${pictures}}`);
      for (const id of ids) await formProvider.updateForm(id, binding);
    } finally {
      for (const file of files) await fileIo.close(file);
    }
  }
}

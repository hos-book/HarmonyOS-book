import { webview } from '@kit.ArkWeb';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { ShelfCollectionGroup } from '../model/ShelfCollection';
import { TextReadingPosition } from '../model/TextReading';
import { CoverLoader } from '../service/CoverLoader';
import { PlayHistoryItem } from '../service/PreferenceService';
import { AppLocale } from '../utils/AppLocale';
import { OneShotCoverState, OneShotRect, OneShotTransitionCoordinator, OneShotTransitionIds } from '../utils/OneShotTransition';

const STELLAR_ORIGIN: string = 'https://stellar.local.invalid/';
const STELLAR_VIEW: string = 'stellar-shelf-web';
const STELLAR_FILES: Record<string, string> = {
  'index.html': 'text/html', 'shelf.css': 'text/css', 'space.js': 'text/javascript',
  'shelf.js': 'text/javascript', 'sky.png': 'image/png', 'stock.png': 'image/png'
};

type StellarRow = Array<string | number | boolean>;

@ComponentV2
export struct StellarShelfView {
  @Require @Param groups: ShelfCollectionGroup[];
  @Require @Param currentGroup: string;
  @Require @Param textProgress: Map<string, TextReadingPosition>;
  @Require @Param chapterIndexes: Record<string, number>;
  @Require @Param history: Record<string, PlayHistoryItem>;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param night: boolean = false;
  @Param active: boolean = false;
  @Param loading: boolean = false;
  @Event onBook: (book: Book, rect?: OneShotRect) => void = () => {};
  @Local coverState: OneShotCoverState = OneShotTransitionCoordinator.getInstance().coverState;
  @Event onGroup: (id: string) => void = () => {};
  @Event onShelfTouch: (active: boolean) => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private books: Map<string, Book> = new Map<string, Book>();
  private ready: boolean = false;

  aboutToDisappear(): void {
    this.ready = false;
    this.onShelfTouch(false);
  }

  private configure(): void {
    const labels: Record<string, string> = {
      'atlas': AppLocale.text($r('app.string.stellar_atlas')),
      'all': AppLocale.text($r('app.string.stellar_all')),
      'groups': AppLocale.text($r('app.string.stellar_groups')),
      'find': AppLocale.text($r('app.string.stellar_find')),
      'query': AppLocale.text($r('app.string.stellar_query')),
      'none': AppLocale.text($r('app.string.stellar_none')),
      'prev': AppLocale.text($r('app.string.stellar_prev')),
      'next': AppLocale.text($r('app.string.stellar_next')),
      'jump': AppLocale.text($r('app.string.stellar_jump')),
      'read': AppLocale.text($r('app.string.stellar_read')),
      'listened': AppLocale.text($r('app.string.stellar_listened')),
      'chapter': AppLocale.text($r('app.string.stellar_chapter')),
      'episode': AppLocale.text($r('app.string.stellar_episode')),
      'count': AppLocale.text($r('app.string.stellar_count')),
      'close': AppLocale.text($r('app.string.stellar_close')),
      'group_empty': AppLocale.text($r('app.string.stellar_group_empty')),
      'unread': AppLocale.text($r('app.string.shelf_read_not_started')),
      'unplayed': AppLocale.text($r('app.string.shelf_listen_not_started')),
      'empty': AppLocale.text($r('app.string.shelf_empty_hint'))
    };
    const wishes: string[] = [
      AppLocale.text($r('app.string.stellar_wish_0')), AppLocale.text($r('app.string.stellar_wish_1')),
      AppLocale.text($r('app.string.stellar_wish_2')), AppLocale.text($r('app.string.stellar_wish_3')),
      AppLocale.text($r('app.string.stellar_wish_4')), AppLocale.text($r('app.string.stellar_wish_5')),
      AppLocale.text($r('app.string.stellar_wish_6')), AppLocale.text($r('app.string.stellar_wish_7'))
    ];
    const morning: string[] = [
      AppLocale.text($r('app.string.stellar_morning_0')), AppLocale.text($r('app.string.stellar_morning_1')),
      AppLocale.text($r('app.string.stellar_morning_2')), AppLocale.text($r('app.string.stellar_morning_3')),
      AppLocale.text($r('app.string.stellar_morning_4')), AppLocale.text($r('app.string.stellar_morning_5')),
      AppLocale.text($r('app.string.stellar_morning_6')), AppLocale.text($r('app.string.stellar_morning_7'))
    ];
    this.send('configure(' + JSON.stringify(labels) + ',' + JSON.stringify(wishes) + ',' +
      JSON.stringify(morning) + ')');
  }

  private send(command: string): void {
    this.controller.runJavaScript('window.stellar.' + command).catch((): void => {});
  }

  @Monitor('topInset', 'bottomInset')
  private layoutScene(): void {
    if (this.ready) this.send(`layout(${this.topInset},${this.bottomInset})`);
  }

  @Monitor('night')
  private applySky(): void {
    if (this.ready) this.send(`setNight(${this.night})`);
  }

  @Monitor('active')
  private animateScene(): void {
    if (this.ready) this.send(`setActive(${this.active})`);
  }

  @Monitor('coverState.hiddenSourceId')
  private updateCoverVisibility(): void {
    if (this.ready) this.send(`hideCover(${this.coverState.hiddenSourceId === OneShotTransitionIds.STELLAR_COVER})`);
  }

  private bookRow(book: Book): StellarRow {
    const audio = book.contentType !== 'text' && book.contentType !== 'comic';
    const index = (audio ? this.chapterIndexes[book.id] : this.textProgress.get(book.id)?.resourceIndex) ?? -1;
    const count = book.chapters?.length || book.chapterCount;
    const record = this.history[book.id];
    const duration = record?.durationMs ?? 0;
    const fraction = audio && duration > 0 ? record.progressMs / duration : 0;
    const progress = index >= 0 && count > 0 ? (index + (audio ? fraction : 1)) / count : fraction;
    return [book.id, book.title, book.author, !!book.cover, audio, index, Math.min(100, Math.round(progress * 100))];
  }

  @Monitor('groups', 'currentGroup', 'textProgress', 'chapterIndexes', 'history', 'loading')
  private syncBooks(): void {
    if (!this.ready) return;
    const rows: StellarRow[] = [];
    const sections: string[][] = [];
    this.books.clear();
    for (const group of this.groups) {
      const title = group.id === '' ? AppLocale.text($r('app.string.stellar_all')) :
        group.id === BookPresentation.UNGROUPED ? AppLocale.text($r('app.string.shelf_group_none')) : group.id;
      const section: string[] = [group.id, title];
      for (const book of group.books) {
        section.push(book.id);
        if (this.books.has(book.id)) continue;
        this.books.set(book.id, book);
        rows.push(this.bookRow(book));
      }
      sections.push(section);
    }
    this.send('setLibrary(' + JSON.stringify(rows) + ',' + JSON.stringify(sections) + ',' +
      JSON.stringify(this.currentGroup) + ',' + this.loading + ')');
  }

  private handleNavigation(url: string): boolean {
    if (url === STELLAR_ORIGIN + 'index.html') return false;
    if (url.startsWith(STELLAR_ORIGIN + 'open/')) {
      const parts = url.substring(STELLAR_ORIGIN.length + 5).split('/');
      const book = this.books.get(decodeURIComponent(parts[0]));
      if (book) this.onBook(book, this.coverRect(parts));
    } else if (url.startsWith(STELLAR_ORIGIN + 'group/')) {
      this.onGroup(decodeURIComponent(url.substring(STELLAR_ORIGIN.length + 6)));
    }
    return true;
  }

  private coverRect(parts: string[]): OneShotRect | undefined {
    const view = OneShotRect.measure(this.getUIContext(), STELLAR_VIEW);
    if (!view) return undefined;
    const rect = new OneShotRect();
    rect.leftPx = view.leftPx + Number(parts[1]) * view.widthPx;
    rect.topPx = view.topPx + Number(parts[2]) * view.heightPx;
    rect.widthPx = Number(parts[3]) * view.widthPx;
    rect.heightPx = Number(parts[4]) * view.heightPx;
    return rect;
  }

  private async loadCover(response: WebResourceResponse, book: Book): Promise<void> {
    try {
      response.setResponseData(await CoverLoader.loadOriginal(book.cover));
      response.setResponseMimeType('image/jpeg');
      response.setResponseCode(200);
      response.setReasonMessage('OK');
    } catch (_error) {
      response.setResponseCode(404);
      response.setReasonMessage('Missing cover');
      response.setResponseData('');
    }
    response.setResponseIsReady(true);
  }

  private resource(url: string): WebResourceResponse {
    const response = new WebResourceResponse();
    const path = url.startsWith(STELLAR_ORIGIN) ? url.substring(STELLAR_ORIGIN.length) : '';
    if (Object.keys(STELLAR_FILES).includes(path)) {
      response.setResponseMimeType(STELLAR_FILES[path]);
      response.setResponseData($rawfile('stellar_shelf/' + path));
      response.setResponseEncoding('utf-8');
      response.setResponseCode(200);
      response.setReasonMessage('OK');
      return response;
    }
    const book = path.startsWith('cover/') ? this.books.get(decodeURIComponent(path.substring(6))) : undefined;
    if (book) {
      response.setResponseIsReady(false);
      this.loadCover(response, book);
    } else {
      response.setResponseCode(404);
      response.setReasonMessage('Missing resource');
      response.setResponseMimeType('text/plain');
      response.setResponseData('');
    }
    return response;
  }

  build() {
    Web({ src: STELLAR_ORIGIN + 'index.html', controller: this.controller, incognitoMode: true })
      .id(STELLAR_VIEW)
      .width('100%').height('100%').backgroundColor(this.night ? '#040509' : '#DEF3F8')
      .javaScriptAccess(true).fileAccess(false).domStorageAccess(false).databaseAccess(false)
      .onlineImageAccess(true).mixedMode(MixedMode.None).zoomAccess(false)
      .horizontalScrollBarAccess(false).verticalScrollBarAccess(false)
      .onInterceptRequest((event): WebResourceResponse => this.resource(event?.request.getRequestUrl() ?? ''))
      .onLoadIntercept((event): boolean => this.handleNavigation(event?.data.getRequestUrl() ?? ''))
      .onPageEnd((): void => {
        this.ready = true;
        this.configure();
        this.applySky();
        this.layoutScene();
        this.syncBooks();
        this.animateScene();
      })
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down) this.onShelfTouch(true);
        else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.onShelfTouch(false);
      })
  }
}

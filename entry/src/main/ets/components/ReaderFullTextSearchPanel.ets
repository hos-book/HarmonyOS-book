import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { Book } from '../model/Book';
import { ReaderFullTextSearch, ReaderSearchMatch, ReaderSearchProgress } from '../service/text/ReaderFullTextSearch';
import { AppColor } from '../theme/Theme';

class ReaderSearchDataSource implements IDataSource {
  private items: ReaderSearchMatch[] = [];
  private listeners: DataChangeListener[] = [];
  update(items: ReaderSearchMatch[]): void {
    this.items = items.slice();
    this.listeners.forEach((listener: DataChangeListener): void => listener.onDataReloaded());
  }
  totalCount(): number { return this.items.length; }
  getData(index: number): ReaderSearchMatch { return this.items[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((value: DataChangeListener): boolean => value !== listener);
  }
}

@ObservedV2
export class ReaderSearchSession {
  @Trace query: string = '';
  @Trace searching: boolean = false;
  @Trace searched: boolean = false;
  @Trace completed: number = 0;
  @Trace failed: number = 0;
  @Trace count: number = 0;
  @Trace limited: boolean = false;
  private generation: number = 0;
  source: ReaderSearchDataSource = new ReaderSearchDataSource();
  @Trace selected: number = -1;
  firstVisible: number = 0;

  stop(): void { this.generation++; this.searching = false; }

  reset(): void {
    this.selected = -1;
    this.firstVisible = 0;
    this.generation++;
    this.searching = false;
    this.searched = false;
    this.completed = 0;
    this.failed = 0;
    this.count = 0;
    this.limited = false;
    this.source.update([]);
  }

  async search(book: Book | null, read: (index: number) => Promise<string>): Promise<void> {
    this.reset();
    if (!this.query.trim() || book === null) return;
    const generation = this.generation;
    this.searching = true;
    this.searched = true;
    await ReaderFullTextSearch.search(this.query, book.chapters.length, read,
      (): boolean => generation !== this.generation,
      (progress: ReaderSearchProgress): void => {
        if (generation !== this.generation) return;
        this.completed = progress.completed;
        this.failed = progress.failed;
        this.limited = progress.limited;
        if (this.count !== progress.matches.length) {
          this.count = progress.matches.length;
          this.source.update(progress.matches);
        }
      }, book.id.startsWith('import_') ? 4 : 1);
    if (generation === this.generation) this.searching = false;
  }
}

@ComponentV2
export struct ReaderFullTextSearchPanel {
  @Param book: Book | null = null;
  @Event read: (index: number) => Promise<string> = async (): Promise<string> => '';
  @Require @Param session: ReaderSearchSession;
  @Param editQuery: boolean = false;
  @Event onSelect: (index: number) => void = (): void => {};
  aboutToDisappear(): void {
    if (this.session.selected < 0) this.session.stop();
  }

  build() {
    Column({ space: 12 }) {
      Search({ value: this.session.query, placeholder: $r('app.string.reader_fulltext_placeholder') })
        .defaultFocus(this.editQuery)
        .maxLength(128)
        .searchButton($r('app.string.reader_fulltext_search'))
        .onChange((value: string): void => { this.session.query = value; this.session.reset(); })
        .onSubmit((): void => { this.session.search(this.book, this.read); })
        .id('reader-fulltext-query')
      if (!this.session.searched) {
        Text($r('app.string.reader_fulltext_hint')).fontSize(13).fontColor($r('sys.color.font_secondary'))
      } else {
        Row({ space: 8 }) {
          if (this.session.searching) { InfinityLoadingIndicator({ indicatorSize: 20 }) }
          Text($r('app.string.reader_fulltext_progress', this.session.completed, this.book?.chapters.length ?? 0, this.session.count))
            .fontSize(13).fontColor($r('sys.color.font_secondary')).layoutWeight(1)
          if (this.session.searching) {
            Button($r('app.string.reader_fulltext_stop')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
              .onClick((): void => { this.session.stop(); })
          }
        }.width('100%')
        if (this.session.failed > 0) {
          Text($r('app.string.reader_fulltext_failed', this.session.failed)).fontSize(13).fontColor(AppColor.Brand)
        }
        if (this.session.limited) {
          Text($r('app.string.reader_fulltext_limit', ReaderFullTextSearch.MAX_RESULTS)).fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
        }
        if (!this.session.searching && this.session.count === 0) {
          Text($r('app.string.reader_fulltext_empty')).fontColor($r('sys.color.font_secondary'))
        }
      }
      List({ space: 8, initialIndex: this.session.firstVisible }) {
        LazyForEach(this.session.source, (match: ReaderSearchMatch, index: number) => {
          ListItem() {
            Column({ space: 6 }) {
              Text(this.book?.chapters[match.chapterIndex]?.title ?? '').fontSize(15)
                .fontColor(AppColor.Brand).maxLines(2)
              Text(match.preview).fontSize(14).fontColor($r('sys.color.font_primary'))
                .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.width('100%').padding(12).alignItems(HorizontalAlign.Start)
              .borderRadius(12).backgroundColor($r('sys.color.comp_background_tertiary'))
              .border({ width: this.session.selected === index ? 1 : 0, color: AppColor.Brand, radius: 12 })
              .onClick((): void => { this.onSelect(index); })
          }
        }, (match: ReaderSearchMatch): string => `${this.book?.chapters[match.chapterIndex]?.id}:${match.offset}`)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Auto)
        .onScrollIndex((first: number): void => { this.session.firstVisible = Math.max(0, first); })
    }.width('100%').height('100%').padding({ left: 20, right: 20, bottom: 16 })
  }
}

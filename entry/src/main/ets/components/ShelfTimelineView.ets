import { LengthMetrics } from '@kit.ArkUI';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { ShelfCollectionGroup } from '../model/ShelfCollection';
import { AppAppearance } from '../model/AppAppearance';
import { AppThemeVisual } from '../model/AppThemeVisual';
import { ThemeBundles } from '../theme/ThemeBundles';
import { HomeRecommendationDataSource } from '../utils/HomeRecommendationDataSource';
import { PhysicalBookCover } from './PhysicalBookCover';

@ComponentV2
export struct ShelfTimelineBook {
  @Require @Param book: Book;
  @Param previewVisual: AppThemeVisual | undefined = undefined;
  @Param coverId: string = '';
  @Param coverHidden: boolean = false;
  @Param selected: boolean = false;
  @Param showImage: boolean = true;
  @BuilderParam overlayContent: () => void = this.emptyContent;

  @Builder
  private emptyContent() {}

  private visual(): AppThemeVisual {
    return this.previewVisual ?? ThemeBundles.resolve(AppAppearance.current.themeBundleId).visual;
  }

  build() {
    Column({ space: 0 }) {
      Stack() {
        PhysicalBookCover({ url: this.book.cover, title: this.book.title, author: this.book.author,
          localPlaceholder: this.book.id.startsWith('import_'), imgWidth: 74, showImage: this.showImage,
          overlayContent: (): void => this.overlayContent() })
      }.width(74).aspectRatio(0.7).id(this.coverId)
        .border({ width: this.selected ? 2 : 0, color: this.visual().colors.brand, radius: 1.2 })
        .opacity(this.coverHidden ? 0 : 1)
      Text(this.book.title).fontSize(12).lineHeight(17).height(17).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 7 }).width('100%')
        .fontColor(this.visual().timeline.bookTitleColor ?? this.visual().colors.textPrimary)
      Text(this.book.author || this.book.narrator).fontSize(10).lineHeight(14).height(14).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 2 }).width('100%')
        .fontColor(this.visual().timeline.authorColor ?? this.visual().colors.textTertiary)
    }.width(74).alignItems(HorizontalAlign.Start).draggable(false)
  }
}

@ComponentV2
export struct ShelfTimelineGroup {
  @Param group: ShelfCollectionGroup = new ShelfCollectionGroup('', 0);
  @Param previewVisual: AppThemeVisual | undefined = undefined;
  @Event onGroup: (group: string) => void = () => {};
  @Event onShelfTouch: (active: boolean) => void = () => {};
  @BuilderParam bookContent: (book: Book) => void = this.defaultBook;
  @Local booksWidth: number = 320;
  private books: HomeRecommendationDataSource<Book> = new HomeRecommendationDataSource<Book>();

  aboutToAppear(): void { this.updateBooks(); }

  @Monitor('group')
  private updateBooks(): void { this.books.setItems(this.group.books); }

  private visual(): AppThemeVisual {
    return this.previewVisual ?? ThemeBundles.resolve(AppAppearance.current.themeBundleId).visual;
  }

  @Computed
  private get edgeFraction(): number { return 18 / this.booksWidth; }

  private nodeColor(): ResourceColor {
    return this.visual().timeline.nodeColor ?? this.visual().colors.brand;
  }

  @Builder
  private defaultBook(book: Book) {
    ShelfTimelineBook({ book: book, previewVisual: this.previewVisual })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row().width(1).height('100%').margin({ left: 5 })
        .backgroundColor(this.visual().timeline.lineColor ?? this.visual().colors.divider)
        .hitTestBehavior(HitTestMode.None)
      Column({ space: 0 }) {
        Row({ space: 8 }) {
          Text(this.group.id === '' ? $r('app.string.shelf_group_all') :
            this.group.id === BookPresentation.UNGROUPED ? $r('app.string.shelf_group_none') : this.group.id)
            .fontSize(16).fontWeight(FontWeight.Medium).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            .fontColor(this.visual().timeline.titleColor ?? this.visual().colors.textPrimary)
          Text($r('app.string.collection_book_count', this.group.books.length)).fontSize(12)
            .fontColor(this.visual().timeline.countColor ?? this.visual().colors.textTertiary).flexShrink(0)
          Blank()
          Text($r('app.string.shelf_timeline_all')).fontSize(12)
            .fontColor(this.visual().timeline.moreColor ?? this.visual().colors.textTertiary).flexShrink(0)
        }.width('100%').height(30).margin({ bottom: 6 })
          .onClick((): void => this.onGroup(this.group.id))
          .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
        if (this.group.books.length > 0) {
          Stack() {
            List({ space: 12 }) {
              LazyForEach(this.books, (book: Book) => {
                ListItem() { this.bookContent(book) }.width(74).height(147)
              }, (book: Book): string => book.id)
            }.width('100%').height(151).listDirection(Axis.Horizontal).alignListItem(ListItemAlign.Start)
              .contentStartOffset(18).contentEndOffset(18)
              .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
              .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(18) })
              .onTouch((event: TouchEvent): void => {
                if (event.type === TouchType.Down) this.onShelfTouch(true);
                else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.onShelfTouch(false);
              })
          }.width('100%').height(151).clip(true)
            .linearGradientBlur(4, {
              fractionStops: [[1, 0], [0.35, this.edgeFraction * 0.4], [0, this.edgeFraction],
                [0, 1 - this.edgeFraction], [0.35, 1 - this.edgeFraction * 0.4], [1, 1]],
              direction: GradientDirection.Right
            })
            .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
              if (typeof size.width === 'number') this.booksWidth = size.width;
            })
        } else {
          Text($r('app.string.collection_empty_folder_hint')).fontSize(12).height(48).width('100%')
            .fontColor(this.visual().timeline.authorColor ?? this.visual().colors.textTertiary)
        }
      }.width('100%').padding({ left: 22, bottom: 24 }).alignItems(HorizontalAlign.Start)
      Row().width(11).height(11).borderRadius(5.5).backgroundColor(this.nodeColor()).margin({ top: 9 })
        .hitTestBehavior(HitTestMode.None)
    }.width('100%').height(this.group.books.length > 0 ? 211 : 108)
  }
}

@ComponentV2
export struct ShelfTimelineView {
  @Param groups: ShelfCollectionGroup[] = [];
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param scroller: Scroller = new Scroller();
  @Event onGroup: (group: string) => void = () => {};
  @Event onShelfTouch: (active: boolean) => void = () => {};
  @Event onContentScroll: (offset: number, state: ScrollState) => void = () => {};
  @Event onScrollStopped: () => void = () => {};
  @BuilderParam bookContent: (book: Book) => void = this.defaultBook;
  private data: HomeRecommendationDataSource<ShelfCollectionGroup> = new HomeRecommendationDataSource<ShelfCollectionGroup>();

  aboutToAppear(): void { this.updateGroups(); }
  aboutToDisappear(): void { this.onShelfTouch(false); }

  @Monitor('groups')
  private updateGroups(): void { this.data.setItems(this.groups); }

  private visual(): AppThemeVisual { return ThemeBundles.resolve(AppAppearance.current.themeBundleId).visual; }

  @Computed
  get bookCount(): number {
    return this.groups.reduce((count: number, group: ShelfCollectionGroup): number => count + group.books.length, 0);
  }

  @Builder
  private defaultBook(book: Book) { ShelfTimelineBook({ book: book }) }

  @Builder
  private header() {
    Column() {
      Text($r('app.string.shelf_timeline_summary', this.groups.length, this.bookCount)).fontSize(12)
        .fontColor(this.visual().timeline.summaryColor ?? this.visual().colors.textTertiary)
        .width('100%').padding({ top: 6, bottom: 14 })
    }.width('100%').padding({ top: this.topInset })
  }

  build() {
    List({ scroller: this.scroller }) {
      ListItemGroup({ header: this.header() }) {
        LazyForEach(this.data, (group: ShelfCollectionGroup) => {
          ListItem() {
            ShelfTimelineGroup({ group: group, onGroup: this.onGroup,
              onShelfTouch: this.onShelfTouch, bookContent: (book: Book): void => this.bookContent(book) })
          }
        }, (group: ShelfCollectionGroup): string => JSON.stringify([group.id, group.tint,
          group.books.map((book: Book): string[] =>
            [book.id, book.title, book.author, book.narrator, book.cover, book.contentType ?? 'audio'])]))
      }
    }.width('100%').height('100%').padding({ left: 20, right: 20 })
      .contentEndOffset(this.bottomInset).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .onDidScroll((offset: number, state: ScrollState): void => this.onContentScroll(offset, state))
      .onScrollStop((): void => this.onScrollStopped())
      .id('shelf-timeline-view')
  }
}

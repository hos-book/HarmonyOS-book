import { Book } from '../model/Book';
import { ListDataSource } from '../utils/ListDataSource';
import { ShelfStyle } from '../service/OpenPluginService';

@ComponentV2
export struct PluginShelfStrip {
  @Require @Param books: Book[];
  @Require @Param design: ShelfStyle;
  @BuilderParam card: (book: Book) => void = this.empty;
  private source: ListDataSource<Book> = new ListDataSource<Book>();

  aboutToAppear(): void { this.sync(); }

  @Monitor('books')
  private sync(): void { this.source.setItems(this.books); }

  @Builder
  private empty(book: Book) {}

  build() {
    List({ space: this.design.gap }) {
      LazyForEach(this.source, (book: Book) => {
        ListItem() { this.card(book) }.width(this.design.width)
      }, (book: Book): string => book.id)
    }.listDirection(Axis.Horizontal).width('100%')
      .height(this.design.width / this.design.ratio + this.design.fields.length * 22 + 44)
      .scrollBar(BarState.Off).edgeEffect(this.design.spring ? EdgeEffect.Spring : EdgeEffect.None)
  }
}

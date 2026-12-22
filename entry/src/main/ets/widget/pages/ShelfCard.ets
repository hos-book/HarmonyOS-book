import { ShelfCardBook } from '../ShelfCardBook';

let shelfCardStorage = new LocalStorage();

// 与播放卡片共用 API 20 起可用的卡片数据绑定方式。
@Entry(shelfCardStorage)
@Component
struct ShelfCard {
  @LocalStorageProp('books') books: ShelfCardBook[] = [];

  private openBook(book: ShelfCardBook): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { from: 'widget', target: book.target, bookId: book.id }
    });
  }

  @Builder
  private cover(book: ShelfCardBook) {
    Stack({ alignContent: Alignment.Start }) {
      if (book.cover.length > 0) {
        Image(book.cover)
          .width('100%').height('100%')
          .objectFit(ImageFit.Cover)
          .syncLoad(true)
      } else {
        Column({ space: 5 }) {
          Row().width(12).height(2).backgroundColor('#242327')
          Text(book.title)
            .fontSize(10).fontWeight(FontWeight.Bold).fontColor('#1C1B1E')
            .maxLines(5).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 7, top: 8, right: 4 })
        .width('100%').height('100%').backgroundColor('#C4C2BE')
      }
      Row()
        .width(5).height('100%')
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#55000000', 0], ['#18FFFFFF', 0.32], ['#35000000', 0.62],
            ['#50FFFFFF', 0.76], ['#00FFFFFF', 1]]
        })
    }
    .width('97%').height('100%').borderRadius(2.4).clip(true)
  }

  @Builder
  private slot(index: number) {
    Stack({ alignContent: Alignment.Bottom }) {
      if (index < this.books.length) {
        Row()
          .width('84%').height(2).borderRadius(1)
          .backgroundColor('#000000')
          .shadow({ radius: 3, color: '#CC000000', offsetY: 1 })
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%').height('98%').borderRadius(2)
            .linearGradient({
              direction: GradientDirection.Right,
              colors: [['#938F8C', 0.96], ['#DBD8D2', 0.98], ['#ADA9A4', 1]]
            })
          this.cover(this.books[index])
        }
        .width('81%').height('98%')
        .margin({ bottom: 1.5 })
        .onClick(() => this.openBook(this.books[index]))
      }
    }
    .width('25%').height('100%')
  }

  @Builder
  private bookRow(start: number) {
    Row() {
      this.slot(start)
      this.slot(start + 1)
      this.slot(start + 2)
      this.slot(start + 3)
    }
    .width('100%').layoutWeight(1)
    .padding({ left: 4, right: 4, top: 8 })
  }

  @Builder
  private plank() {
    Column() {
      Row().width('100%').height(0.8).backgroundColor('#646468')
      Row()
        .width('100%').height(5.5)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#343438', 0], ['#252529', 0.4], ['#17171B', 1]]
        })
      Row().width('100%').height(0.6).backgroundColor('#444448')
      Row().width('100%').height(2).backgroundColor('#000000')
    }
    .width('100%')
  }

  build() {
    Column() {
      Column() {
        this.bookRow(0)
        this.plank()
        this.bookRow(4)
        this.plank()
        this.bookRow(8)
      }
      .width('100%').height('100%').padding({ bottom: 6 })
      .backgroundColor('#050506').borderRadius(15).clip(true)
    }
    .width('100%').height('100%').padding(8)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [['#343437', 0], ['#222225', 0.52], ['#19191C', 1]]
    })
  }
}

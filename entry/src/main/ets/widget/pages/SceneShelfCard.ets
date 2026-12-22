import { ShelfCardBook } from '../ShelfCardBook';

let sceneShelfStorage = new LocalStorage();

// 桌面透明卡片沿用 API 20 的绑定方式。
@Entry(sceneShelfStorage)
@Component
struct SceneShelfCard {
  @LocalStorageProp('books') books: ShelfCardBook[] = [];
  @LocalStorageProp('pageLeft') pageLeft: string = '';
  @LocalStorageProp('pageRight') pageRight: string = '';
  @LocalStorageProp('chapterTitle') chapterTitle: string = '';

  private openBook(book: ShelfCardBook): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { from: 'widget', target: book.target, bookId: book.id }
    });
  }

  private openShelf(): void {
    postCardAction(this, {
      action: 'router', abilityName: 'EntryAbility',
      params: { from: 'widget', target: 'home' }
    });
  }

  @Builder
  private cover(book: ShelfCardBook) {
    Stack({ alignContent: Alignment.Start }) {
      if (book.cover.length > 0) {
        Image(book.cover).width('100%').height('100%')
          .objectFit(ImageFit.Cover).syncLoad(true)
      } else {
        Column({ space: 6 }) {
          Row().width(14).height(1).backgroundColor($r('app.color.scene_shelf_ink'))
          Text(book.title).fontSize(10).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.scene_shelf_ink')).maxLines(5)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%').height('100%').padding(8)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor($r('app.color.scene_shelf_cover'))
      }
      Row().width(5).height('100%')
        .linearGradient({ direction: GradientDirection.Right,
          colors: [['#50000000', 0], ['#28FFFFFF', 0.5], ['#00000000', 1]] })
    }
    .width('100%').height('100%').borderRadius(1.5).clip(true)
  }

  @Builder
  private closedBook(index: number) {
    if (this.books.length > index) {
      Stack({ alignContent: Alignment.Start }) {
        Row().width('100%').height('98%')
          .backgroundColor($r('app.color.scene_shelf_paper_shade'))
          .borderRadius(2)
        Row() { this.cover(this.books[index]) }
          .width('96%').height('100%')
      }
      .width('100%').height('100%')
      .shadow({ radius: 3, color: $r('app.color.scene_shelf_shadow'), offsetX: 1, offsetY: 2 })
      .onClick(() => this.openBook(this.books[index]))
    }
  }

  @Builder
  private paper(left: boolean) {
    Column({ space: 5 }) {
      Text(left ? this.books[0].title : this.chapterTitle)
        .width('100%').fontSize(7).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.scene_shelf_ink')).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row().width('100%').height(0.5).backgroundColor($r('app.color.scene_shelf_paper_shade'))
      Stack({ alignContent: Alignment.TopStart }) {
        Text(left ? this.pageLeft : this.pageRight)
          .width('100%').height('100%').fontSize(7).lineHeight(10)
          .fontColor($r('app.color.scene_shelf_ink')).maxLines(10)
          .textOverflow({ overflow: TextOverflow.Clip })
      }
      .width('100%').layoutWeight(1).clip(true)
      if (this.pageLeft.length === 0 && left) {
        Text($r('app.string.scene_shelf_card_read')).fontSize(7)
          .fontColor($r('app.color.scene_shelf_muted')).maxLines(1)
      }
    }
    .width('50%').height('100%')
    .padding({ left: 9, right: 9, top: 9, bottom: 8 })
    .clip(true)
    .linearGradient({ direction: GradientDirection.Right,
      colors: left ? [[$r('app.color.scene_shelf_paper_shade'), 0],
        [$r('app.color.scene_shelf_paper'), 0.12], [$r('app.color.scene_shelf_paper'), 0.84],
        [$r('app.color.scene_shelf_paper_shade'), 1]] :
        [[$r('app.color.scene_shelf_paper_shade'), 0], [$r('app.color.scene_shelf_paper'), 0.16],
        [$r('app.color.scene_shelf_paper'), 0.88], [$r('app.color.scene_shelf_paper_shade'), 1]] })
  }

  @Builder
  private openPages() {
    Stack() {
      Row() {
        this.paper(true)
        this.paper(false)
      }
      .width('100%').height('100%').borderRadius(1)
      .border({ width: { left: 2, right: 2, top: 1, bottom: 3 },
        color: $r('app.color.scene_shelf_binding') })
      Row().width(1).height('97%').backgroundColor('#38000000')
    }
    .width('100%').height('100%')
    .shadow({ radius: 4, color: $r('app.color.scene_shelf_shadow'), offsetY: 3 })
    .onClick(() => this.openBook(this.books[0]))
  }

  @Builder
  private record() {
    Stack() {
      Stack() {
        Stack().width('91%').height('91%').borderRadius(1000).border({ width: 0.7, color: '#383B3C' })
        Stack().width('81%').height('81%').borderRadius(1000).border({ width: 0.7, color: '#303435' })
        Stack().width('70%').height('70%').borderRadius(1000).border({ width: 0.7, color: '#3C4041' })
        Stack().width('59%').height('59%').borderRadius(1000).border({ width: 0.7, color: '#303435' })
        Stack() { this.cover(this.books[0]) }
          .width('35%').height('35%').borderRadius(1000).clip(true)
        Stack().width(5).height(5).borderRadius(3).backgroundColor($r('app.color.scene_shelf_paper_shade'))
      }
      .height('96%').aspectRatio(1).position({ x: '36%', y: '2%' })
      .backgroundColor('#16191A').borderRadius(1000).clip(true)
      .shadow({ radius: 3, color: $r('app.color.scene_shelf_shadow'), offsetY: 2 })
      Stack() { this.cover(this.books[0]) }
        .height('100%').aspectRatio(1).position({ x: 0, y: 0 })
        .shadow({ radius: 4, color: $r('app.color.scene_shelf_shadow'), offsetX: 2, offsetY: 3 })
    }
    .height('100%').aspectRatio(1.5)
    .onClick(() => this.openBook(this.books[0]))
  }

  @Builder
  private plank() {
    Row().width('96%').height('5%').position({ x: '2%', y: '83%' })
      .linearGradient({ direction: GradientDirection.Bottom,
        colors: [[$r('app.color.scene_shelf_plank_top'), 0],
          [$r('app.color.scene_shelf_plank_front'), 0.65],
          [$r('app.color.scene_shelf_plank_bottom'), 1]] })
      .borderRadius(2)
      .shadow({ radius: 2, color: $r('app.color.scene_shelf_shadow'), offsetY: 1 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.plank()
      if (this.books.length > 0) {
        if (this.books[0].target === 'comicReader') {
          Stack() { this.closedBook(3) }
            .width('18%').height('54%').position({ x: '76%', y: '29%' })
          Stack() { this.closedBook(2) }
            .width('20%').height('60%').position({ x: '54%', y: '23%' })
          Stack() { this.closedBook(1) }
            .width('22%').height('65%').position({ x: '30%', y: '18%' })
          Stack() { this.closedBook(0) }
            .width('24%').height('73%').position({ x: '4%', y: '10%' })
        } else {
          Stack() { this.closedBook(3) }
            .width('16%').height('54%').position({ x: '79%', y: '29%' })
          Stack() { this.closedBook(2) }
            .width('17%').height('60%').position({ x: '67%', y: '23%' })
          Stack() { this.closedBook(1) }
            .width('18%').height('65%').position({ x: '54%', y: '18%' })
          if (this.books[0].target === 'reader') {
            Stack() { this.openPages() }
              .width('54%').height('73%').position({ x: '6%', y: '10%' })
          } else {
            Stack({ alignContent: Alignment.BottomStart }) { this.record() }
              .width('50%').height('66%').position({ x: '5%', y: '17%' })
          }
        }
      } else {
        Column({ space: 8 }) {
          Text($r('app.string.scene_shelf_card_label')).fontSize(17).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.scene_shelf_ink'))
          Text($r('app.string.scene_shelf_card_empty')).fontSize(11)
            .fontColor($r('app.color.scene_shelf_muted'))
        }
        .width('82%').height('57%').position({ x: '9%', y: '24%' })
        .justifyContent(FlexAlign.Center).backgroundColor($r('app.color.scene_shelf_paper'))
        .borderRadius(2)
        .onClick(() => this.openShelf())
      }
    }
    .width('100%').height('100%').backgroundColor(Color.Transparent)
  }
}

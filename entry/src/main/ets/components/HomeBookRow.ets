import { SearchResult } from '../model/BookSource';
import { BookRatingBadge } from './BookRatingBadge';
import { HomeBookMapper } from '../utils/HomeBookMapper';
import { SearchCache } from '../utils/SearchCache';
import { AppColor, AppSpace, AppFont } from '../theme/Theme';
import { PhysicalBookCover, PHYSICAL_BOOK_COVER_RATIO, PHYSICAL_BOOK_COVER_RADIUS } from './PhysicalBookCover';
import { OneShotCoverState, OneShotTransitionCoordinator, OneShotTransitionIds } from '../utils/OneShotTransition';

export const FEATURED_ROW_HEIGHT: number = 84;
export const FEATURED_COVER_HEIGHT: number = 72;
export const FEATURED_COVER_WIDTH: number = FEATURED_COVER_HEIGHT * PHYSICAL_BOOK_COVER_RATIO;

/** 每个行组件独立持有封面节点，重复书籍也只从实际点击的这一行转场。 */
@ComponentV2
export struct HomeBookRow {
  @Param result: SearchResult = {
    name: '', author: '', coverUrl: '', bookUrl: '', intro: '', kind: '',
    lastChapter: '', sourceName: '', sourceUrl: ''
  };
  @Param featured: boolean = false;
  @Param detailed: boolean = false;
  @Param showDivider: boolean = false;
  @Param favorite: boolean = false;
  @Param savingFavorite: boolean = false;
  @Event onOpen: (result: SearchResult, nodeId: string, radius: number) => void = () => {};
  @Event onFavorite: (result: SearchResult) => void = () => {};
  @Local coverState: OneShotCoverState = OneShotTransitionCoordinator.getInstance().coverState;
  private nodeId: string = OneShotTransitionIds.nextSourceId('home-row');

  private coverWidth(): number {
    return this.coverHeight() * PHYSICAL_BOOK_COVER_RATIO;
  }

  private coverHeight(): number {
    return this.featured ? FEATURED_COVER_HEIGHT : 96;
  }

  build() {
    if (this.featured) {
      this.buildFeaturedRow(this.result, this.showDivider)
    } else {
      this.buildListRow(this.result)
    }
  }

  @Builder
  ratingBadge(result: SearchResult) {
    BookRatingBadge({ rating: SearchCache.ratings.display(HomeBookMapper.id(result), result.rating, result.kind),
      coverWidth: this.coverWidth() })
  }

  @Builder
  buildFeaturedRow(r: SearchResult, showDivider: boolean) {
    Column() {
      Row({ space: AppSpace.Sm }) {
        Stack() {
          PhysicalBookCover({ url: r.coverUrl, title: r.name, author: r.author,
            imgWidth: this.coverWidth(), highPriority: true })
        }
        .width(this.coverWidth()).height(this.coverHeight())
        .overlay(this.ratingBadge(r), { align: Alignment.BottomEnd })
        .id(this.nodeId)
        .opacity(this.coverState.hiddenSourceId === this.nodeId ? 0 : 1)

        Column({ space: AppSpace.Xxs }) {
          Text(r.name)
            .fontSize(AppFont.BodyL)
            .fontColor($r('sys.color.font_primary'))
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (r.author) {
            Text(r.author)
              .fontSize(AppFont.Caption)
              .fontColor($r('sys.color.font_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.favorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
            .fontSize(22)
            .fontColor([this.favorite ? AppColor.Brand : $r('sys.color.font_secondary')])
        }
        .width(40)
        .height(40)
        .backgroundColor(Color.Transparent)
        .enabled(!this.savingFavorite)
        .accessibilityText(this.favorite ?
          $r('app.string.home_favorite_remove') : $r('app.string.home_favorite_add'))
        .onClick(() => {
          this.onFavorite(r);
        })
      }
      .width('100%')
      .height(FEATURED_ROW_HEIGHT - 1)
      .alignItems(VerticalAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
      .onClick(() => {
        this.onOpen(r, this.nodeId, PHYSICAL_BOOK_COVER_RADIUS);
      })

      if (showDivider) {
        Divider()
          .color(AppColor.Divider)
          .margin({ left: this.coverWidth() + AppSpace.Sm })
      }
    }
    .width('100%')
    .height(FEATURED_ROW_HEIGHT)
  }

  @Builder
  buildListRow(r: SearchResult) {
    Row({ space: AppSpace.Md }) {
      Stack() {
        PhysicalBookCover({ url: r.coverUrl, title: r.name, author: r.author,
          imgWidth: this.coverWidth(), highPriority: true })
      }
      .width(this.coverWidth()).height(this.coverHeight())
      .overlay(this.ratingBadge(r), { align: Alignment.BottomEnd })
      .id(this.nodeId)
      .opacity(this.coverState.hiddenSourceId === this.nodeId ? 0 : 1)

      Column({ space: 4 }) {
        Text(r.name)
          .fontSize(AppFont.Body)
          .fontColor($r('sys.color.font_primary'))
          .fontWeight(FontWeight.Medium)
          .maxLines(this.detailed ? 2 : 1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (r.author || this.detailed) {
          Text(r.author || $r('app.string.home_book_author_unknown'))
            .fontSize(AppFont.Caption)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (r.intro || this.detailed) {
          Text(r.intro || $r('app.string.home_book_intro_empty'))
            .fontSize(AppFont.Caption)
            .fontColor($r('sys.color.font_tertiary'))
            .maxLines(this.detailed ? 3 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .padding({ top: AppSpace.Xs, bottom: AppSpace.Xs })
    .onClick(() => {
      this.onOpen(r, this.nodeId, PHYSICAL_BOOK_COVER_RADIUS);
    })
  }

}

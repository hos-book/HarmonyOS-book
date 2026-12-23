import { ReaderParagraphComment } from '../model/ReaderComment';
import { ReaderPalette } from '../model/ReaderTheme';
import { ReaderActionHot } from '../service/rulesource/light/upstream/core/book/ReaderActionMarker';
import { ReaderCommentLayout } from '../service/text/ReaderCommentLayout';
import { ReaderHotCommentRow } from './ReaderHotCommentRow';

export function discussionHeight(comment?: ReaderParagraphComment): number {
  if (!comment) return 0;
  const count = comment.hots?.length ?? 0;
  return count > 0 ? 60 + count * ReaderCommentLayout.HOT_ROW_HEIGHT : (comment.preview ? 80 : 60);
}

@ComponentV2
export struct ReaderChapterDiscussion {
  @Require @Param comment: ReaderParagraphComment | undefined;
  @Param palette: ReaderPalette = new ReaderPalette();
  @Event onOpen: () => void = (): void => {};

  build() {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Image($r('app.media.reader_comment')).width(17).height(17).fillColor(this.palette.accent)
        Text($r('app.string.jtp_chapter')).fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primary).maxLines(1)
        Text(this.comment?.chapterCount ?? '').fontSize(13).fontColor(this.palette.accent)
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text($r('app.string.reader_comment_all')).fontSize(13).fontColor(this.palette.secondary).maxLines(1)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.palette.secondary])
      }.width('100%')
      if ((this.comment?.hots?.length ?? 0) > 0) {
        Column() {
          ForEach(this.comment?.hots ?? [], (hot: ReaderActionHot) => {
            ReaderHotCommentRow({ hotText: hot.text, user: hot.user, likes: hot.likes,
              emojis: this.comment?.emojis ?? {}, palette: this.palette })
          }, (hot: ReaderActionHot): string => `${hot.user}:${hot.text}:${hot.likes}`)
        }.width('100%')
      } else if (this.comment?.preview) {
        Text(this.comment?.preview ?? '').width('100%').fontSize(14).fontColor(this.palette.secondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%').height(discussionHeight(this.comment) - 12).margin({ top: 12 })
    .justifyContent(FlexAlign.Center).padding({ left: 14, right: 14 })
    .backgroundColor(ReaderPalette.withAlpha(this.palette.accent, 0x12)).borderRadius(14)
    .onTouch((event: TouchEvent): void => { event.stopPropagation(); })
    .onClick((): void => this.onOpen())
  }
}

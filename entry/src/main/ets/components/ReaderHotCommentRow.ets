import { ReaderPalette } from '../model/ReaderTheme';
import { ReaderCommentLayout } from '../service/text/ReaderCommentLayout';

class HotCommentSpan {
  offset: number;
  text: string;
  imageUrl: string;
  constructor(offset: number, text: string, imageUrl: string = '') {
    this.offset = offset;
    this.text = text;
    this.imageUrl = imageUrl;
  }
}

@ComponentV2
export struct ReaderHotCommentRow {
  @Param hotText: string = '';
  @Param user: string = '';
  @Param likes: string = '';
  @Param emojis: Record<string, string> = {};
  @Param palette: ReaderPalette = new ReaderPalette();

  @Computed
  get spans(): HotCommentSpan[] {
    const tokens = Object.keys(this.emojis);
    const spans: HotCommentSpan[] = [];
    let cursor = 0;
    while (cursor < this.hotText.length) {
      let start = this.hotText.length;
      let selected = '';
      for (const token of tokens) {
        const position = this.hotText.indexOf(token, cursor);
        if (position >= 0 && (position < start || (position === start && token.length > selected.length))) {
          start = position;
          selected = token;
        }
      }
      if (start > cursor) spans.push(new HotCommentSpan(cursor, this.hotText.substring(cursor, start)));
      if (selected) spans.push(new HotCommentSpan(start, selected, this.emojis[selected]));
      cursor = start + selected.length;
    }
    return spans;
  }

  build() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(this.user || $r('app.string.reader_comment_hot')).fontSize(11).fontColor(this.palette.accent)
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.likes) {
          Text($r('app.string.reader_comment_likes', this.likes)).fontSize(11).fontColor(this.palette.secondary)
            .maxLines(1)
        }
      }.width('100%').height(16)
      Text() {
        ForEach(this.spans, (part: HotCommentSpan) => {
          if (part.imageUrl) {
            ImageSpan(part.imageUrl).width(15).height(15).objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
          } else {
            Span(part.text)
          }
        }, (part: HotCommentSpan): string => `${part.offset}:${part.text}:${part.imageUrl}`)
      }.width('100%').fontSize(13).lineHeight(17).fontColor(this.palette.secondary)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText(this.hotText)
    }.width('100%').height(ReaderCommentLayout.HOT_ROW_HEIGHT)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 }).alignItems(HorizontalAlign.Start)
  }
}

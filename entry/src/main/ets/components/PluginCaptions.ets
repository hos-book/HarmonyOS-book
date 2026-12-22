import { CaptionCue } from '../model/PluginMedia';

@ComponentV2
export struct PluginCaptions {
  @Param cues: CaptionCue[] = [];
  @Param elapsedMs: number = 0;
  @Param lyrics: boolean = false;

  @Computed
  get current(): number {
    let start = 0;
    let end = this.cues.length;
    while (start < end) {
      const middle = (start + end) >>> 1;
      if (this.cues[middle].start <= this.elapsedMs) start = middle + 1;
      else end = middle;
    }
    return start - 1;
  }

  build() {
    Column({ space: 14 }) {
      if (this.lyrics && this.current > 0) {
        Text(this.cues[this.current - 1].text).fontColor('#AAFFFFFF').textAlign(TextAlign.Center).maxLines(2)
      }
      if (this.current >= 0 && (!this.cues[this.current].end || this.elapsedMs < this.cues[this.current].end)) {
        Text(this.cues[this.current].text).fontColor(Color.White).fontSize(this.lyrics ? 22 : 16)
          .textAlign(TextAlign.Center).fontWeight(FontWeight.Bold)
          .backgroundColor(this.lyrics ? Color.Transparent : '#99000000').padding(4)
      }
      if (this.lyrics && this.current + 1 < this.cues.length) {
        Text(this.cues[this.current + 1].text).fontColor('#AAFFFFFF').textAlign(TextAlign.Center).maxLines(2)
      }
    }.width('100%').justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None)
  }
}

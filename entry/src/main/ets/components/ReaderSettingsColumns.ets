import { AppColor, AppFont, AppCurve } from '../theme/Theme';

const SETTINGS_BOTTOM_SPACE: number = 12;

/** 以标题栏和完整分类列表的实测高度确定弹框高度。 */
@ObservedV2
export class ReaderSettingsSize {
  @Trace titleHeight: number = 0;
  @Trace menuHeight: number = 0;

  preferredHeight(viewportHeight: number): number {
    return this.titleHeight > 0 && this.menuHeight > 0 ?
      this.titleHeight + this.menuHeight + SETTINGS_BOTTOM_SPACE : viewportHeight;
  }
}

/** 悬浮弹框内的分类导航与独立内容区。 */
@ComponentV2
export struct ReaderSettingsColumns {
  @Require @Param panelSize: ReaderSettingsSize;
  @Require @Param labels: Resource[];
  @Require @Param selected: number;
  @Event onSelect: (index: number) => void = () => {};
  @BuilderParam content: () => void = this.emptyContent;
  private detailScroller: Scroller = new Scroller();

  @Builder
  emptyContent(): void {}

  @Monitor('selected')
  resetDetailPosition(): void {
    this.detailScroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  build() {
    Row({ space: 10 }) {
      Scroll() {
        Column({ space: 4 }) {
          ForEach(this.labels, (label: Resource, index: number) => {
            Button({ type: ButtonType.Normal, stateEffect: false }) {
              Stack() {
                if (this.selected === index) {
                  Row().width('100%').height('100%').borderRadius(14)
                    .backgroundColor(AppColor.BrandSoft)
                    .geometryTransition(`reader-category-${this.labels[0].id}`)
                    .hitTestBehavior(HitTestMode.None)
                }
                Text(label).fontSize(AppFont.Body).minFontSize(11).maxFontSize(AppFont.Body).maxLines(1)
                  .fontWeight(this.selected === index ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.selected === index ? AppColor.Brand : $r('sys.color.font_secondary'))
              }.width('100%').height(44)
            }
            .width('100%').height(44).borderRadius(14).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText(label).accessibilitySelected(this.selected === index)
            .onClick((): void => {
              this.getUIContext().animateTo({ curve: AppCurve.Spring }, (): void => this.onSelect(index));
            })
          }, (label: Resource): string => label.id.toString())
        }.width('100%').padding(4)
          .onAreaChange((_old, area) => { this.panelSize.menuHeight = Number(area.height); })
      }
      .width(68).constraintSize({ maxHeight: '100%' }).scrollBar(BarState.Off)
      .backgroundColor(AppColor.GlassSheetControlTint).borderRadius(18).clip(true)

      Scroll(this.detailScroller) {
        Column() {
          this.content()
        }.width('100%').padding({ bottom: 10 })
      }
      .layoutWeight(1).height('100%').align(Alignment.Top)
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    }
    .width('100%').height('100%').alignItems(VerticalAlign.Top)
    .padding({ left: 10, right: 12, bottom: SETTINGS_BOTTOM_SPACE })
  }
}

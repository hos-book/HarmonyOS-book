import { curves } from '@kit.ArkUI';
import { AppMaterial, AppTheme, HomeTheme, ShelfFilterSurface } from '../theme/Theme';

const CONTENT_TYPE_SPRING: ICurve = curves.springMotion(0.34, 0.68);

@ComponentV2
export struct ContentTypeSpringTabs {
  @Require @Param labels: Resource[];
  @Param selectedIndex: number = 0;
  @Param controlWidth: Length = '100%';
  @Param controlHeight: number = 40;
  @Param labelSize: number = 13;
  @Param shelfMaterial: boolean = false;
  @Param interactive: boolean = true;
  @Event onSelect: (index: number) => void = () => {};
  @Local itemWidth: number = 0;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row().width(this.itemWidth).height(this.controlHeight - 6).borderRadius((this.controlHeight - 6) / 2)
        .backgroundColor(this.shelfMaterial ? $r('app.color.shelf_content_type_tab_selected') :
          $r('app.color.content_type_tab_selected'))
        .border({ width: 1, color: $r('app.color.shelf_filter_selected_border'), radius: (this.controlHeight - 6) / 2 })
        .translate({ x: this.selectedIndex * this.itemWidth })
        .animation({ curve: CONTENT_TYPE_SPRING })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      Row({ space: 0 }) {
        ForEach([0, 1, 2, 3], (index: number) => {
          Button({ type: ButtonType.Capsule }) {
            Text(this.labels[index]).fontSize(this.labelSize)
              .fontWeight(index === this.selectedIndex ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(index === this.selectedIndex ? HomeTheme.Accent : AppTheme.TextSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).height(this.controlHeight - 6).padding({ left: 4, right: 4 })
            .backgroundColor(Color.Transparent)
            .scale({ x: index === this.selectedIndex ? 1.04 : 1, y: index === this.selectedIndex ? 1.04 : 1 })
            .animation({ curve: CONTENT_TYPE_SPRING })
            .stateEffect(false).hoverEffect(HoverEffect.None)
            .accessibilitySelected(index === this.selectedIndex)
            .onClick((): void => this.onSelect(index))
        }, (index: number): string => `content-type-${index}`)
      }.width('100%').height(this.controlHeight - 6)
        .onSizeChange((_previous: SizeOptions, size: SizeOptions): void => {
          this.itemWidth = Number(size.width) / 4;
        })
    }.width(this.controlWidth).height(this.controlHeight).padding(3).flexShrink(0)
      .attributeModifier(this.shelfMaterial ? new ShelfFilterSurface(this.controlHeight / 2) :
        AppMaterial.modifier(AppMaterial.SurfaceClean, Color.Transparent))
      .border({ width: 1, color: $r('app.color.shelf_filter_border'), radius: this.controlHeight / 2 })
      .borderRadius(this.controlHeight / 2).clip(true).enabled(this.interactive)
  }
}

import { AppTheme } from '../theme/Theme';
import { ThemeIconRole, ThemeIcons } from '../theme/ThemeIcons';

/** 保留系统符号回退，让已有按钮的点击区域与无障碍语义保持原位。 */
@ComponentV2
export struct ThemeIconComponent {
  @Param themeBundleId: string = '';
  @Param role: ThemeIconRole = ThemeIconRole.None;
  @Param symbol: Resource = $r('sys.symbol.magnifyingglass');
  @Param iconSize: number = 24;
  @Param tint: ResourceColor = AppTheme.TextPrimary;

  build() {
    Stack() {
      if (ThemeIcons.resolve(this.role, this.themeBundleId) !== undefined) {
        Image(ThemeIcons.resolve(this.role, this.themeBundleId) ?? this.symbol)
          .width(this.iconSize).height(this.iconSize).objectFit(ImageFit.Contain)
          .fillColor(AppTheme.resolve(this.themeBundleId).packaged ? undefined : this.tint)
      } else {
        SymbolGlyph(this.symbol).fontSize(this.iconSize).fontColor([this.tint])
      }
    }.width(this.iconSize).height(this.iconSize)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}

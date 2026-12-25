import { WindowUtils } from '../utils/WindowUtils';
import { AppBackgroundScene } from '../model/AppBackground';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { ThemeBackgroundComponent } from './ThemeBackgroundComponent';

/** “我的”菜单共用的整页转场，每个路由独立保存位移状态。 */
@ComponentV2
export struct ProfileMenuDestination {
  @Param pageBackground: ResourceColor = $r('sys.color.background_primary');
  @Param useThemeBackground: boolean = true;
  @Param centeredRoot: boolean = false;
  @Event onBackRequested: () => boolean = (): boolean => false;
  @Event onPageShown: () => void = (): void => {};
  @Event onPageHidden: () => void = (): void => {};
  @BuilderParam content: () => void = this.emptyContent;
  @Local translateX: string = '0%';

  @Builder
  emptyContent(): void {
  }

  build() {
    NavDestination() {
      Stack() {
        if (this.useThemeBackground && SecondaryPageTheme.active) {
          ThemeBackgroundComponent({ appScene: AppBackgroundScene.Profile })
        }
        this.content()
      }.width('100%').height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor(this.pageBackground)
    .onBackPressed(() => this.onBackRequested())
    .onShown((): void => this.onPageShown())
    .onHidden((): void => this.onPageHidden())
    .translate({ x: this.centeredRoot ? '0%' : this.translateX })
    .customTransition((operation: NavigationOperation, isEnter: boolean): Array<NavDestinationTransition> => {
      if (this.centeredRoot) {
        this.translateX = '0%';
        return [];
      }
      const enteringFromRight = operation !== NavigationOperation.POP && isEnter;
      const exitingToRight = operation === NavigationOperation.POP && !isEnter;
      this.translateX = enteringFromRight ? '100%' : '0%';
      return [{
        duration: WindowUtils.getPageTransitionDuration(),
        curve: Curve.EaseInOut,
        event: () => {
          this.translateX = exitingToRight ? '100%' : '0%';
        }
      }];
    })
  }
}

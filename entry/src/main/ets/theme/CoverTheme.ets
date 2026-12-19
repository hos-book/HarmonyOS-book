import { AppTheme } from './Theme';
import { AppThemeCover, ThemeCoverDecoration } from '../model/AppThemeVisual';

/** 只解析呈现；真实图片地址、缓存和书籍身份由原链路管理。 */
export class CoverTheme {
  static resolve(themeBundleId: string = ''): AppThemeCover {
    return AppTheme.resolve(themeBundleId).visual.cover;
  }
  static decoration(themeBundleId: string = ''): ThemeCoverDecoration {
    return CoverTheme.resolve(themeBundleId).decoration;
  }
  private static illustration(cover: AppThemeCover, title: string, fallback: ResourceStr): ResourceStr {
    if (cover.illustrations.length === 0 || title.length === 0) return fallback;
    const middle: number = Math.floor(title.length / 2);
    return cover.illustrations[title.charCodeAt(middle) % cover.illustrations.length];
  }
  static placeholder(themeBundleId: string = '', title: string = ''): ResourceStr {
    const cover = CoverTheme.resolve(themeBundleId);
    return CoverTheme.illustration(cover, title, cover.placeholder);
  }
  static localPlaceholder(themeBundleId: string = '', title: string = ''): ResourceStr {
    const cover = CoverTheme.resolve(themeBundleId);
    return CoverTheme.illustration(cover, title, cover.localPlaceholder);
  }
  static playerPlaceholder(title: string = ''): ResourceStr {
    const cover = CoverTheme.resolve();
    return CoverTheme.illustration(cover, title, cover.playerPlaceholder);
  }
  static titleColor(local: boolean = false, themeBundleId: string = ''): ResourceColor {
    const cover = CoverTheme.resolve(themeBundleId);
    return local ? cover.localTitle : cover.title;
  }
  static authorColor(themeBundleId: string = ''): ResourceColor {
    return CoverTheme.resolve(themeBundleId).author;
  }
  static authorBackground(themeBundleId: string = ''): ResourceColor {
    return CoverTheme.resolve(themeBundleId).authorBackground;
  }
  static titleBackground(themeBundleId: string = ''): ResourceColor {
    return CoverTheme.resolve(themeBundleId).label;
  }
  static edgeColor(themeBundleId: string = ''): ResourceColor {
    return CoverTheme.resolve(themeBundleId).edge;
  }
}

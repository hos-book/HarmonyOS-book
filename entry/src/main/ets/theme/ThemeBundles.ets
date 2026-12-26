import { AppThemeBundle } from '../model/AppThemeBundle';
import { AppAppearance } from '../model/AppAppearance';
import { ThemeDocument, ThemeDraft } from '../model/ThemeDocument';
import { ThemeDocumentResolver } from './ThemeDocumentResolver';
import { createDefaultTheme } from './bundles/DefaultTheme';
import { createPaperTheme } from './bundles/PaperTheme';
import { createMistTheme } from './bundles/MistTheme';
import { createInkTheme } from './bundles/InkTheme';
import { createJianjianTheme } from './bundles/JianjianTheme';
import { createApricotTheme } from './bundles/ApricotTheme';

/** 新套装只在注册表加入一次；校验、列表、解析共用同一数据源。 */
export class ThemeBundles {
  private static customLight: Map<string, AppThemeBundle> = new Map<string, AppThemeBundle>();
  private static customDark: Map<string, AppThemeBundle> = new Map<string, AppThemeBundle>();
  private static documents: Map<string, ThemeDraft> = new Map<string, ThemeDraft>();
  static readonly DefaultId: string = 'default';
  private static readonly bundles: AppThemeBundle[] = [
    createDefaultTheme(), createPaperTheme(), createMistTheme(), createInkTheme(), createJianjianTheme(),
    createApricotTheme()
  ];

  static list(): AppThemeBundle[] {
    AppAppearance.current.themeRevision;
    return ThemeBundles.bundles.concat(Array.from((AppAppearance.current.darkMode ?
      ThemeBundles.customDark : ThemeBundles.customLight).values()));
  }

  static fresh(id: string): AppThemeBundle {
    const factories: (() => AppThemeBundle)[] = [createDefaultTheme, createPaperTheme, createMistTheme,
      createInkTheme, createJianjianTheme, createApricotTheme];
    return (factories.find((factory: () => AppThemeBundle): boolean => factory().id === id) ?? createDefaultTheme)();
  }

  static register(document: ThemeDocument, directory: string, builtIn: boolean = false): void {
    // 先解析两份明暗主题，解析失败时不污染注册表，便于调用方安全回滚。
    const light = ThemeDocumentResolver.apply(ThemeBundles.fresh(document.baseThemeId), document, directory, false);
    const dark = ThemeDocumentResolver.apply(ThemeBundles.fresh(document.baseThemeId), document, directory, true);
    ThemeBundles.documents.set(document.id, new ThemeDraft(document, directory));
    light.custom = !builtIn;
    dark.custom = !builtIn;
    if (builtIn && document.id === 'winter-fleece') {
      const covers: string[] = ['cloud', 'snow', 'star', 'books', 'cocoa', 'music']
        .map((scene: string): string => 'file://' + directory + '/assets/lamb-' + scene + '.webp');
      light.visual.cover.illustrations = covers;
      dark.visual.cover.illustrations = covers;
    }
    ThemeBundles.customLight.set(document.id, light);
    ThemeBundles.customDark.set(document.id, dark);
    AppAppearance.current.themeRevision++;
  }

  static document(id: string): ThemeDraft | undefined {
    return ThemeBundles.documents.get(id);
  }

  static unregister(id: string): void {
    ThemeBundles.documents.delete(id);
    ThemeBundles.customLight.delete(id);
    ThemeBundles.customDark.delete(id);
    AppAppearance.current.themeRevision++;
  }

  static normalizeId(id: string): string {
    return ThemeBundles.resolve(id).id;
  }

  static resolve(id: string, dark: boolean = AppAppearance.current.darkMode): AppThemeBundle {
    AppAppearance.current.themeRevision;
    const custom: AppThemeBundle | undefined = (dark ?
      ThemeBundles.customDark : ThemeBundles.customLight).get(id);
    if (custom) return custom;
    return ThemeBundles.bundles.find((bundle: AppThemeBundle): boolean => bundle.id === id) ??
      ThemeBundles.bundles[0];
  }
}

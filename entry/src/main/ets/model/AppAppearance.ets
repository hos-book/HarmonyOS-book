import { MembershipState } from './MembershipState';

/** App 外观偏好。阅读纸张主题独立保存，不随 App 强调色变化。 */
@ObservedV2
export class AppAppearance {
  static readonly defaultAccent: string = '#C4475B';
  // 新值避免将旧版 0（默认均衡）静默迁移为另一种效果。
  static readonly systemMaterial: number = 6;
  private static singleton: AppAppearance | null = null;

  static get current(): AppAppearance {
    if (AppAppearance.singleton === null) {
      AppAppearance.singleton = new AppAppearance();
    }
    return AppAppearance.singleton;
  }

  /** 2 强、3 均衡、4 弱、6 跟随系统；兼容旧超薄/超厚偏好。 */
  @Trace savedMaterial: number = AppAppearance.systemMaterial;

  get material(): number { return this.trialThemeId.length > 0 ? this.trialMaterial : this.savedMaterial; }
  set material(value: number) { this.savedMaterial = value; }

  /** 设备能力由材质入口处理，不将低算力设备强行提升到均衡档。 */
  get effectiveMaterial(): number {
    return this.material;
  }
  @Trace verticalBottomTabs: boolean = false;
  @Trace inkMode: boolean = false;
  @Trace darkMode: boolean = false;
  @Trace foreground: boolean = true;
  @Trace themeRevision: number = 0;
  @Trace savedLegacyThemeOverrides: boolean = true;
  get useLegacyThemeOverrides(): boolean { return this.trialThemeId.length === 0 && this.savedLegacyThemeOverrides; }
  set useLegacyThemeOverrides(value: boolean) { this.savedLegacyThemeOverrides = value; }
  /** 空字符串表示使用默认玫瑰红。 */
  @Trace savedAccent: string = '';
  get accent(): string { return this.trialThemeId.length > 0 ? this.trialAccent : this.savedAccent; }
  set accent(value: string) { this.savedAccent = value; }
  /** 当前套装；继续与阅读纸张和桌面应用图标独立保存。 */
  @Trace private selectedThemeBundleId: string = 'default';
  @Trace trialThemeId: string = '';
  @Trace trialSeconds: number = 0;
  @Trace private trialAccent: string = '';
  @Trace private trialMaterial: number = AppAppearance.systemMaterial;
  private trialDeadline: number = 0;
  private trialTimer: number = -1;

  get savedThemeBundleId(): string {
    return MembershipState.current.canDisplaySavedTheme ? this.selectedThemeBundleId : 'default';
  }

  get themeBundleId(): string {
    return this.trialThemeId.length > 0 ? this.trialThemeId : this.savedThemeBundleId;
  }

  set themeBundleId(value: string) { this.selectedThemeBundleId = value; }

  get trialTimeText(): string {
    return Math.floor(this.trialSeconds / 60).toString().padStart(2, '0') + ':' +
      (this.trialSeconds % 60).toString().padStart(2, '0');
  }

  startThemeTrial(id: string, accent: string, material: number): void {
    this.endThemeTrial();
    this.trialAccent = accent;
    this.trialMaterial = material;
    this.trialDeadline = Date.now() + 5 * 60 * 1000;
    this.trialSeconds = 300;
    this.trialThemeId = id;
    this.trialTimer = setInterval((): void => this.refreshThemeTrial(), 1000);
  }

  refreshThemeTrial(): void {
    if (this.trialThemeId.length === 0) return;
    const remaining: number = Math.ceil((this.trialDeadline - Date.now()) / 1000);
    if (remaining <= 0) this.endThemeTrial();
    else this.trialSeconds = remaining;
  }

  endThemeTrial(): void {
    if (this.trialTimer !== -1) clearInterval(this.trialTimer);
    this.trialTimer = -1;
    this.trialThemeId = '';
    this.trialSeconds = 0;
  }

  static normalizeMaterial(value: number): number {
    if (value === AppAppearance.systemMaterial) return AppAppearance.systemMaterial;
    if (value === 1 || value === 2) return 2;
    if (value === 4 || value === 5) return 4;
    return 3;
  }

  static normalizeAccent(value: string): string {
    const hex: string = value.trim().toUpperCase();
    return /^#[0-9A-F]{6}$/.test(hex) ? hex : '';
  }

  static shade(hex: string, scale: number): string {
    const red: number = Math.round(parseInt(hex.substring(1, 3), 16) * scale);
    const green: number = Math.round(parseInt(hex.substring(3, 5), 16) * scale);
    const blue: number = Math.round(parseInt(hex.substring(5, 7), 16) * scale);
    return '#' + red.toString(16).padStart(2, '0') + green.toString(16).padStart(2, '0') +
      blue.toString(16).padStart(2, '0');
  }

  static foreground(hex: string): string {
    const red: number = parseInt(hex.substring(1, 3), 16);
    const green: number = parseInt(hex.substring(3, 5), 16);
    const blue: number = parseInt(hex.substring(5, 7), 16);
    return red * 0.299 + green * 0.587 + blue * 0.114 > 165 ? '#191919' : '#FFFFFF';
  }
}

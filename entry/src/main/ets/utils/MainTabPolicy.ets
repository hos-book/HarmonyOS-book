import { GeneralSettings } from '../model/GeneralSettings';

/** Persisted tab IDs: 0 home, 1 shelf, 2 history, 3 profile. */
export class MainTabPolicy {
  static order(settings: GeneralSettings): number[] {
    const tabs: number[] = settings.showHomeTab ? [0, 1] : [1];
    if (settings.recordTabVisible) tabs.push(2);
    tabs.push(3);
    return tabs;
  }

  static resolve(logical: number, settings: GeneralSettings): number {
    const tabs = MainTabPolicy.order(settings);
    return tabs.includes(logical) ? logical : tabs[0];
  }

  static physical(logical: number, settings: GeneralSettings): number {
    return Math.max(0, MainTabPolicy.order(settings).indexOf(logical));
  }

  static logical(physical: number, settings: GeneralSettings): number {
    const tabs = MainTabPolicy.order(settings);
    return tabs[physical] ?? tabs[0];
  }
}

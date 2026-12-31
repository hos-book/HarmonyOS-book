import { QySourceBridge } from './QySourceBridge';
import { AppLocale } from '../../utils/AppLocale';
import { emitter } from '@kit.BasicServicesKit';
import { LocalRuleSource } from '../../model/LocalRuleSource';
import { LocalRuleControl, LocalRulePanel, LocalRulePanelAction } from '../../model/LocalRulePanel';
import { LocalRuleSourceRepository } from './LocalRuleSourceRepository';
import { SourceDataService } from '../SourceDataService';
import { EVT_HOME_SOURCE_CHANGED } from '../PreferenceService';
import { LightSourceBridge } from './light/LightSourceBridge';
import { LightSourceRequest } from './light/LightSourceRequestPolicy';

export class RuleSourceLoginCheckError extends Error {
  constructor(message: string) {
    super(message || AppLocale.text($r('app.string.localized_local_rule_panel_service_001')));
  }
}

export class LocalRulePanelService {
  static async load(source: LocalRuleSource, login: boolean,
    _variables: Record<string, string> = {}, request?: LightSourceRequest): Promise<LocalRulePanel> {
    if (!source.canExecute()) throw new Error(AppLocale.text($r('app.string.localized_local_rule_dispatcher_004')));
    if (source.engine === 'qyplugin') {
      const panel = new LocalRulePanel();
      if (!login && source.enabledExplore && source.exploreUrl) {
        const entries: LocalRuleControl[] = JSON.parse(await QySourceBridge.run(source.bookSourceUrl,
          'exploreMenus', '', 1, _variables, request));
        for (const item of entries) {
          const entry = new LocalRuleControl();
          entry.id = item.id;
          entry.title = item.title;
          entry.url = item.url;
          entry.type = item.type;
          entry.group = item.group;
          panel.entries.push(entry);
        }
      }
      return panel;
    }
    const panel = await LightSourceBridge.panel(source, login, request);
    if (login && panel.loginState === 'saved' &&
      panel.controls.some((item: LocalRuleControl): boolean => item.action === 'light-native-check')) {
      const status = await LocalRuleSourceRepository.getLoginStatus(source.bookSourceUrl);
      if (status === 'valid') panel.loginState = 'valid';
      if (status === 'expired' || status === 'signedOut') panel.loginState = 'none';
    }
    return panel;
  }
  static async act(source: LocalRuleSource, control: LocalRuleControl,
    controls: LocalRuleControl[], _login: boolean): Promise<LocalRulePanelAction> {
    const result = await LightSourceBridge.panelAction(source, control, controls);
    if (result.checkedLoginState) {
      await LocalRulePanelService.saveLoginCheck(source.bookSourceUrl, result.checkedLoginState);
    } else if (control.action === 'light-native-logout') {
      await LocalRuleSourceRepository.setLoginStatus(source.bookSourceUrl, 'signedOut');
    } else if (control.action === 'light-native-submit' && result.refreshLogin) {
      await LocalRuleSourceRepository.setLoginStatus(source.bookSourceUrl, 'valid');
    }
    if (result.refresh) {
      SourceDataService.invalidateLocalSources(source.bookSourceUrl);
      emitter.emit(EVT_HOME_SOURCE_CHANGED);
    }
    return result;
  }
  static async options(source: LocalRuleSource, control: LocalRuleControl): Promise<string[]> {
    return LightSourceBridge.panelOptions(source, control.id);
  }
  private static async saveLoginCheck(sourceUrl: string, state: string): Promise<void> {
    if (state === 'none') {
      await LocalRuleSourceRepository.expireLogin(sourceUrl);
    } else {
      await LocalRuleSourceRepository.setLoginStatus(sourceUrl, state);
    }
  }
  static async checkLogin(source: LocalRuleSource, content: string,
    _variables: Record<string, string> = {}, baseUrl: string = source.bookSourceUrl): Promise<void> {
    const result = await LightSourceBridge.checkLogin(source, content, baseUrl);
    await LocalRulePanelService.saveLoginCheck(source.bookSourceUrl,
      result.checkedLoginState || (result.ok ? 'valid' : 'none'));
    if (!result.ok) {
      throw new RuleSourceLoginCheckError(result.message);
    }
    SourceDataService.invalidateLocalSources(source.bookSourceUrl);
    emitter.emit(EVT_HOME_SOURCE_CHANGED);
  }
}

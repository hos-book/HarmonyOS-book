import { QingyeManifest } from '../model/QingyePlugin';
import { QingyeRuntime } from './QingyeRuntime';

export class QingyeWebLoginSpec {
  url: string = '';
  title?: string;
  cookieUrl?: string;
  cookieNames?: string[];
  storageKeys?: string[];
  waitForSelector?: string;
  callbackUrlPrefix?: string;
}

export class QingyeWebLoginResult {
  completed: boolean = false;
  cookies: Record<string, string> = {};
  storage: Record<string, string> = {};
  url: string = '';
}

export class QingyeWebLoginRoute {
  manifest: QingyeManifest;
  spec: QingyeWebLoginSpec;
  verify: boolean;
  resolve: (value: string) => void;

  constructor(manifest: QingyeManifest, spec: QingyeWebLoginSpec, verify: boolean, resolve: (value: string) => void) {
    this.manifest = manifest;
    this.spec = spec;
    this.verify = verify;
    this.resolve = resolve;
  }
}

export class QingyeWebLogin {
  static request(navStack: NavPathStack, manifest: QingyeManifest, name: string, raw: Object): Promise<string> {
    if (!manifest.permissions.includes('webview.verify')) throw new Error('plugin_permission');
    const spec: QingyeWebLoginSpec = JSON.parse(JSON.stringify(raw));
    QingyeRuntime.allowNetwork(manifest, spec.url);
    if (spec.cookieUrl) QingyeRuntime.allowNetwork(manifest, spec.cookieUrl);
    if (spec.callbackUrlPrefix) QingyeRuntime.allowNetwork(manifest, spec.callbackUrlPrefix);
    return new Promise<string>((resolve): void => {
      navStack.pushPathByName('qingyeWebLogin', new QingyeWebLoginRoute(manifest, spec, name === 'ui.verifyWeb', resolve));
    });
  }
}

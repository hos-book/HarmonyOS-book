import { transformText } from 'libhsda_core.so';
import { HttpClient } from './http/HttpClient';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

export class ReadingLogin {
  uid?: string;
  status?: string;
  cookie?: string;
}

export class ReadingAccount {
  private static readonly origin: string = 'https://weread.qq.com';
  private static query(alias: string): asset.AssetMap {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(alias));
    return query;
  }

  static async cookie(alias: string = 'jianting.weread.session'): Promise<string> {
    const query = ReadingAccount.query(alias);
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const rows = await asset.query(query);
      const secret = rows[0]?.get(asset.Tag.SECRET);
      return secret instanceof Uint8Array ? util.TextDecoder.create('utf-8').decodeToString(secret) : '';
    } catch (error) {
      const failure: BusinessError = error;
      if (failure.code !== 24000002) throw new Error('reading_session');
      return '';
    }
  }

  static async logout(alias: string = 'jianting.weread.session'): Promise<void> {
    if (await ReadingAccount.cookie(alias)) await asset.remove(ReadingAccount.query(alias));
  }

  static async save(cookie: string, alias: string = 'jianting.weread.session'): Promise<void> {
    const query = ReadingAccount.query(alias);
    query.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(cookie));
    query.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(query);
  }

  private anonymous: string = '';

  private async request(path: string): Promise<string> {
    const headers: Record<string, string> = { 'Referer': ReadingAccount.origin + '/r/weread-skills' };
    if (this.anonymous) headers['Cookie'] = this.anonymous;
    const response = await HttpClient.request(ReadingAccount.origin + path, {
      method: 'GET', headers: headers, autoRedirect: false, timeout: 65000
    });
    const cookies = response.headers['set-cookie'] || response.headers['Set-Cookie'];
    if (cookies) {
      const parts = cookies.split(/,(?=\s*[^;,=\s]+=)/).map((v: string): string => v.split(';')[0].trim());
      this.anonymous = [this.anonymous, ...parts].filter((v: string): boolean => !!v).join('; ');
    }
    return response.body;
  }

  async begin(): Promise<ReadingLogin> {
    await this.request('/r/weread-skills');
    return JSON.parse(transformText(await this.request('/api/auth/getLoginUid'), 14));
  }

  async poll(uid: string, code: string): Promise<ReadingLogin> {
    const path = '/api/auth/getLoginInfo?uid=' + encodeURIComponent(uid) + '&otp=' + encodeURIComponent(code);
    return JSON.parse(transformText(await this.request(path), 14));
  }
}

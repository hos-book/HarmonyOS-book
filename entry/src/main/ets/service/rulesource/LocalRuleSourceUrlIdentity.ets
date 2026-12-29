/** 书源导入去重使用的规范化键；只用于判断是否同一书源，不改写持久化 URL。 */
export class LocalRuleSourceUrlIdentity {
  static key(sourceUrl: string): string {
    let value = (sourceUrl || '').trim();
    if (value.length === 0) return '';
    const hashIndex = value.indexOf('#');
    if (hashIndex >= 0) value = value.substring(0, hashIndex);
    const schemeIndex = value.indexOf('://');
    if (schemeIndex < 0) return value;
    let rest = value.substring(schemeIndex + 3);
    let query = '';
    const queryIndex = rest.indexOf('?');
    if (queryIndex >= 0) {
      query = rest.substring(queryIndex);
      rest = rest.substring(0, queryIndex);
    }
    let slashIndex = -1;
    for (let index = 0; index < rest.length; index++) {
      if (rest.charAt(index) === '/') { slashIndex = index; break; }
    }
    let authority = slashIndex >= 0 ? rest.substring(0, slashIndex) : rest;
    let path = slashIndex >= 0 ? rest.substring(slashIndex) : '';
    authority = authority.toLowerCase();
    let host = authority;
    let port = '';
    const closingBracket = authority.lastIndexOf(']');
    const colon = authority.lastIndexOf(':');
    if (colon >= 0 && colon > closingBracket) {
      host = authority.substring(0, colon);
      port = authority.substring(colon + 1);
    }
    if (port === '80' || port === '443') port = '';
    if (host.startsWith('www.')) host = host.substring(4);
    while (host.endsWith('.')) host = host.substring(0, host.length - 1);
    while (path.indexOf('//') >= 0) path = path.substring(0, path.indexOf('//')) + path.substring(path.indexOf('//') + 1);
    while (path.endsWith('/')) path = path.substring(0, path.length - 1);
    if (query === '?') query = '';
    return host + (port.length > 0 ? ':' + port : '') + path + query;
  }
}
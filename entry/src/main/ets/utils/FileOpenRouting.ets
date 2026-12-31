import { Want } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';

export class LocalImportRouteParams {
  uri: string;
  fileType: string;

  constructor(uri: string, fileType: string) {
    this.uri = uri;
    this.fileType = fileType;
  }
}

/** Route only supported local files. Preserve the original granted URI for all reads. */
export class FileOpenRouting {
  static readonly TEXT_EXTS: string[] = ['.txt', '.epub', '.mobi', '.azw3', '.html', '.htm', '.pdf', '.cba'];

  static fileName(uri: string): string {
    try {
      const name = new fileUri.FileUri(uri).name;
      if (name.length > 0) return name;
    } catch (_error) { /* content providers may not expose a FileUri name. */ }
    const path = uri.split(/[?#]/)[0];
    const name = path.substring(path.lastIndexOf('/') + 1);
    try { return decodeURIComponent(name); } catch (_error) { return name; }
  }

  static extension(uri: string, fileType: string = ''): string {
    const name = FileOpenRouting.fileName(uri);
    const dot = name.lastIndexOf('.');
    if (dot >= 0 && dot < name.length - 1) return name.substring(dot).toLowerCase();
    switch (fileType.split(';')[0].trim().toLowerCase()) {
      case 'com.huan.listenbook.jtcontinue':
      case 'application/x-jianting-continuation': return '.jtcontinue';
      case 'general.truetype-font':
      case 'font/ttf': return '.ttf';
      case 'general.opentype-font':
      case 'font/otf': return '.otf';
      case 'com.huan.listenbook.jttheme':
      case 'application/x-jianting-theme': return '.jttheme';
      case 'com.huan.listenbook.jtplugin':
      case 'application/x-jianting-plugin': return '.jtplugin';
      case 'com.huan.listenbook.qyplugin':
      case 'application/x-qingye-plugin':
      case 'application/x-qyplugin':
      case 'application/qyplugin': return '.qyplugin';
      case 'com.huan.listenbook.jtmodel':
      case 'application/x-jianting-model': return '.jtmodel';
      case 'general.json':
      case 'application/json':
      case 'text/json': return '.json';
      case 'general.plain-text':
      case 'text/plain': return '.txt';
      case 'general.epub':
      case 'application/epub+zip': return '.epub';
      case 'com.adobe.pdf':
      case 'application/pdf': return '.pdf';
      case 'com.amazon.mobi':
      case 'application/x-mobipocket-ebook': return '.mobi';
      case 'com.amazon.azw3':
      case 'application/vnd.amazon.mobi8-ebook':
      case 'application/x-mobi8-ebook': return '.azw3';
      case 'application/x-cba':
      case 'application/x-ace-compressed': return '.cba';
      case 'general.html':
      case 'text/html': return '.html';
      case 'general.zip-archive':
      case 'application/zip':
      case 'application/x-zip-compressed': return '.zip';
      default: return '';
    }
  }

  static target(want: Want): string {
    if (want.action !== 'ohos.want.action.viewData' && want.action !== 'ohos.want.action.sendData') return '';
    const uri = want.uri ?? '';
    if (!uri.startsWith('file://') && !uri.startsWith('content://')) return '';
    const ext = FileOpenRouting.extension(uri, want.type ?? '');
    if (ext === '.jtcontinue') return 'gestureContinuation';
    if (ext === '.ttf' || ext === '.otf') return 'fontImport';
    if (ext === '.jttheme') return 'themeImport';
    if (ext === '.jtplugin' || ext === '.qyplugin' || ext === '.jtmodel') return 'pluginImport';
    if (ext === '.json') return 'ruleSourceImport';
    return ext === '.zip' || FileOpenRouting.TEXT_EXTS.includes(ext) ? 'localBookImport' : '';
  }
}

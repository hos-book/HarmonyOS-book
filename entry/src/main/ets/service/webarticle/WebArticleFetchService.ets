import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { WebArticleBlock } from '../../model/WebArticle';

const IMAGE_BYTES_LIMIT: number = 8 * 1024 * 1024;
const IMAGE_CONCURRENCY: number = 3;
const IMAGE_TOTAL_LIMIT: number = 40;
const USER_AGENT: string = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

/** 网页配图下载：按来源页 Referer 与移动端 UA 取图，三路并发写入本地目录。 */
export class WebArticleFetchService {
  /** 返回与 blocks 一一对应的本地路径，空串表示这张图未能保存。 */
  static async downloadImages(directory: string, blocks: WebArticleBlock[], referer: string,
    onProgress: (done: number, total: number) => void): Promise<string[]> {
    const paths: string[] = [];
    const targets: number[] = [];
    for (let index = 0; index < blocks.length; index++) {
      paths.push('');
      if (blocks[index].kind === 'image' && blocks[index].image.length > 0 &&
        targets.length < IMAGE_TOTAL_LIMIT) {
        targets.push(index);
      }
    }
    if (targets.length === 0) return paths;
    if (!await fileIo.access(directory)) await fileIo.mkdir(directory, true);
    let done = 0;
    for (let offset = 0; offset < targets.length; offset += IMAGE_CONCURRENCY) {
      const batch: number[] = targets.slice(offset, offset + IMAGE_CONCURRENCY);
      const saved = await Promise.all(batch.map((index: number): Promise<string> =>
        WebArticleFetchService.downloadOne(directory, index, blocks[index].image, referer)));
      for (let position = 0; position < batch.length; position++) {
        paths[batch[position]] = saved[position];
      }
      done += batch.length;
      onProgress(Math.min(done, targets.length), targets.length);
    }
    return paths;
  }

  private static async downloadOne(directory: string, index: number, url: string,
    referer: string): Promise<string> {
    if (!WebArticleFetchService.isHttpUrl(url) || url.length > 8192) return '';
    const request = http.createHttp();
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'User-Agent': USER_AGENT,
          'Referer': referer,
          'Accept': 'image/avif,image/webp,image/apng,image/png,image/jpeg,image/*,*/*;q=0.8'
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        usingCache: false,
        connectTimeout: 10000,
        readTimeout: 20000,
        maxLimit: IMAGE_BYTES_LIMIT
      });
      if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer)) return '';
      if (response.result.byteLength === 0 || response.result.byteLength > IMAGE_BYTES_LIMIT) return '';
      if (!WebArticleFetchService.isImageBytes(new Uint8Array(response.result))) return '';
      const path = `${directory}/image_${index}_0.img`;
      const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE |
        fileIo.OpenMode.TRUNC);
      try {
        const written = await fileIo.write(file.fd, response.result);
        if (written !== response.result.byteLength) return '';
      } finally {
        await fileIo.close(file);
      }
      return path;
    } catch (_error) {
      return '';
    } finally {
      request.destroy();
    }
  }

  private static isHttpUrl(value: string): boolean {
    return value.startsWith('http://') || value.startsWith('https://');
  }

  private static isImageBytes(bytes: Uint8Array): boolean {
    if (bytes.length < 12) return false;
    if (bytes[0] === 0xFF && bytes[1] === 0xD8) return true;
    if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) return true;
    if (bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46) return true;
    if (bytes[0] === 0x42 && bytes[1] === 0x4D) return true;
    if (bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) return true;
    if (bytes[4] === 0x66 && bytes[5] === 0x74 && bytes[6] === 0x79 && bytes[7] === 0x70) return true;
    return false;
  }
}

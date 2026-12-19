import { sourceTocAnchors } from 'libhsda_core.so';
import type { RuleBatchExecutionRequest } from './upstream/core/rule/RuleExecutionModels';

/** The source engine owns selection, URL resolution and all compound rules. */
export class LightTocAnchors {
  private ranges: Uint32Array = new Uint32Array(0);

  private constructor(private items: string[], private batchSize: number, private nested: boolean) {}

  static select(items: string[], batchSize: number, title: string, url: string): LightTocAnchors | undefined {
    if ((title === 'text' || title === '@text') && (url === 'href' || url === '@href')) {
      return new LightTocAnchors(items, batchSize, false);
    }
    if (/^(?:a|tag\.a(?:\.0)?)@text$/.test(title) && /^(?:a|tag\.a(?:\.0)?)@href$/.test(url)) {
      return new LightTocAnchors(items, batchSize, true);
    }
    return undefined;
  }

  static forRules(request: RuleBatchExecutionRequest, batchSize: number): LightTocAnchors | undefined {
    if (request.stage !== 'toc') return undefined;
    let title = '';
    let url = '';
    for (const field of request.fields) {
      if (!field.rule) continue;
      if (field.resolveUrl || field.listResult) return undefined;
      if (field.name === 'chapterName') title = field.rule;
      else if (field.name === 'chapterUrl') url = field.rule;
      else return undefined;
    }
    return this.select(request.contents, batchSize, title, url);
  }

  read(index: number): { title: string; url: string } | undefined {
    const offset = (index % this.batchSize) * 4;
    if (offset === 0) {
      const chunk = this.items.length <= this.batchSize ? this.items : this.items.slice(index, index + this.batchSize);
      this.ranges = new Uint32Array(sourceTocAnchors(chunk, this.nested));
    }
    if (!this.ranges[offset]) return undefined;
    const html = this.items[index];
    const title = html.slice(this.ranges[offset], this.ranges[offset + 1]).trim();
    const url = html.slice(this.ranges[offset + 2], this.ranges[offset + 3]);
    return title ? { title, url } : undefined;
  }
}

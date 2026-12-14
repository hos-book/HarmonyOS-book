// Populate the upstream page index from the host's Rust scanner.
module.exports = function selectorDocumentIndex(name, text) {
  if (name !== 'core/rule/AnalyzeRule.ts' || text.includes('static elementDocumentScanner:')) return text;
  text = text.replace('export class AnalyzeRule {',
    'export class AnalyzeRule {\n  static elementDocumentScanner: ((html: string) => number[]) | undefined;');
  text = text.replace('  private tableFor(lower:', `  registerEnd(tag: string, start: number, end: number): void {
    let table = this.ends.get(tag);
    if (table === undefined) { table = new Map<number, number>(); this.ends.set(tag, table); }
    table.set(start, end);
  }

  private tableFor(lower:`);
  return text.replace('    const merged: StartTagEntry[] = [];', `    const merged: StartTagEntry[] = [];
    if (AnalyzeRule.elementDocumentScanner) {
      const values = AnalyzeRule.elementDocumentScanner(html);
      for (let at = 0; at < values.length; at += 5) {
        const start = values[at], end = values[at + 1], nameEnd = values[at + 2];
        const tag = html.substring(start + 1, nameEnd);
        const entry: StartTagEntry = { index: start, tag: tag, startTag: html.substring(start, end),
          attrText: html.substring(nameEnd, end - 1) };
        merged.push(entry);
        if (values[at + 4] === 1) outer.push(entry);
        this.spans.registerEnd(tag.toLowerCase(), start, values[at + 3]);
      }
      this.outer = outer;
      this.merged = merged;
      return;
    }`);
};

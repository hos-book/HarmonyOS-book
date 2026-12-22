import { AnalyzeRule } from './upstream/core/rule/AnalyzeRule';
import { JsonPathEvaluator } from './upstream/core/rule/JsonPathEvaluator';
import { RuleExecutionTarget, RuleValueKind } from './upstream/core/rule/RuleValue';
import { NativeExpr, NativeScope, NativeValue } from './upstream/core/nativesource/NativeExpr';
import { NativeSourceCrypto } from './upstream/core/nativesource/NativeSourceCrypto';
import { digestHashHex } from './upstream/core/http/DigestHash';
import { SourceEngineHost } from './upstream/core/host/SourceEngineHost';
import { sourceTagPairs, sourceDocumentIndex, sourceArithmetic } from 'libhsda_core.so';
import { LightTocAnchors } from './LightTocAnchors';

interface ParseInput {
  kind: string;
  content?: string;
  rule: string;
  baseUrl?: string;
  list?: boolean;
  library?: string;
  scope?: Record<string, NativeValue>;
  template?: boolean;
  contents?: string[];
  rules?: Record<string, string>;
}

/** Stateless CPU work. Uses the pinned engine; never initializes AppHost, cookies, Web or persistence. */
export class LightNativePureParser {
  static run(input: string): string {
    if (input.length > 8 * 1024 * 1024) throw new Error('解析输入超过 8 MiB');
    // Importing the parser must not enable the upstream synchronous QuickJS fallback in this VM.
    SourceEngineHost.install({ scripts: { concurrent: true, forceFullScripts: true,
      allowSynchronousQuickJs: false, evaluate: async () => { throw new Error('脚本必须通过有界脚本执行器'); } } });
    const request = JSON.parse(input) as ParseInput;
    if (!request || typeof request.rule !== 'string') throw new Error('解析请求无效');
    AnalyzeRule.elementTagScanner = (html, tag) => Array.from(new Int32Array(sourceTagPairs(html, tag)));
    AnalyzeRule.elementDocumentScanner = html => Array.from(new Int32Array(sourceDocumentIndex(html)));
    const select = (content: string, rule: string, baseUrl: string, list: boolean): string[] => {
      const analyzer = new AnalyzeRule(content, baseUrl);
      if (list) return analyzer.getStringList(rule);
      const value = analyzer.getString(rule);
      return value ? [value] : [];
    };
    let result: NativeValue;
    if (request.kind === 'expression') {
      const scope = new NativeScope();
      for (const key of Object.keys(request.scope || {})) scope.set(key, request.scope![key]);
      const expression = new NativeExpr({ jsonPath: (root, path) => JsonPathEvaluator.evaluate(root, path), select,
        digest: digestHashHex, crypto: (name, args) => NativeSourceCrypto.run(name, args),
        cookie: () => { throw new Error('Cookie 表达式必须留在原书源上下文'); } }).loadLibrary(request.library || '');
      if (expression.requiresScript(request.rule, request.template)) throw new Error('脚本必须通过有界脚本执行器');
      if (request.template) {
        result = expression.render(request.rule, scope);
      } else {
        const names: string[] = [];
        const numbers: number[] = [];
        for (const key of Object.keys(request.scope || {})) {
          const value = scope.get(key);
          if (typeof value === 'number' && key !== 'true' && key !== 'false' && key !== 'null') {
            names.push(key);
            numbers.push(value);
          }
        }
        const numeric = sourceArithmetic(names, request.rule, new Float64Array(numbers));
        result = Number.isNaN(numeric) ? expression.evaluate(request.rule, scope) : numeric;
      }
    } else if (request.kind === 'selectBatch') {
      const names = Object.keys(request.rules || {});
      const contents = request.contents || [];
      const anchors = LightTocAnchors.select(contents, contents.length, request.rules?.title || '', request.rules?.url || '');
      result = contents.map((content, index) => {
        const anchor = anchors?.read(index);
        const fields: Record<string, NativeValue> = {};
        if (anchor) {
          fields.title = {value:anchor.title, error:'', failed:false};
          fields.url = {value:anchor.url, error:'', failed:false};
          if (names.length === 2) return fields;
        }
        const shared = new AnalyzeRule(content, request.baseUrl || '');
        for (const name of names) {
          if (anchor && (name === 'title' || name === 'url')) continue;
          try {
            const value = new AnalyzeRule(content, request.baseUrl || '').reuseElementSpansFrom(shared)
              .getString(request.rules![name]);
            fields[name] = {value, error:'', failed:false};
          } catch (error) {
            fields[name] = {value:'', error:error instanceof Error ? error.message : String(error), failed:true};
          }
        }
        return fields;
      });
    } else if (request.kind === 'items') {
      result = new AnalyzeRule(request.content || '', request.baseUrl || '')
        .execute(request.rule, RuleExecutionTarget.ELEMENTS).map(value => {
          if (value.kind !== RuleValueKind.JSON) return value.asString();
          if (value.objectValue !== null && value.objectValue !== undefined) return value.objectValue;
          try { return JSON.parse(value.asString()); } catch (_) { return value.asString(); }
        });
    } else if (request.kind === 'select') {
      result = select(request.content || '', request.rule, request.baseUrl || '', request.list === true);
    } else throw new Error('未知解析任务');
    const output = JSON.stringify(result ?? null);
    if (output.length > 8 * 1024 * 1024) throw new Error('解析结果超过 8 MiB');
    return output;
  }
}

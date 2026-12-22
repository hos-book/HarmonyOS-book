# 10 · 书源插件

[书源接入](../../plugins/书源接入.jtplugin) 演示从插件导入现有规则。提交阅读兼容或 Light Page 原生 JSON，再点「导入书源」。作者可直接编写 source(jt) 动态生成书源对象或数组。

```js
function render() {
  return [
    {id:"add",type:"importSource",text:"导入我的书源"},
    {id:"manage",type:"sources",text:"管理书源"}
  ];
}
function source(jt) {
  const base = "https://example.org";
  return {
    bookSourceUrl: base, bookSourceName: "我的书源", bookSourceType: 0,
    searchUrl: base + "/search?q={{key}}",
    ruleSearch: {bookList:"$.items[*]",name:"$.title",author:"$.author",bookUrl:"$.url"},
    ruleBookInfo: {name:"$.title",author:"$.author",tocUrl:"$.catalog"},
    ruleToc: {chapterList:"$.chapters[*]",chapterName:"$.title",chapterUrl:"$.url"},
    ruleContent: {content:"$.text"}
  };
}
```

替换示例域名、请求路径和提取规则后使用。插件是书源的另一种编写与分发形式，点击导入后由 LocalRuleSourceImportParser 和 LocalRuleSourceImportService 写入原加密书源库。搜索、详情、目录、正文、音频与漫画继续通过 LocalRuleDispatcher 和 LightSourceBridge 运行。启停、锁定及删除已导入书源在书源管理中操作。详情见[书源协议](../BOOK_SOURCE_RULES.md)。

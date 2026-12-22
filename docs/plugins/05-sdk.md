# 05 · JavaScript SDK

入口为同步函数 render(input, jt)。input 字段：capability、action、query。阅读器请求 annotations 时附加 book、author、chapter、chapterIndex、bookUrl、chapterUrl，章序号从零起，地址字段仅传递 HTTPS 地址。match(input,jt) 先根据这些字段和 jt.storage 判断适配范围，返回 true 后执行请求与评论解析。

声明 host 后，宿主先执行 request(input)。返回相对路径和查询串，宿主拼接 HTTPS 主机并执行 GET。空串表示本次直接渲染。HTTP 200 响应文本放在 jt.body。两次调用各自使用独立脚本上下文。

```js
function request(input) {
  return input.query ? "books?q=" + encodeURIComponent(input.query) : "";
}
function render(input, jt) {
  const books = jt.body ? JSON.parse(jt.body) : [];
  return books.map(book => ({
    id: String(book.id), text: book.title, type: "book", target: book.title
  }));
}
```

jt.storage 初始为普通对象，存放可 JSON 序列化的值。声明 storage 后，宿主在节点解析成功时保存修改。同一个插件的多项能力共享此对象。

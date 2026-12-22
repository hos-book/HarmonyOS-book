# 08 · 段评

[书籍段评](../../plugins/书籍段评.jtplugin) 支持作者在 library 内放入已采集的数据，也支持用户在插件页一次提交整组 JSON。书名和章名使用简听中的实际名称。

```json
[{"book":"书名","author":"作者","chapter":"第一章","comments":[{"id":"p1","anchor":"要匹配的整段正文。","author":"读者","text":"这里的伏笔很有意思。"}]}]
```

也可用从零起算的 chapterIndex 替代 chapter。每条评论提供 anchor 或从零起算的非空段序号 paragraph。Rust 忽略空白匹配整段；重复文本优先采用同时给出的段序号。匹配后的 UTF-16 段尾坐标随阅读器正文替换映射，点击气泡打开原生评论面板。原书源评论继续使用已有入口。

## 由作者在线采集

声明 host，使用以下 main.js 结构。服务端路径、字段和书籍 ID 由作者提供。简听先调用 match，再请求匹配章节，正文留在宿主内定位。

```js
function match(input) {
  return input.book === "书名" && input.author === "作者";
}
function request(input) {
  return input.action === "annotations" ? "comments/book-123/" + (input.chapterIndex + 1) : "";
}
function render(input, jt) {
  if (input.action !== "annotations") return [{type:"text",id:"help",text:"打开适配书籍查看段评"}];
  return JSON.parse(jt.body).items.map(row => ({
    id: String(row.id), type:"comment", author:row.user, avatar:row.avatar,
    anchor:row.paragraphText, text:row.message, time:row.date, likes:String(row.likes)
  }));
}
```

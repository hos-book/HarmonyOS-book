# 08 · 段评

[返回开发指南](README.md) · [下载西游记段评](examples/西游记段评.jtplugin) · [评论共用规范](16-comments.md)

## 制作一条段评

将下面的内容保存为 `我的段评.jtplugin`。在插件中心导入并启用，开启阅读设置中的段评，然后打开《西游记》目录第一项，点击首个非空段落后的气泡。

```json
{
  "format": 3,
  "id": "example.reader.paragraph",
  "name": "我的段评",
  "version": "1.0.0",
  "capabilities": ["paragraphComment"],
  "annotations": [{
    "book": "西游记",
    "chapterIndex": 0,
    "items": [
      {"type":"comment","capability":"paragraphComment","id":"p1","paragraph":0,"author":"小舟","text":"开篇先写天地，再写石猴。"}
    ]
  }]
}
```

改编时，先将 book 改成书架中的书名，再将 paragraph 改成目标段落的零起始序号。希望按文字匹配时，用 `"anchor":"整段原文"` 替换 `"paragraph":0`。

## 脚本版的私有数据格式

[书籍段评](../../plugins/书籍段评.jtplugin) 支持作者在 library 内放入已采集的数据，也支持用户在插件页一次提交整组 JSON。书名和章名使用简听中的实际名称。

```json
[{"book":"书名","author":"作者","chapter":"第一章","comments":[{"id":"p1","anchor":"要匹配的整段正文。","author":"读者","text":"这里的伏笔很有意思。"}]}]
```

也可用从零起算的 chapterIndex 替代 chapter。每条评论提供 anchor 或从零起算的非空段序号 paragraph。Rust 忽略空白匹配整段；重复文本优先采用同时给出的段序号。匹配后的 UTF-16 段尾坐标随阅读器正文替换映射，点击气泡打开原生评论面板。同一段尾的书源评论与插件评论共用一个气泡，面板内按来源切换。

## 读取书源评论

章评、段评插件可实现 `renderSource(input, jt)`。读者点击入口后，宿主先用公共引擎加载评论，再将展示字段交给对应能力的已启用插件。此回调在受限 QuickJS 中运行，独立于第三方采集的 `match → request → render` 流程。

```js
function renderSource(input, jt) {
  return jt.comments.map(item => ({...item, type: "comment"}));
}
```

`input.action` 为 `sourceComments`，另有 `capability`、`book`、`author`、`chapter`、`chapterIndex` 和阅读器显示坐标 `offset`。`jt.comments` 每项含 id、author、avatar、text、time、likes、replyTo。宿主按插件顺序采用首个有效的非空数组作为书源列表；其余情况直接显示原始评论。书源动作地址、脚本、会话均由宿主管理。插件自行采集的评论仍走 annotations。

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

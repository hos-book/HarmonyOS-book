# 16 · 热评与阅读评论规范

## 评论组合包

段评、章评和热评放在同一份插件包中。清单同时声明三个能力，宿主在阅读器多功能菜单中提供统一的「评论」入口，面板内切换三种评论范围。

## 单文件写法

将下面的 JSON 保存为「读友讨论.jtplugin」。在插件中心导入并启用，打开书名为「西游记」的书，进入目录第一项。也可独立使用[段评](examples/西游记段评.jtplugin)、[章评](examples/西游记章评.jtplugin)、[热评](examples/西游记热评.jtplugin)。

```json
{
  "format": 3,
  "id": "example.reader.discussion",
  "name": "读友讨论",
  "version": "1.0.0",
  "capabilities": ["paragraphComment", "chapterComment", "hotComment"],
  "annotations": [{
    "book": "西游记",
    "chapterIndex": 0,
    "items": [
      {"type":"comment","capability":"paragraphComment","id":"p1","paragraph":0,"author":"千山","text":"开篇先从天地讲起。"},
      {"type":"comment","capability":"chapterComment","id":"c1","author":"小圆","text":"这一回的转折在哪里？"},
      {"type":"comment","capability":"hotComment","id":"h1","author":"知夏","text":"他已经有了王位，却还是要远行。","likes":"72"}
    ]
  }]
}
```

评论组合包也可以保存为 `西游记评论组合.jtplugin`。完整示例见 [西游记评论组合](examples/西游记评论组合.jtplugin)。

## 定位与显示

- 每个分组填写实际书名 book，可加 author 精确匹配作者。chapterIndex 为从零开始的目录序号，包含序言等目录项。省略序号时填写 chapter，按章节标题完整匹配。
- items 中的每条评论填写 type、capability、id、text。id 为插件内稳定字符串，capability 对应清单声明。可附 author、avatar（HTTPS）、time、likes（十进制字符串）、replyTo。
- paragraphComment 用 paragraph 指定从零开始的非空段序，或用 anchor 提供整段引文。两者同时给出时优先核对指定段的引文，再查找首个匹配段。Rust 忽略空白，按原文 UTF-16 段尾定位，阅读器再映射到显示正文。字号和分页属于显示层。
- chapterComment 进入章末评论列表。hotComment 按点赞数从高到低排列，章末展示前两条，完整列表在评论面板点「热评」查看。「全部」返回插件列表。相同插件的同一条章评和热评共用 id 时合并展示。
- 启用多个评论插件时合并匹配结果；在插件中心通过开关选择参与的插件。书源提供独立评论地址时，面板保留书源与插件切换。点赞数只作展示。
- 适用于在线小说及进入简听文字排版的本地 TXT、EPUB。EPUB 原排版使用专用网页视口。

## 阅读器菜单

存在已启用的评论组合包时，阅读器多功能菜单显示「评论」。点击后打开本章评论面板，面板提供段评、章评和热评三个切换项。段评气泡继续跟随阅读设置，章末卡片继续展示评论数量与热评预览。

菜单标题、图标、面板背景和切换控件由宿主主题统一提供。插件包集中提供匹配、采集、评论字段和分页游标。

## 脚本版

使用 script 代替 annotations。宿主按能力调用 match，匹配后执行 request 和 render。input.action 为 annotations，input.capability 为当前能力，另有 book、author、chapter、chapterIndex、bookUrl、chapterUrl。后两个字段仅传递 HTTPS 地址。段落定位由宿主完成。

```js
function match(input) {
  return input.book === '西游记' && input.chapterIndex === 0;
}
function render(input, jt) {
  if (input.action !== 'annotations')
    return [{type:'text', id:'hint', text:'打开西游记第一章查看热评'}];
  return [{type:'comment', id:'h1', author:'知夏', likes:'72', text:'他已经有了王位，却还是要远行。'}];
}
```

这个例子声明 hotComment。多能力脚本按 input.capability 分支返回当前能力的节点数组。联网接入参见[段评采集](08-paragraph.md)；联合段评和章评采集参见[联合评论接口](15-reading-comments.md)。热评使用独立 annotations 调用。

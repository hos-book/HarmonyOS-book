# 09 · 章评

[返回开发指南](README.md) · [下载西游记章评](examples/西游记章评.jtplugin) · [评论共用规范](16-comments.md)

## 制作一条章评

将下面的内容保存为 `我的章评.jtplugin`。在插件中心导入并启用，打开《西游记》目录第一项，翻到章末点击「查看全部」。章评独立于段评显示开关。

```json
{
  "format": 3,
  "id": "example.reader.chapter",
  "name": "我的章评",
  "version": "1.0.0",
  "capabilities": ["chapterComment"],
  "annotations": [{
    "book": "西游记",
    "chapterIndex": 0,
    "items": [
      {"type":"comment","capability":"chapterComment","id":"c1","author":"小舟","text":"这一回从石猴出世写到出海寻师。","likes":"23"}
    ]
  }]
}
```

相同章节的评论放在同一个 items 数组里，每条使用独立 id。适配另一章时，向 annotations 追加一个分组，填写新的 chapterIndex 或完整章名 chapter。

## 脚本版的私有数据格式

书籍章评 1.2.0 支持 [renderSource 书源评论回调](08-paragraph.md#读取书源评论)。书源评论在点击章末入口后按需读取；插件还可通过下方方式独立提供评论。

启用 [书籍章评](../../plugins/书籍章评.jtplugin)。在插件页提交采集结果，或把数据写入插件脚本的 library 数组：

```json
[{"book":"书名","chapter":"第一章","comments":[{"id":"c1","author":"读者","text":"结尾引出了新的线索。","likes":"23"}]}]
```

远端插件采用[段评采集示例](08-paragraph.md)的三个函数，声明 chapterComment。match(input,jt) 根据书名、作者、章节或作者自己的映射表返回布尔值。仅在匹配时请求数据。render 返回 comment 数组，章评按整章聚合，省略 anchor 和 paragraph。

有章评时，单栏、双栏和连续阅读均在本章正文最后一行下方展示章评卡片。点击卡片或“查看全部”，展开原生评论面板浏览列表。同章书源评论和插件评论共用一个入口。两路均有数据时，面板显示“书源”和“插件”选项，分别展示各自的条数与内容。

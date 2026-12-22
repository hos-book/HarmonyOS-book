# 简听插件开发手册 · JTP 1

面向 HarmonyOS 客户端。开放包采用 format 3，扩展名为 .jtplugin。协议版次和包格式独立编号。以下区分当前实现与规划能力。

## 第一个插件

把下方 UTF-8 文本保存为 hello.jtplugin，在「插件中心」右上角导入，打开开关并点击「榜单」。点击书名进入简听搜索。

```json
{
  "format": 3,
  "id": "example.books",
  "name": "我的书单",
  "version": "1.0.0",
  "capabilities": ["ranking"],
  "script": "function render(input, jt) { return [{id:'one',type:'book',text:'西游记',target:'西游记'}]; }"
}
```

## 评论插件 1.2.0

[书籍章评](09-chapter.md)和[书籍段评](08-paragraph.md)从 1.2.0 起支持两种数据来源：用 [`renderSource`](08-paragraph.md#读取书源评论) 处理公共引擎返回的书源评论，或用 `annotations` 提供自行采集的评论。两路共用章末入口或段尾气泡，读者可在面板内切换来源。

升级时，在支持该回调的客户端导入对应的 1.2.0 插件包，再开启插件。同 ID、同 host 且新版继续声明 `storage` 时，原有导入数据会保留。

## 晋点柿与微读

参见[晋点柿、微读的导入与绑定](15-reading-comments.md)。两个简听适配包使用 format 3 联合评论接口，需要支持 `commentHosts` 的客户端。原版轻页包用作移植源文件。

## 阅读路线

1. [架构与数据流](01-architecture.md) · [包格式](02-manifest.md) · [声明式 UI](03-ui.md) · [组件手册](04-components.md)
2. [脚本 SDK](05-sdk.md) · [授权范围](06-permissions.md)
3. [榜单](07-ranking.md) · [段评](08-paragraph.md) · [章评](09-chapter.md) · [书源](10-book-source.md) · [音乐](11-music.md) · [视频](12-video.md)
4. [生态兼容范围](13-compatibility.md) · [阅读评论插件](15-reading-comments.md)

[可编辑的单文件插件](../../plugins/)分别演示自定义榜单、书源接入、评论采集与匹配、歌单和视频选集。应用内操作以实机验证结果为准。

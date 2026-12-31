# 简听插件开发指南

轻页插件上游与宿主适配说明见[轻页插件上游](QINGYE_UPSTREAM.md)。

**JTP 1 · 包格式 `format: 3` · HarmonyOS 客户端**

榜单样式、阅读评论和书架样式都可以从一份 JSON 开始。简听负责绘制宿主页面、打开书籍和定位段落。按分类翻页、访问自己的服务或动态生成内容时，再加入 JavaScript。

## 三类插件包

| 插件包 | 能力标识 | 主要内容 | 宿主入口 |
|---|---|---|---|
| 榜单样式包 | `rankingStyle` | 全网榜单页面模板、卡片布局、主题引用和动作位置 | 插件中心 → 启用后进入榜单 |
| 评论组合包 | `paragraphComment`、`chapterComment`、`hotComment` | 段评、章评、热评的匹配、采集和分页 | 阅读器多功能菜单 → 评论 |
| 书架样式包 | `bookshelf` | 书架区域、卡片布局、进度样式和装饰 | 书架 → 书架视图 |

评论能力建议放在同一份插件包中。一个评论包同时声明三个能力，作者可以使用一套匹配逻辑和一套网络采集脚本。

## 快速开始：做一份两本书的榜单

1. 将下面的内容复制到文本编辑器，采用 UTF-8 编码，保存为 `我的书单.jtplugin`。
2. 在简听打开「插件中心」，点击右上角「本地导入」，选择文件，开启「我的书单」。
3. 回到首页，点击右上角「榜单」→「我的书单」。点击书名，简听会用 `target` 搜索已有书源。

```json
{
  "format": 3,
  "id": "example.reader.picks",
  "name": "我的书单",
  "version": "1.0.0",
  "capabilities": ["ranking"],
  "ranking": {
    "columns": 1,
    "children": [
      {"type":"book","id":"journey","text":"西游记","detail":"吴承恩","target":"西游记"},
      {"type":"book","id":"dream","text":"红楼梦","detail":"曹雪芹","target":"红楼梦"}
    ]
  }
}
```

试着把第一本书的 `text` 和 `target` 改成你喜欢的书名。保留插件 `id`，更新 `version`，再次导入并启用，即可替换原来的书单。发布另一份独立书单时，请为它指定新的插件 `id`。

## 选择要开发的功能

| 开发说明 | 能力标识 | 启用后的入口 | 完整示例 |
|---|---|---|---|
| [榜单与分类](07-ranking.md) | `ranking` | 首页右上角 → 榜单 | [古典小说精选](examples/古典小说精选.jtplugin) |
| [全网榜单样式](18-ranking-style.md) | `rankingStyle` | 插件中心 → 启用后进入榜单 | [纸页榜单样式](examples/纸页榜单样式.jtplugin) |
| [段评与原文定位](08-paragraph.md) | `paragraphComment` | 阅读正文 → 段尾气泡 | [西游记段评](examples/西游记段评.jtplugin) |
| [章评与讨论面板](09-chapter.md) | `chapterComment` | 章节末尾 → 查看全部 | [西游记章评](examples/西游记章评.jtplugin) |
| [热评与多种评论组合](16-comments.md) | `hotComment` | 章末精选 → 评论面板 → 热评 | [西游记热评](examples/西游记热评.jtplugin) |
| [书架布局与样式](17-bookshelf.md) | `bookshelf` | 书架右上角 → 书架视图 | [木纹书架](examples/木纹书架.jtplugin) |

评论组合示例可以直接复制使用。[西游记评论组合](examples/西游记评论组合.jtplugin) 同时包含三种评论能力。

**下载示例：** 打开[示例目录](examples/)，选择文件，点击 GitHub 文件页的 **Download raw file**，保留 `.jtplugin` 扩展名。示例文件均为独立单文件。请使用支持对应能力的客户端。

三个评论示例匹配书名「西游记」与目录第 1 项（`chapterIndex: 0`）。如果你的目录从序言开始，请把章序改成目标章节在目录中的位置减一。也可以改用 `chapter` 填写完整章名。段评示例指向首个非空段，请在阅读设置中开启段评。

## 开发参考

| 我想了解 | 阅读章节 |
|---|---|
| 清单字段、版本更新、单文件和 ZIP 封装 | [插件包格式](02-manifest.md) |
| 页面、按钮、卡片、颜色和跳转 | [声明式页面](03-ui.md) · [节点字典](04-components.md) |
| 读取网络数据、处理用户输入、保存设置 | [JavaScript SDK](05-sdk.md) · [能力与授权](06-permissions.md) |
| 为同一本书同时提供三种评论 | [完整组合示例](16-comments.md) · [联合采集与绑定](15-reading-comments.md) |
| 接入其他内容 | [书源](10-book-source.md) · [音乐](11-music.md) · [视频](12-video.md) |
| 区分插件包与公共书源规则 | [格式与导入入口](13-compatibility.md) · [运行架构](01-architecture.md) |

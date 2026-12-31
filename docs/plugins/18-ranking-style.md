# 18 · 全网榜单样式插件

[返回开发指南](README.md) · [下载纸页榜单样式](examples/纸页榜单样式.jtplugin)

## 能力定位

`rankingStyle` 用于设计当前全网榜单页面。榜单数据、平台、榜单分区、排序、刷新和书籍打开动作由简听提供，插件负责页面区域顺序、卡片布局、视觉参数和装饰。

插件使用 JSON 模板即可完成制作。模板由宿主原生组件渲染，当前 App 主题通过语义色引用进入模板。

## 最简清单

```json
{
  "format": 3,
  "id": "theme.ranking.paper",
  "name": "纸页榜单样式",
  "version": "1.0.0",
  "capabilities": ["rankingStyle"],
  "rankingStyle": {
    "background": "@theme.background",
    "sections": [
      {"type": "platformTabs", "style": "pill"},
      {"type": "boardTabs", "style": "compact"},
      {"type": "boardHeader", "showUpdatedAt": true, "showCount": true},
      {"type": "top", "layout": "podium", "count": 3},
      {"type": "books", "layout": "grid", "columns": 2, "card": "poster"},
      {"type": "footerActions", "actions": ["refresh", "sort", "backTop"]}
    ],
    "card": {
      "cover": "coverUrl",
      "title": "title",
      "author": "author",
      "rank": "rank",
      "rating": "rating",
      "radius": 16,
      "surface": "@theme.surface"
    }
  }
}
```

## 可用区域

| 区域类型 | 数据来源 | 主要字段 |
|---|---|---|
| `platformTabs` | 榜单平台列表 | `id`、`name`、选中状态 |
| `boardTabs` | 当前平台的榜单列表 | `id`、`title`、选中状态 |
| `boardHeader` | 当前榜单 | `title`、`fetchedAt`、`total` |
| `top` | 当前榜单前几本书 | `rank`、`title`、`coverUrl`、`author`、`rating` |
| `books` | 当前榜单完整书籍 | `rank`、`title`、`coverUrl`、`author`、`intro`、`contentType` |
| `more` | 当前榜单剩余书籍 | 宿主继续展开榜单 |
| `footerActions` | 宿主动作 | `refresh`、`sort`、`backTop` |
| `state` | 页面状态 | `loading`、`empty`、`error` |

## 书籍字段

```json
{
  "id": "book-001",
  "rank": 1,
  "title": "西游记",
  "author": "吴承恩",
  "narrator": "",
  "coverUrl": "https://example.com/cover.jpg",
  "intro": "名著简介",
  "rating": 9.8,
  "contentType": "text",
  "matchedBookId": ""
}
```

点击书籍时，宿主依据当前书籍匹配结果打开详情，或进入搜索选择页面。

## 主题引用

推荐使用语义主题字段，让样式随 App 当前主题响应。

| 引用 | 含义 |
|---|---|
| `@theme.background` | 页面背景 |
| `@theme.surface` | 卡片表面 |
| `@theme.textPrimary` | 主文字 |
| `@theme.textSecondary` | 次文字 |
| `@theme.textTertiary` | 辅助文字 |
| `@theme.brand` | 品牌色 |
| `@theme.brandSoft` | 品牌浅色 |
| `@theme.divider` | 分隔线 |
| `@theme.shadow` | 阴影色 |

颜色字段也可以写 `#RRGGBB` 或 `#AARRGGBB`。数字尺寸使用 vp 数值。

## 字段边界

`sections.type` 支持 `platformTabs`、`boardTabs`、`boardHeader`、`top`、`books`、`more`、`footerActions` 和 `state`。

`top.count` 支持 1 到 5，`books.columns` 支持 1 到 6。`footerActions.actions` 支持 `refresh`、`sort` 和 `backTop`。每种区域和每个动作只取第一次声明。多个榜单缺少 boardTabs 时，宿主补上切换入口。top 可用 podium 阶梯布局，books 和 more 默认按网格分行，list 为单列。列数取决于可用宽度。books 包含完整榜单；希望头部书籍只出现一次时使用 top + more。若同时写 books 与 more，仅渲染 books。

样式包只描述视觉与区域顺序。榜单请求、平台切换、书籍匹配、刷新和排序沿用宿主现有流程。

## 制作流程

1. 复制最简清单。
2. 调整 `sections` 的区域顺序。
3. 调整 `card` 的封面、文字、圆角、间距和背景。
4. 使用主题引用替换固定颜色。
5. 保存为 `.jtplugin`，在插件中心导入并启用。
6. 回到首页进入榜单，宿主读取已启用的榜单样式包。

静态样式包无需 JavaScript。动态榜单数据继续使用现有 `ranking` 能力，页面样式使用 `rankingStyle` 能力。

同一时间建议启用一份榜单样式包。宿主按已启用列表的首个样式包渲染页面，关闭样式包即可回到应用内置布局。

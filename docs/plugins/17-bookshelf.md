# 17 · 书架样式插件

下载或复制[木纹书架](examples/木纹书架.jtplugin)，修改 id、name 和 bookshelf，保存为 UTF-8 单文件。通过「插件中心」导入并开启，再到「书架 → 右上角 → 书架视图」选中样式。简听记住当前选择。切回网格、列表等内置视图时保存新的选择。

## 独立样式包

书架样式包只声明 `bookshelf` 能力。插件提供布局和样式字段，书籍数据与书架操作由宿主绑定。

## 最简示例

```json
{
  "format": 3,
  "id": "example.shelf.paper",
  "version": "1.0.0",
  "name": "纸页书架",
  "capabilities": ["bookshelf"],
  "bookshelf": {
    "sections": ["folders", "books"],
    "layout": "list",
    "width": 72,
    "fields": ["title", "author", "latest"],
    "progress": "bar"
  }
}
```

## 组合页面

sections 是必填数组，按顺序排列下列区域，每种区域使用一次。插件只描述布局，书籍数据由简听原生组件绑定，搜索、筛选、分组、点击打开、长按和右键菜单沿用书架操作。

| 区域 | 内容 |
|---|---|
| recent | 最近阅读横排卡片，使用阅读历史和 recentTitle |
| folders | 分组入口、名称和书籍数量 |
| groups | 分组标题及各组的横向书籍列表 |
| books | 当前筛选结果，使用 layout 布局 |
| decoration | 使用 decoration 指定的 HTTPS 装饰图片 |

## 样式字段

| 字段 | 类型与含义 |
|---|---|
| layout | grid 网格、list 列表、horizontal 横排；默认 grid |
| columns、gap | 网格列数 1–6，受窗口可用列数限制；间距默认 12 vp |
| width、ratio | 横排与列表封面宽度默认 104 vp；封面宽高比默认 0.72 |
| radius、shadow、border | 封面圆角、阴影半径、边框色 |
| background、gradient | 背景起始色、结束色；单填 background 为纯色 |
| image、decoration | 背景纹理与装饰图的 HTTPS 地址 |
| plank | 书架层板色，带高光与下缘阴影 |
| color、accent | 正文颜色、进度与角标强调色 |
| fields | 按序展示 title 书名、author 作者、latest 最新章节、progress 章节进度 |
| progress | bar 进度条、percent 百分比、badge 封面角标、none 隐藏；按章节进度计算 |
| recentTitle | 最近阅读区域标题 |
| pressScale、spring | 按压缩放比例（默认 0.96）、滚动回弹开关（默认 true） |

颜色写作 #RRGGBB 或 #AARRGGBB。尺寸使用数字。颜色字段也可以引用 `@theme.background`、`@theme.surface`、`@theme.textPrimary`、`@theme.textSecondary`、`@theme.brand`、`@theme.divider` 和 `@theme.shadow`。书架视图切换使用简听原生过渡。纯样式包提供布局数据，整套书架无需 JavaScript。

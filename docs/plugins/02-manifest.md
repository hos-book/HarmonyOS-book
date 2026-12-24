# 02 · 包格式

[返回开发指南](README.md) · [下载完整示例](examples/)

两种封装共用同一份清单，文件扩展名均为 `.jtplugin`。

- **单文件**：用 UTF-8 保存 JSON。静态榜单、阅读评论和书架样式直接填写对应字段。脚本版把 JavaScript 源码写入 `script` 字符串。
- **脚本压缩包**：把 `manifest.json` 和 `main.js` 直接放在 ZIP 根目录，再将扩展名改为 `.jtplugin`。清单填写身份、能力和授权字段，脚本写在 `main.js`。

| 字段 | 类型 | 约定 |
|---|---|---|
| format | 数字 | 固定为 3 |
| id | 字符串 | 含点号，使用 ASCII 字母、数字、点、下划线和短横线。建议反向域名 |
| name、version | 字符串 | 显示名与版本，示例 1.0.0 |
| capabilities | 字符串数组 | 至少一项，名称唯一 |
| host | 可选字符串 | 单个 HTTPS 主机名，填写域名部分 |
| commentHosts | 可选字符串数组 | 联合章评、段评插件的 HTTPS 主机列表，详见[联合评论接口](15-reading-comments.md#联合评论接口) |
| storage | 可选布尔值 | true 表示保存 jt.storage |
| script | 字符串 | 脚本插件定义 render；纯声明式单文件可省略 |
| ranking | 对象 | 静态榜单页面，优先于该能力的 render |
| annotations | 数组 | 本地评论分组，优先于评论采集脚本 |
| bookshelf | 对象 | 书架能力必填，声明原生布局与样式 |

能力名：ranking、paragraphComment、chapterComment、hotComment、bookshelf、bookSource、music、video。一个包可以声明多项。再次导入同 ID 会替换原包并关闭开关。host、commentHosts（含排列顺序）保持一致且新包声明 storage 时沿用私有数据。

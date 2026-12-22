# 02 · 包格式

两种封装共用同一份声明。单文件采用 UTF-8 JSON，script 字段保存 JavaScript 源码。ZIP 封装根目录放置 manifest.json 和 main.js，脚本取自 main.js。两者均以 .jtplugin 命名。

| 字段 | 类型 | 约定 |
|---|---|---|
| format | 数字 | 固定为 3 |
| id | 字符串 | 含点号，使用 ASCII 字母、数字、点、下划线和短横线。建议反向域名 |
| name、version | 字符串 | 显示名与版本，示例 1.0.0 |
| capabilities | 字符串数组 | 至少一项，名称唯一 |
| host | 可选字符串 | 单个 HTTPS 主机名，填写域名部分 |
| commentHosts | 可选字符串数组 | 联合章评、段评插件的 HTTPS 主机列表，详见[联合评论接口](15-reading-comments.md#联合评论接口) |
| storage | 可选布尔值 | true 表示保存 jt.storage |
| script | 字符串 | 单文件必填，定义 render |

能力名：ranking、paragraphComment、chapterComment、bookSource、music、video。一个包可以声明多项。再次导入同 ID 会替换原包并关闭开关。host、commentHosts（含排列顺序）保持一致且新包声明 storage 时沿用私有数据。

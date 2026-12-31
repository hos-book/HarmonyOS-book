# 轻页插件上游与宿主适配

轻页插件上游仓库是 `https://github.com/wip3l/qingye-plugin-reader`。上游仓库保持原样，简听只在宿主侧适配包格式、权限、版本、QuickJS 运行时和 ArkUI 页面。

## 构建插件包

在上游仓库的本地只读检出目录执行：

```text
node scripts/sync-qingye-plugin.cjs --source <qingye-plugin-reader目录> --output artifacts/plugins/qingye-reader.qyplugin
```

脚本会检查 `manifest.json`，记录上游 Git commit 到 `third_party/qingye-plugin/upstream.json`，再生成 `.qyplugin`。不会修改上游目录。

## 安装与更新

在简听插件中心导入生成的 `.qyplugin`。更新时继续使用相同的插件 `id` 导入新包。首次安装默认关闭，同 ID 更新保留开关、位置、私有存储和配置。宿主把新归档写入非活动槽位，校验主入口及声明的面板资源，再同步并重命名清单以切换槽位。清单发布失败时旧归档仍可用。启动时按清单回收未引用的槽位，旧版安装从本地归档补齐能力信息。

## 兼容清单

宿主当前识别以下字段：

- `format`，固定为 `qyplugin`
- `abi`，当前为 `qingye-host-v1`
- `minHostVersion` 和 `maxHostVersion`
- `main`
- `permissions`
- `domains`

缺少新字段的旧包继续按兼容模式安装。声明了不匹配 ABI、宿主版本范围或空入口的包会被拒绝。

## 宿主已接入的能力

- 工具和首页标签的 HTML 面板从插件包读取。页面隐藏时释放 Web 会话；返回时重新挂载。面板不能代替原生系统页面。
- `sourceManager` 需要 `source.manage`。提供书源统计、书源管理、设置与网页解析须知入口。宿主未提供安卓阅读备份恢复，点击会提示不支持。文本和批量文件导入可经过 `preprocessImportHandler`，超出处理预算或处理失败时回到原导入链。
- `contentSource` / `contentSources` 提供独立的 `qyplugin://插件ID/书源ID`，按声明的处理器分发搜索、详情、目录、正文、发现和阅读动作。仅在插件启用时参与书源列表与解析。
- 阅读器按实际打开和切章发送 `bookOpen`、`chapterChange`。读取书籍上下文、正文处理和请求重载需要 `reader.content`。处理器按 order 升序、同值按安装顺序串行执行。只缓存模块源码，脚本调用使用独立的受限 QuickJS 上下文。
- 网络请求仅支持明确允许的 HTTPS 域名及 `*.example.com` 形式的子域名。单独的 `*` 不开放任意网络访问。这里只描述简听的接入范围，其他上游接口不保证可用。

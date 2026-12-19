# 漫画图片插件

在“我的 → 模型管理”右上角导入 `漫画去水印.jtplugin`，在“漫画增强”分组点“漫画去水印”查看两个功能的说明、版本、容量和独立开关。总开关统一启停已安装功能，卸载移除已安装的全部功能。原有单个插件也会显示在该入口，沿用已有配置。

| 插件 ID | 名称 | 用途 |
| --- | --- | --- |
| `comic-watermarks` | 漫画水印清理 | 识别已收录角落水印，填充留白或恢复局部像素 |
| `edge-banners` | 包子漫画横幅去除 | 识别页首及页尾横幅，确认边界后裁切 |

## 使用

准备环境为 Python 3 和 curl。运行 `python scripts/prepare-comic-image-plugins.py` 从上游公开发行资源准备两个独立导入文件，默认输出至 `artifacts/plugins/`；`--release-base` 可指定上游发行地址的代理前缀。将 `.jtplugin` 文件传到设备，在模型管理右上角导入，导入后自动启用。算法资源由用户单独导入，应用包仅包含宿主。上游资源条款以原作者声明为准，公开分发算法包前取得作者明确授权。

## 包格式

`python scripts/package-plugins.py` 将两个组件封装为 `output/plugin-packages/v2/漫画去水印.jtplugin`。根清单的 ID 为 `comic-cleanup`，两个组件保存在 `resources/comic-watermarks.json` 和 `resources/edge-banners.json`。组件和旧版单包均采用 UTF-8 JSON，`format` 为 `1`，包含 `id`、整数 `version`、`abi`、`parameters` 和 `wasm`。ABI 为 `koma-image-v1`，参数是 JSON 字符串，WASM 使用 Base64 编码。

## 处理链路

正文原图 → 漫画水印清理 → 包子漫画横幅去除 → 着色／翻译或超分 → 显示。只运行已安装且开启的插件。水印清理与横幅去除静默处理，处理中的文字浮层与加载动画已移除。原始下载、章节目录及原图尺寸记录继续保留，派生 PNG 进入现有阅读图片缓存。横幅裁切后的显示使用输出图片的实际比例，白边识别基于处理结果。

宿主复用 ArkWeb，在本地隔离页面中通过 Web Worker 运行 WASM。固定宿主提供 `koma_image` 的尺寸、配置、RGBA 区域读取、输出创建与逐行写入接口。算法导入仅包含这些函数，宿主资源请求仅映射当前原图、已启用插件和打包脚本。离开阅读视口时终止当前任务，处理错误时显示原图。

## 来源

- 插件接口：https://github.com/honjow/Koma/blob/master/docs/image-processing-plugin-abi.md
- 上游插件：https://github.com/honjow/koma-sources/tree/master/image-rules/plugins
- 水印算法：https://github.com/honjow/koma-sources/tree/master/image-rules/plugins/watermark
- 横幅算法：https://github.com/honjow/koma-sources/tree/master/image-rules/plugins/banner
- ArkTS 指导：https://raw.gitcode.com/HarmonyOS_Skills/harmonyos-agent-skills/raw/main/02-development/arkts/hmos-arkts-knowledge-retriever/SKILL.md
- ArkUI 指导：https://raw.gitcode.com/HarmonyOS_Skills/harmonyos-agent-skills/raw/main/02-development/arkui/hmos-arkui-develop-skill/SKILL.md

## 当前交付

2026-11-26 已生成漫画水印清理 v5 与包子漫画横幅去除 v10 的独立导入包。Release SDK 26.0.0.105 的 Debug HAP 构建通过，最低 API 20、目标 API 26；旧 SLBR 原生库和专属声明已移除。ArkTS 静态检查及宿主 JavaScript 语法检查已执行，实机导入、独立开关及真实漫画处理效果待确认。

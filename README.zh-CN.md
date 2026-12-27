[English](README.md) · **简体中文**

# Flow Markdown Converter

把 PDF、Word、Excel、HTML 和图片转成 Markdown，也可以粘贴截图、网页选区或 AI 回答。转换在浏览器本地完成，原文件留在设备上。

[在线转 Markdown](https://flowreadmd.com/paste/zh/?utm_source=github&utm_medium=readme&utm_campaign=paste)

<a href="https://flowreadmd.com/paste/zh/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/cover-zh.png" width="100%" alt="Flow Markdown Converter · 在线转 Markdown"></a>

<p align="center">
  <a href="https://flowreadmd.com/paste/zh/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/web-zh.svg" width="190" alt="在线转 Markdown"></a>
  &nbsp;
  <a href="https://apps.apple.com/app/id6823574802?pt=129406481&amp;ct=github_paste&amp;mt=12"><img src="media/mac-zh.svg" width="190" alt="下载 Mac 版"></a>
</p>

## 用示例试转

打开下方页面，点「试转示例」即可对照结果。也可以下载原件，自己拖入转换。

| 在线工具 | 示例原件 | 转换效果 |
| --- | --- | --- |
| [PDF 转 Markdown](https://flowreadmd.com/paste/zh/pdf-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [PDF](examples/trail-zh.pdf) | 读取文字层，保留扫描页图像。 |
| [Word 转 Markdown](https://flowreadmd.com/paste/zh/word-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [DOCX](examples/trail-zh.docx) | 查看表格和随文档下载的图片。 |
| [图片转 Markdown](https://flowreadmd.com/paste/zh/image-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [PNG](examples/trail-zh.png) | 尝试本地识字，原图一并保留。 |

![行程表转换结果，左边是 Markdown，右边是表格和配图](media/result-zh.png)

## 直接打开文件

| 输入 | 得到的内容 |
| --- | --- |
| PDF | 读取文字层，扫描页保留页图。复杂栏位、表格、公式或阅读顺序可能有偏差 |
| DOCX | 标题、列表、表格、链接和可读取的内嵌图片 |
| XLSX、CSV、TSV | 工作表与表格，保留文本和可用的缓存值，不执行公式 |
| HTML、HTM、URL、Webloc | 本地网页正文或书签，使用可验证的文件内信息还原来源和相对链接。Webloc 仅支持 XML |
| PNG、JPEG、WebP | 尝试本地识字，识别不全也保留原图 |
| TXT、MD、Markdown | 文字或 Markdown 源码 |

一次最多选择 12 份文件，按顺序合成一份 Markdown。成功的文件可以直接使用，失败的文件单独列出。没有配图时下载 .md，有配图时下载包含 note.md 和 assets 的 ZIP。复制按钮只复制编辑框内的文字，跨设备保留配图请使用 ZIP。

图片和每份 PDF 的前 5 个扫描页会尝试识别简体中文与英文。首次使用时浏览器按需从本站加载识别资源。加载失败、超时或置信度过低时保留图片，无需先校对。单文件上限 32 MiB，文本类上限 4 MiB，PDF 最多 120 页，批量输入合计最多 64 MiB。解析时另有限额。请用新版浏览器打开，旧版 DOC、XLS 请先另存为 DOCX、XLSX。

## 如何把 ChatGPT 回答转成 Markdown？

选中回答正文并复制，在 Flow Markdown Converter 按 **⌘V** 或 **Ctrl+V**。转换后可直接复制结果或下载 .md 文件。若来源的复制按钮只提供纯文本，可以改为直接选中正文复制。已丢失的格式无法从纯文本恢复。

## 网页或 Word 表格转换示例

复制一个两列的表格，或点击「表格」示例。下方是转换后的 Markdown。

```markdown
| 路线 | 距离 |
| --- | --- |
| 环湖 | 6 km |
| 穿林 | 4 km |
```

也可以拖入整份 DOCX。若只需要一段内容，选中后复制粘贴即可。

[查看可复现的 HTML → Markdown 示例](examples/README.md)：包含输入片段、实际转换结果和本地验证命令。

浏览器拒绝读取剪贴板时，仍可用键盘粘贴。预览默认跳过远程图片。页面不保存剪贴板正文，系统剪贴板历史和下载文件由设备管理。

## 本地运行

准备 Dart 3.13、Node.js 22、npm 和 Python 3，执行以下命令。

```sh
dart pub get
npm ci
npm run build
python3 -m http.server 8081 --bind 127.0.0.1 --directory dist
```

[打开本地页面](http://127.0.0.1:8081/zh/)，选择示例即可体验。部署时只发布 `dist/` 到 HTTPS 静态站点。安装 Google Chrome 后运行 `npm test`。

构建会生成 16 种语言的静态页面、互相指向的 hreflang 链接和 sitemap.xml。根目录根据浏览器语言显示，直接访问 `/zh/` 或 `/ja/` 可固定语言。部署前将 `SITE_URL` 设置为以斜杠结尾的正式网址，默认为 `https://flowreadmd.com/paste/`。

独立构建包含分栏预览。如需完整阅读器，可在同级目录先构建 [Flow Reader](https://github.com/flowreadmd/markdown-reader)，或将 `READER_DIST` 指向它的构建目录，再构建 Paste。两页在同源窗口之间直接传递正文。

常用这个流程？在 Mac 上复制后按 **⇧⌘V**，用 [Flow Mac 版](https://apps.apple.com/cn/app/id6823574802?pt=129406481&ct=github_paste&mt=12) 直接收藏进本地笔记库。

[MIT](LICENSE) · [许可说明](NOTICE.md)

[Flow Reader](https://github.com/flowreadmd/markdown-reader) · [Flow](https://github.com/flowreadmd)

[反馈问题](https://github.com/flowreadmd/paste-to-markdown/issues/new?template=bug_report.yml) · [参与贡献](CONTRIBUTING.zh-CN.md)

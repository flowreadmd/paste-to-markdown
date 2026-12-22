[English](README.md) · **简体中文**

# Flow Paste · 网页、表格和 AI 回答在线转 Markdown

从 ChatGPT、Claude、Gemini、网页或 Word 复制带格式的内容。Flow Paste 在浏览器里将剪贴板中的 HTML 转成可编辑的 Markdown，支持 16 种界面语言。

[在线转 Markdown](https://flowreadmd.com/paste/zh/?utm_source=github&utm_medium=readme&utm_campaign=paste)

<a href="https://flowreadmd.com/paste/zh/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/cover-zh.png" width="100%" alt="Flow Paste · 在线转 Markdown"></a>

<p align="center">
  <a href="https://flowreadmd.com/paste/zh/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/web-zh.svg" width="190" alt="在线转 Markdown"></a>
  &nbsp;
  <a href="https://apps.apple.com/app/id6823574802?pt=129406481&amp;ct=github_paste&amp;mt=12"><img src="media/mac-zh.svg" width="190" alt="下载 Mac 版"></a>
</p>

## 如何把 ChatGPT 回答转成 Markdown？

选中回答正文并复制，在 Flow Paste 按 **⌘V** 或 **Ctrl+V**。对照预览检查标题、列表和代码，再复制结果或下载 .md 文件。若来源的复制按钮只提供纯文本，可以改为直接选中正文复制。已丢失的格式无法从纯文本恢复。

## 网页或 Word 表格转换示例

复制一个两列的表格，或点击「表格」示例。下方是转换后的 Markdown。

```markdown
| 路线 | 距离 |
| --- | --- |
| 环湖 | 6 km |
| 穿林 | 4 km |
```

转换对象是剪贴板内容。请先在 Word 里选中所需部分，无需上传 .docx 文件。

[查看可复现的 HTML → Markdown 示例](examples/README.md)：包含输入片段、实际转换结果和本地验证命令。

![源码和阅读预览](media/result-zh.png)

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

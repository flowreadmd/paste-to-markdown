**English** · [简体中文](README.zh-CN.md)

# Flow Paste · HTML to Markdown converter

Copy formatted text from ChatGPT, Claude, Gemini, a web page or Word. Flow Paste converts the HTML on your clipboard to editable Markdown in your browser. It supports 16 interface languages.

[Convert to Markdown online](https://flowreadmd.com/paste/en/?utm_source=github&utm_medium=readme&utm_campaign=paste)

<a href="https://flowreadmd.com/paste/en/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/cover-en.png" width="100%" alt="Flow Paste · Try Flow Paste"></a>

<p align="center">
  <a href="https://flowreadmd.com/paste/en/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/web-en.svg" width="190" alt="Try Flow Paste"></a>
  &nbsp;
  <a href="https://apps.apple.com/app/id6823574802?pt=129406481&amp;ct=github_paste&amp;mt=12"><img src="media/mac-en.svg" width="190" alt="Get Flow for Mac"></a>
</p>

## How do I convert a ChatGPT answer to Markdown?

Select the answer and copy it. Paste into Flow Paste with **⌘V** or **Ctrl+V**, compare the preview with the original, then copy the Markdown or download a .md file. If a chat app’s copy button returns plain text, select the formatted answer directly. Formatting lost before pasting cannot be recovered.

## Convert a web or Word table to Markdown

Copy a two-column table or choose the **Table** example. The Markdown looks like this.

```markdown
| Route | Distance |
| --- | --- |
| Lake | 6 km |
| Forest | 4 km |
```

Flow Paste reads clipboard content. Select the cells in Word first. No .docx upload is needed.

See the [reproducible HTML → Markdown example](examples/README.md) for an input fragment, actual parser output and a local verification command.

![Markdown editor and reading preview](media/result-en.png)

The clipboard button needs browser permission. Keyboard paste still works when permission is denied. The preview skips remote images. Clipboard contents are not saved by the page. System clipboard history and downloaded files are controlled by your device.

## Run locally

Use Dart 3.13, Node.js 22, npm and Python 3.

```sh
dart pub get
npm ci
npm run build
python3 -m http.server 8081 --bind 127.0.0.1 --directory dist
```

[Open Flow Paste](http://127.0.0.1:8081/) and choose a sample. Serve only the generated `dist/` folder over HTTPS. Run `npm test` with Google Chrome installed.

The build generates 16 localized pages, hreflang links and sitemap.xml. The root follows the browser language. Use `/en/` or `/ja/` to choose a language directly. Set `SITE_URL` to the public base URL with a trailing slash before building. It defaults to `https://flowreadmd.com/paste/`.

For the optional full-screen reading view, build [Flow Reader](https://github.com/flowreadmd/markdown-reader) alongside this repository, or set `READER_DIST` to its built directory before building Paste. The integration sends text directly to the embedded same-origin page. Standalone builds retain the split preview.

## Save notes on Mac

Copy an answer, then press **⇧⌘V** in [Flow for Mac](https://apps.apple.com/app/id6823574802?pt=129406481&ct=github_paste&mt=12) to keep it in a local library.

[MIT](LICENSE) · [Notices](NOTICE.md)

[Flow Reader](https://github.com/flowreadmd/markdown-reader) · [Flow](https://github.com/flowreadmd)

[Report a bug](https://github.com/flowreadmd/paste-to-markdown/issues/new?template=bug_report.yml) · [Contribute](CONTRIBUTING.md)

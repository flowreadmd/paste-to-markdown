**English** · [简体中文](README.zh-CN.md)

# Flow Markdown Converter

Convert PDF, Word, Excel, HTML and images to Markdown in your browser. Drop a file or paste a screenshot, web selection or AI answer. Your files stay on your device.

[Convert to Markdown online](https://flowreadmd.com/paste/en/?utm_source=github&utm_medium=readme&utm_campaign=paste)

<a href="https://flowreadmd.com/paste/en/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/cover-en.png" width="100%" alt="Flow Markdown Converter · Try Flow Markdown Converter"></a>

<p align="center">
  <a href="https://flowreadmd.com/paste/en/?utm_source=github&amp;utm_medium=readme&amp;utm_campaign=paste"><img src="media/web-en.svg" width="190" alt="Try Flow Markdown Converter"></a>
  &nbsp;
  <a href="https://apps.apple.com/app/id6823574802?pt=129406481&amp;ct=github_paste&amp;mt=12"><img src="media/mac-en.svg" width="190" alt="Get Flow for Mac"></a>
</p>

## Try a real file

Open a converter and choose **Try this file**. You can also download the source and drop it into the browser.

| Online tool | Source file | What to check |
| --- | --- | --- |
| [PDF to Markdown](https://flowreadmd.com/paste/en/pdf-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [PDF](examples/trail-en.pdf) | Extract text and keep scans as page images. |
| [Word to Markdown](https://flowreadmd.com/paste/en/word-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [DOCX](examples/trail-en.docx) | Check the table and download the illustration with the note. |
| [Image to Markdown](https://flowreadmd.com/paste/en/image-to-markdown/?utm_source=github&utm_medium=readme&utm_campaign=converter) | [PNG](examples/trail-en.png) | Try local OCR with the original screenshot attached. |

![The DOCX sample converted to Markdown with a table and an illustration](media/result-en.png)

## Drop files to convert

| Input | Output |
| --- | --- |
| PDF | Text in reading order where possible. Image-only pages stay attached. Columns, tables and equations can lose structure. |
| DOCX | Headings, lists, tables, links and supported embedded images. |
| XLSX, CSV, TSV | Worksheets and tables. Uses available cached values without executing formulas. |
| HTML, HTM, URL, Webloc | Local article or bookmark. Resolves relative links from available page metadata. Webloc requires XML. |
| PNG, JPEG, WebP | Local text recognition with the original picture attached. |
| TXT, MD, Markdown | Text or Markdown source. |

Select up to 12 files to combine them in order. If some fail, the rest remain available. Text downloads as .md. Downloads with pictures include note.md and assets in a ZIP. Copy takes the editor text only. Use the ZIP to move pictures with the note.

The browser attempts English and Simplified Chinese OCR on pictures and up to five scanned pages per PDF. It loads recognition files from this site on demand. Missing resources, low confidence or a timeout leave the picture in place. Limits include 32 MiB per file, 4 MiB for text formats, 120 pages per PDF and 64 MiB per batch. Additional memory and parser limits apply. Use a recent browser. Convert legacy DOC and XLS to DOCX and XLSX first.

## How do I convert a ChatGPT answer to Markdown?

Select the answer and copy it. Paste into the converter with **⌘V** or **Ctrl+V**, then copy the Markdown or download a .md file. If a chat app’s copy button returns plain text, select the formatted answer directly. Formatting lost before pasting cannot be recovered.

## Convert a web or Word table to Markdown

Copy a two-column table or choose the **Table** example. The Markdown looks like this.

```markdown
| Route | Distance |
| --- | --- |
| Lake | 6 km |
| Forest | 4 km |
```

Drop a whole DOCX file, or select and paste just the cells you need.

See the [reproducible HTML → Markdown example](examples/README.md) for an input fragment, actual parser output and a local verification command.

The clipboard button needs browser permission. Keyboard paste still works when permission is denied. The preview skips remote images. Clipboard contents are not saved by the page. System clipboard history and downloaded files are controlled by your device.

## Run locally

Use Dart 3.13, Node.js 22, npm and Python 3.

```sh
dart pub get
npm ci
npm run build
python3 -m http.server 8081 --bind 127.0.0.1 --directory dist
```

[Open Flow Markdown Converter](http://127.0.0.1:8081/) and choose a sample. Serve only the generated `dist/` folder over HTTPS. Run `npm test` with Google Chrome installed.

The build generates 16 localized tool pages, six English and Chinese file guides, hreflang links and sitemap.xml. The root follows the browser language. Use `/en/` or `/ja/` to choose a language directly. Set `SITE_URL` to the public base URL with a trailing slash before building. It defaults to `https://flowreadmd.com/paste/`.

For the optional full-screen reading view, build [Flow Reader](https://github.com/flowreadmd/markdown-reader) alongside this repository, or set `READER_DIST` to its built directory before building Paste. The integration sends text directly to the embedded same-origin page. Standalone builds retain the split preview.

## Save notes on Mac

Copy an answer, then press **⇧⌘V** in [Flow for Mac](https://apps.apple.com/app/id6823574802?pt=129406481&ct=github_paste&mt=12) to keep it in a local library.

[MIT](LICENSE) · [Notices](NOTICE.md)

[Flow Reader](https://github.com/flowreadmd/markdown-reader) · [Flow](https://github.com/flowreadmd)

[Report a bug](https://github.com/flowreadmd/paste-to-markdown/issues/new?template=bug_report.yml) · [Contribute](CONTRIBUTING.md)

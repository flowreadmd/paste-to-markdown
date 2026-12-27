**English** · [简体中文](CONTRIBUTING.zh-CN.md)

# Contributing to Flow Markdown Converter

Use the [bug report form](https://github.com/flowreadmd/paste-to-markdown/issues/new?template=bug_report.yml) for a reproducible conversion or browser problem. For a proposed feature, open an issue describing the task before building it.

## Where changes belong

| Area | Source |
| --- | --- |
| HTML/plain-text conversion | `lib/src/`; public API in `lib/dunote_parser.dart` |
| Browser bridge | `web/bridge.dart`: `purifyHtml` / `purifyPlainText` → `flowConvert(html, text)` |
| Clipboard, editor, preview, copy/download | `web/app.js`, `web/index.html`, `web/style.css` |
| Interface translations | `web/locales.js` |
| Dart-to-JS and static pages | `scripts/build.mjs`, `scripts/pages.mjs` |

The build compiles `web/bridge.dart` to `.dart_tool/engine.js`, then copies it and the Web sources into `dist/`. Edit the source, not `dist/` or the generated engine. The optional Reader integration comes from a sibling build; it is not a second parser.

## Verify a change

Follow [local setup](README.md#run-locally) first. With dependencies already resolved:

```sh
dart --packages=.dart_tool/package_config.json examples/verify.dart
npm run build
npm test
```

The first command calls the real Dart API and compares the [checked-in example](examples/README.md). `npm test` runs `test/*.test.mjs`; the browser checks require Google Chrome and built `dist/`. Existing parity checks compare six HTML fragments between Dart and the compiled browser bridge. Keep lockfiles unchanged unless a dependency change is intentional.

For parser fixes, add a small failing input/output case. For clipboard or preview changes, also check keyboard paste, permission-denied fallback, copy/download, and a narrow window. Say which checks ran and what still needs manual verification.

## Share a safe reproduction

Use synthetic text and a minimal HTML fragment. Preserve the relevant tags, classes, styles and table structure, but remove names, private links, document contents, cookies and tokens. Include the source application, browser/OS, whether you selected text or used a copy button, expected Markdown, actual Markdown and any visible error.

The parser cannot restore rich formatting that the source already removed from plain text. Report whether the clipboard contained HTML when known; do not upload an entire private document to demonstrate a small problem.

import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, rmSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

execFileSync('dart', ['compile', 'js', '-O2', '--no-source-maps', 'web/bridge.dart', '-o', '.dart_tool/engine.js'], {stdio:'inherit'});
rmSync('dist', {recursive:true, force:true});
mkdirSync('dist/licenses', {recursive:true});
for (const name of ['mark.svg','guides.js','locales.js','app.js','recognize.js','style.css','favicon.png']) cpSync('web/'+name, 'dist/'+name);
cpSync('.dart_tool/engine.js','dist/engine.js');
cpSync('node_modules/marked/marked.min.js','dist/marked.js');
cpSync('node_modules/dompurify/dist/purify.min.js','dist/purify.js');
cpSync('node_modules/dompurify/LICENSE','dist/licenses/DOMPurify.txt');
cpSync('node_modules/marked/LICENSE.md','dist/licenses/Marked.md');
cpSync('LICENSE','dist/LICENSE');
const packages = JSON.parse(readFileSync('.dart_tool/package_config.json')).packages;
for (const name of ['html','csslib','source_span','collection','path','term_glyph']) {
  const dep = packages.find(item => item.name === name);
  if (dep) cpSync(new URL('LICENSE', dep.rootUri + '/'), 'dist/licenses/'+name+'.txt');
}
const reader = resolve(process.env.READER_DIST || '../markdown-reader/dist');
const integrated = existsSync(reader + '/paste-preview.js');
if (integrated) cpSync(reader, 'dist/reader', {recursive:true});
writeFileSync('dist/config.js', 'export const integrated = ' + integrated + ';\n');
console.log(integrated ? 'Bundled Flow Reader' : 'Standalone Markdown preview');
cpSync('UNICODE-LICENSE.txt','dist/licenses/Unicode.txt');
cpSync('NOTICE.md','dist/NOTICE.md');
await import('./documents.mjs');
await import('./ocr.mjs');
await import('./pages.mjs');

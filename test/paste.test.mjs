import { execFileSync } from 'node:child_process';
import { chromium } from 'playwright-core';
import { strict as assert } from 'node:assert';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';

import { languages } from '../web/locales.js';

const types = { '.svg':'image/svg+xml', '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.css': 'text/css', '.woff2': 'font/woff2', '.png': 'image/png' };
const server = createServer(async (req, res) => {
  const path = new URL(req.url, 'http://localhost').pathname;
  const file = resolve('dist', '.' + (path.endsWith('/') ? path + 'index.html' : path));
  try {
    assert.ok(file.startsWith(resolve('dist') + sep));
    const data = await readFile(file);
    res.writeHead(200, { 'Content-Type': types[extname(file)] || 'text/plain' });
    res.end(data);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise(done => server.listen(0, '127.0.0.1', done));
const base = 'http://127.0.0.1:' + server.address().port;
let browser;
try {
  browser = await chromium.launch({ channel: 'chrome' });
  const page = await browser.newPage({ locale: 'en-US' });
  page.setDefaultTimeout(20000);
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('response', r => { if (r.status() >= 400) errors.push(r.url()); });
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.route('**/*', route => {
    if (route.request().url().startsWith(base + '/')) return route.continue();
    errors.push(route.request().url());
    return route.abort();
  });
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'clipboard', {value: {
      read: async () => [{types:['text/plain'], getType:async () => new Blob(['# Local clipboard'])}],
      writeText: async text => { window.copied = text; }
    }});
  });
  await page.goto(base + '/?lang=en');
  const native = JSON.parse(execFileSync('dart', ['test/parity.dart'], {encoding:'utf8'}));
  for (const [html, expected] of Object.entries(native)) {
    assert.equal(await page.evaluate(h => window.flowConvert(h, '').markdown, html), expected);
  }
  console.log('PASS Dart and browser agree on six HTML samples');
  if (process.env.PREVIEW) await page.screenshot({path:'media/paste-en.png'});
  await page.click('#answer');
  await page.waitForSelector('#preview strong');
  if (process.env.PREVIEW) await page.screenshot({path:'media/result-en.png'});
  await page.click('#clear');
  await page.click('#paste');
  await page.waitForSelector('#preview h1');
  await page.click('#copy');
  assert.equal((await page.evaluate(() => window.copied)).trim(), '# Local clipboard');
  console.log('PASS clipboard controls (simulated clipboard)');
  await page.goto(base + '/?lang=zh');
  page.setDefaultTimeout(4500);
  if (process.env.PREVIEW) await page.screenshot({path:'media/paste-zh.png'});
  await page.click('#answer');
  await page.waitForSelector('#preview strong');
  assert.match(await page.inputValue('#editor'), /\*\*从一个问题开始\*\*/);
  if (process.env.PREVIEW) await page.screenshot({path:'media/result-zh.png'});
  await page.click('#clear');
  await page.click('#table');
  await page.waitForSelector('#preview table');
  const before = await page.inputValue('#editor');
  await page.selectOption('#lang','en');
  assert.equal(await page.inputValue('#editor'),before);
  assert.equal(page.url(),base+'/en/');
  await page.click('#clear');

  await page.click('#theme');
  await page.click('#article');
  await page.waitForSelector('#preview blockquote');
  await page.click('#clear');
  await page.click('#theme');
  console.log('PASS localized HTML samples');
  await page.evaluate(() => {
    const data = new DataTransfer();
    data.setData('text/html','<h1>Alpha</h1><p>Hello <strong>world</strong></p>');
    data.setData('text/plain','fallback');
    document.dispatchEvent(new ClipboardEvent('paste',{clipboardData:data}));
  });
  await page.waitForSelector('#preview h1');
  assert.match(await page.inputValue('#editor'), /\*\*world\*\*/);
  await page.fill('#editor', '# Beta\n\n![image](https://example.invalid/x)\n\n<script>bad()</script>');
  assert.equal(await page.textContent('#preview h1'),'Beta');
  assert.equal(await page.locator('#preview img, #preview script').count(),0);
  console.log('PASS rich paste, live editing, remote resource suppression');
  if (await page.isVisible('#expand')) {
    await page.click('#expand');
    const h1 = page.frameLocator('iframe').locator('.markdown-body h1');
    await h1.waitFor({state:'visible'});
    assert.equal(await h1.innerText(),'Beta');
    assert.equal(await page.frameLocator('iframe').locator('html').getAttribute('lang'),'en');
    assert.ok(!page.frames().some(f => f.url().includes('Beta')));
    await page.click('#back');
    console.log('PASS same-origin Reader handoff');
  }
  await page.fill('#editor','# Saved note');
  const pending = page.waitForEvent('download');
  await page.click('#save');
  const download = await pending;
  assert.equal(await readFile(await download.path(),'utf8'),'# Saved note');
  await page.click('#clear');
  await page.setViewportSize({width:375,height:812});
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
  await page.fill('#input','## Plain text');
  await page.waitForSelector('#preview h2');
  const sitemap = await readFile('dist/sitemap.xml','utf8');
  const codes = Object.keys(languages);
  assert.equal(codes.length,16);
  for (const code of codes) {
    const html = await readFile('dist/'+code+'/index.html','utf8');
    assert.ok(html.includes('<html lang="'+code+'">') && html.includes(languages[code].title));
    assert.ok(!html.includes('{{') && sitemap.includes('/'+code+'/</loc>'));
    assert.equal(html.match(/hreflang=/g).length,codes.length+1);
    await page.goto(base+'/'+code+'/');
    assert.equal(await page.inputValue('#lang'),code);
    assert.equal(new URL(await page.getAttribute('#readerLink','href')).pathname,'/reader/'+code+'/');
    assert.equal(JSON.parse(await page.textContent('[type="application/ld+json"]')).inLanguage,code);
    assert.ok(await page.locator('[property="og:image"]').count());
    assert.equal(await page.textContent('#lead'),languages[code].lead);
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),code);
    await page.click('#answer');
    await page.waitForSelector('#preview strong');
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),code+' result');
  }
  console.log('PASS 16 locales, SEO and mobile previews');
  assert.deepEqual(errors,[]);
  console.log('PASS clean download, reset, phone layout, plain text');
} finally {
  await browser?.close();
  server.close();
}

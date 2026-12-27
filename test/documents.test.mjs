import { strict as assert } from 'node:assert';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { resolve, sep } from 'node:path';
import { test } from 'node:test';
import { chromium } from 'playwright-core';
import { zipSync, strToU8, unzipSync, strFromU8 } from 'fflate';

const tiny = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwAFFAIBeHz0hwAAAABJRU5ErkJggg==';
const png = Uint8Array.from(Buffer.from(tiny,'base64'));
function office(parts) {
  const files = {'[Content_Types].xml':strToU8('<Types/>')};
  for (const [name,data] of Object.entries(parts)) {
    files[name] = typeof data === 'string' ? strToU8(data) : data;
  }
  return zipSync(files);
}

const word = office({
  '[Content_Types].xml': '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'+
    '<Default Extension="png" ContentType="image/png"/></Types>',
  'word/document.xml':`<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
    xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"
    xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
    xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    <w:body><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>River notes</w:t></w:r></w:p>
    <w:p><w:r><w:drawing><wp:inline><a:graphic><a:graphicData><pic:pic>
    <pic:blipFill><a:blip r:embed="rId4"/></pic:blipFill>
    </pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
    </w:body></w:document>`,
  'word/_rels/document.xml.rels':`<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/test.png"/>
    </Relationships>`,
  'word/media/test.png':png
});

const excel = office({
  'xl/workbook.xml':`<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    <sheets><sheet name="North" r:id="one"/><sheet name="Hidden" state="hidden" r:id="two"/></sheets></workbook>`,
  'xl/_rels/workbook.xml.rels':'<Relationships><Relationship Id="one" Target="worksheets/north.xml"/></Relationships>',
  'xl/sharedStrings.xml':'<sst><si><t>Stop</t></si><si><r><t>Is</t></r><r><t>land</t></r></si></sst>',
  'xl/styles.xml':'<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>',
  'xl/worksheets/north.xml':`<worksheet><sheetData>
    <row><c r="A1" t="s"><v>0</v></c><c r="C1" t="inlineStr"><is><t>Arrival</t></is></c></row>
    <row><c r="A2" t="s"><v>1</v></c><c r="C2" s="1"><v>43831</v></c></row>
    <row hidden="1"><c r="A3"><v>999</v></c></row>
    <row><c r="A4"><f>A3+A3</f><v>1998</v></c></row></sheetData></worksheet>`
});

// A ToUnicode map avoids relying on CJK fonts being installed on the CI host.
function radicalPdf() {
  const stream = text => '<< /Length '+text.length+' >>\nstream\n'+text+'\nendstream';
  const parts = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R /Resources << /Font << /F 5 0 R >> >> >>',
    stream('BT /F 18 Tf 24 70 Td (ABCD) Tj ET'),
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /ToUnicode 6 0 R >>',
    stream('begincmap\n1 begincodespacerange\n<00> <FF>\nendcodespacerange\n'+
      '4 beginbfchar\n<41> <2F83>\n<42> <2F17>\n<43> <2F54>\n<44> <FF11>\nendbfchar\nendcmap')
  ];
  let text = '%PDF-1.4\n';
  let offsets = '0000000000 65535 f \n';
  parts.forEach((part,i) => {
    offsets += String(text.length).padStart(10,'0')+' 00000 n \n';
    text += (i+1)+' 0 obj\n'+part+'\nendobj\n';
  });
  return text+'xref\n0 7\n'+offsets+'trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n'+text.length+'\n%%EOF';
}

test('local documents, source handling, page fallback and ZIP', async t => {
  const server = createServer(async (req,res) => {
    const path = new URL(req.url, 'http://localhost').pathname;
    if (path === '/paste/zh/') {
      res.writeHead(200, {'Content-Type':'text/html', 'Content-Security-Policy':
        "default-src 'self'; img-src 'self' blob: data:; object-src 'none'; base-uri 'none'"});
      return res.end('<!doctype html><script src="../engine.js"></script>');
    }
    try {
      const file = resolve('dist','.'+path.slice('/paste'.length));
      assert.ok(path.startsWith('/paste/') && file.startsWith(resolve('dist')+sep));
      const data = await readFile(file);
      res.writeHead(200, {'Content-Type':file.endsWith('.js') ? 'text/javascript':'application/octet-stream'});
      res.end(data);
    } catch { res.writeHead(404).end(); }
  });
  await new Promise(done => server.listen(0,'127.0.0.1',done));
  t.after(() => server.close());
  const base = 'http://127.0.0.1:'+server.address().port;
  const browser = await chromium.launch({channel:'chrome'});
  t.after(() => browser.close());
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.route('**/*', route => {
    if (route.request().url().startsWith(base+'/paste/')) return route.continue();
    errors.push(route.request().url());
    return route.abort();
  });
  await page.goto(base+'/paste/zh/');
  await page.evaluate(async () => { window.parser = await import('../documents.js'); });
  const read = (name, data, config = {}) => page.evaluate(async ([name,raw,config]) => {
    const controller = new AbortController();
    const progress = [];
    if (config.abort) controller.abort();
    try {
      const file = new File([typeof raw === 'string' ? raw : Uint8Array.from(raw)],name);
      const result = await window.parser.convertFile(file, {
        signal:controller.signal,
        onProgress(n,total) {
          progress.push([n,total]);
          if (config.cancelPage) controller.abort();
        }
      });
      const {markdown,assets,partial,source} = result;
      const zip = config.pack ? [...window.parser.pack(markdown,assets)] : null;
      return {markdown, assets:[...assets.keys()], partial, source, progress, zip};
    } catch(e) {
      return {error:e.name === 'AbortError' ? e.name : e.message};
    }
  }, [name,typeof data === 'string' ? data : [...data],config]);

  await t.test('Word embeds only the local asset and downloads a round-trip ZIP', async () => {
    const result = await read('river.DOCX',word,{pack:true});
    assert.ok(!result.error,result.error);
    assert.match(result.markdown,/\*\*River notes\*\*/);
    assert.match(result.markdown,/!\[.*\]\(assets\/figure-1\.png\)/);
    const files = unzipSync(Uint8Array.from(result.zip));
    assert.equal(strFromU8(files['note.md']), result.markdown);
    assert.deepEqual(files['assets/figure-1.png'], png);
  });

  await t.test('CSV and Excel retain sparse columns, strings, displayed dates and cached values',async () => {
    const sheet = await read('north.xlsx', excel);
    assert.equal(sheet.markdown,'## North\n\n| Stop |  | Arrival |\n| --- | --- | --- |\n'+
      '| Island |  | 2020-01-01 |\n| 1998 |  |  |');
    const csv = await read('sample.csv','N,Label\n007,"quiet, water"\n008,a|b\n009');
    assert.match(csv.markdown,/007 \| quiet, water/);
    assert.ok(csv.markdown.includes('a\\|b'));
    assert.equal(csv.partial,true);
    assert.equal((await read('sample.tsv','甲\t乙\n1\t2')).markdown,'| 甲 | 乙 |\n| --- | --- |\n| 1 | 2 |');
  });

  await t.test('saved web pages use page metadata, not an arbitrary link, without network requests',async () => {
    const html = `<base href="https://example.org/items/"><link rel="canonical" href="../page?q=7#saved">
      <nav>Not part of it</nav><article><h1>River</h1><a href="./here?q=1#go">Map</a>
      <a href="https://example.org/?token=bad">Short link</a>
      <script>document.title="Oops"</script><img src="https://example.org/outside" alt="shore">
      <img src="data:image/png;base64,${tiny}" alt="local"></article><article>Second</article>`;
    const result = await read('story.HTML',html);
    assert.equal(result.source,'https://example.org/page?q=7#saved');
    assert.ok(result.markdown.includes('[Map](https://example.org/items/here?q=1#go)'));
    assert.match(result.markdown,/Second/);
    assert.doesNotMatch(result.markdown,/Not part|token|Oops|data:image/);
    assert.deepEqual(result.assets,['assets/figure-1.png']);
    assert.equal((await read('fragment.htm','<a href="https://example.org/">Link</a>')).source,'');
    assert.equal((await read('map.url','[InternetShortcut]\nURL=https://example.org/#p')).markdown,'<https://example.org/#p>');
    assert.equal((await read('map.webloc','<plist><dict><key>URL</key><string>https://example.org/</string></dict></plist>')).source,'https://example.org/');
  });

  await t.test('local HTML source hints, form text and legacy delimited exports', async () => {
    const html = `<!-- saved from url=(0025)https://example.org/a/doc -->
      <div role="main"><form><h2>Review</h2><p>Instructions</p><input value="secret"></form></div>
      <main><a href="path#go">Map</a><div hidden>hidden text</div><div style="display:none">legacy hidden text</div>
      <picture><source srcset="photo.png 2x"><img alt="photo"></picture></main>`;
    const result = await read('report.htm',html);
    assert.equal(result.source,'https://example.org/a/doc');
    assert.match(result.markdown,/Review[\s\S]+Instructions/);
    assert.ok(result.markdown.includes('[Map](https://example.org/a/path#go)'));
    assert.ok(result.markdown.includes('![photo](https://example.org/a/photo.png)'));
    assert.doesNotMatch(result.markdown,/secret|hidden text/);
    const gb = Uint8Array.from([0xd6,0xd0,0xce,0xc4,44,65,10,49,44,50]);
    assert.equal((await read('text.csv',gb)).markdown,'| 中文 | A |\n| --- | --- |\n| 1 | 2 |');
  });

  await t.test('PDF text and image-only page stay in source order, with cancellation', async () => {
    const print = await browser.newPage();
    await print.setContent('<h1>River notes</h1><p>Walk to the pier.</p>'+
      '<div style="break-before:page;width:130px;height:70px;background:#457"></div>');
    const pdf = await print.pdf({printBackground:true});
    await print.close();
    const output = await read('map.pdf',pdf);
    assert.ok(!output.error,output.error);
    assert.match(output.markdown,/River notes[\s\S]*Walk to the pier[\s\S]*assets\/page-2\.jpg/);
    assert.deepEqual(output.assets,['assets/page-2.jpg']);
    assert.deepEqual(output.progress,[[1,2],[2,2]]);
    assert.equal((await read('map.pdf',pdf,{cancelPage:true})).error,'AbortError');
  });

  await t.test('searchable CJK radicals without rewriting full-width digits', async () => {
    assert.equal((await read('search.pdf',radicalPdf())).markdown,'自十水１');
  });

  await t.test('original pictures and Markdown stay intact',async () => {
    const image = await read('shot.png',png,{pack:true});
    assert.deepEqual(unzipSync(Uint8Array.from(image.zip))['assets/figure-1.png'], png);
    const source = '# Notes\n\n- [ ] read\n';
    assert.equal((await read('todo.md',source)).markdown,source);
    assert.equal((await read('memo.txt',Buffer.from('\ufeffHello','utf16le'))).markdown.trim(),'Hello');
  });

  await t.test('invalid, unsupported, oversized, cancelled or empty inputs',async () => {
    for (const [file,input,code] of [
      ['empty.html','<script>alert(1)</script>','empty'],['empty.txt','','empty'],
      ['wrong.docx','abc','invalid'],['wrong.png','not a png','invalid'],['old.doc','test','unsupported'],
      ['macro.docx',office({'word/document.xml':'abc','word/vbaProject.bin':'macro'}),'invalid'],
      ['wide.tsv',Array(129).fill('cell').join('\t'),'limit'],
      ['secret.url','URL=https://example.org/?%74oken=private','invalid']
    ]) {
      assert.equal((await read(file,input)).error,code,file);
    }
    assert.equal((await read('read.txt','hi',{abort:true})).error,'AbortError');
  });
  assert.deepEqual(errors,[]);
});

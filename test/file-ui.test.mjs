import { test } from 'node:test';
import { strict as assert } from 'node:assert';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright-core';
import { unzipSync, strFromU8 } from 'fflate';

test('one-step import on the localized site', async t=>{
  const dist = resolve('dist');
  const server = createServer(async (req,res)=>{
    const name = new URL(req.url,'http://localhost').pathname;
    const path = resolve(dist,'.'+(name.endsWith('/') ? name+'index.html' : name));
    try {
      assert(path.startsWith(dist+sep));
      const body = await readFile(path);
      const types = {'.js':'text/javascript','.html':'text/html','.css':'text/css',
        '.svg':'image/svg+xml','.png':'image/png'};
      res.writeHead(200,{'Content-Type':types[extname(path)]||'application/octet-stream'});
      res.end(body);
    } catch { res.writeHead(404); res.end(); }
  });
  await new Promise(done=>server.listen(0,'127.0.0.1',done));
  t.after(()=>server.close());
  const origin = 'http://127.0.0.1:'+server.address().port;
  const browser = await chromium.launch({channel:'chrome'});
  t.after(()=>browser.close());
  const page = await browser.newPage();
  page.setDefaultTimeout(25000);
  const errors = [], requests = [];
  page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/*',route=>{
    const url = route.request().url();
    if (url.startsWith(origin+'/')) {
      requests.push(url);
      return route.continue();
    }
    errors.push(url);
    return route.abort();
  });
  await page.goto(origin+'/zh/');
  const input = page.locator('#file');
  const result = page.locator('#editor');
  const reset = () => page.click('#clear');
  await t.test('format list works with hover, keyboard and touch-sized screens',async()=>{
    await page.hover('#more');
    await page.waitForSelector('#formatPanel');
    assert.match(await page.textContent('#formatPanel'),/DOCX/);
    await page.click('#more');
    await page.mouse.move(0,0);
    assert(await page.isVisible('#formatPanel'));
    await page.keyboard.press('Escape');
    assert(!await page.isVisible('#formatPanel'));
    await page.setViewportSize({width:360,height:740});
    await page.click('#more');
    const box = await page.locator('#formatPanel').boundingBox();
    assert(box.x>=0 && box.x+box.width<=360);
    await page.keyboard.press('Escape');
  });
  await t.test('drop keeps valid files in order, reports failures, never loads OCR',async()=>{
    await page.evaluate(()=>{
      const data = new DataTransfer();
      for (const [name,text] of [['a.md','first item'],['bad.pdf','bad data'],['b.csv','id,city\n007,Hanoi']])
        data.items.add(new File([text],name));
      document.dispatchEvent(new DragEvent('drop',{dataTransfer:data,bubbles:true,cancelable:true}));
    });
    await result.waitFor();
    assert.match(await result.inputValue(),/first item[\s\S]+007[\s\S]+Hanoi/);
    assert.match(await page.textContent('#skipped'),/bad.pdf/);
    assert.equal(await page.locator('dialog[open]').count(),0);
    assert(!requests.some(url=>url.includes('/ocr/')));
    await reset();
  });
  const picture = await page.evaluate(()=>{
    const canvas = document.createElement('canvas');
    canvas.width=760; canvas.height=160;
    const ctx=canvas.getContext('2d');
    ctx.fillStyle='white'; ctx.fillRect(0,0,760,160);
    ctx.fillStyle='black'; ctx.font='bold 54px sans-serif'; ctx.fillText('FLOW 2048',52,97);
    return canvas.toDataURL().split(',')[1];
  });
  const image = {name:'test.png',mimeType:'image/png',buffer:Buffer.from(picture,'base64')};
  await t.test('pasted PNG becomes editable OCR and the edited ZIP retains the image',async()=>{
    await page.evaluate(data=>{
      const clipboardData = new DataTransfer();
      const png = Uint8Array.from(atob(data),x=>x.charCodeAt(0));
      clipboardData.items.add(new File([png],'test.png',{type:'image/png'}));
      clipboardData.setData('text/html','<img src="file:///not-available.png">');
      document.dispatchEvent(new ClipboardEvent('paste',{clipboardData}));
    },picture);
    await result.waitFor();
    const md = await result.inputValue();
    assert.match(md,/2048/);
    assert.equal(await page.locator('#preview img').count(),1);
    assert(!await page.isVisible('#expand'));
    await result.fill('updated\n\n'+md);
    const pending = page.waitForEvent('download');
    await page.click('#save');
    const download = await pending;
    assert.equal(download.suggestedFilename(),'test.zip');
    const files = unzipSync(await readFile(await download.path()));
    assert.equal(strFromU8(files['note.md']),'updated\n\n'+md);
    assert(Buffer.from(files['assets/figure-1.png']).equals(image.buffer));
    await reset();
  });
  await t.test('cancel ignores late work and unavailable OCR keeps every attachment',async()=>{
    await input.setInputFiles(image);
    await page.click('#cancel');
    assert(await page.isVisible('#start'));
    await page.evaluate(()=>{ window.WebAssembly = undefined; });
    await input.setInputFiles([image,{...image,name:'second.png'}]);
    await result.waitFor();
    assert.match(await result.inputValue(),/assets\/figure-1.png[\s\S]+assets\/figure-2.png/);
    assert.equal(await page.locator('#preview img').count(),2);
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await reset();
    await input.setInputFiles({name:'empty.txt',mimeType:'text/plain',buffer:Buffer.alloc(0)});
    await page.waitForSelector('#notice:not(:empty)');
    assert(!await result.isVisible());
  });
  assert.deepEqual(errors,[]);
});

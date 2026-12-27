// Keep PDF.js and its worker off the clipboard startup path.
import { getDocument, GlobalWorkerOptions, OPS, PermissionFlag } from './vendor/pdf.js';

const local = path => new URL('./vendor/' + path, import.meta.url).href;
GlobalWorkerOptions.workerSrc = local('pdf.worker.js');

function pageText(items) {
  const runs = items.filter(item => item.str?.trim());
  if (!runs.length) return '';
  const sizes = runs.map(item => Math.abs(item.height)).sort((a,b) => a-b);
  const normal = sizes[Math.floor((sizes.length - 1) / 2)] || 12;
  const lines = [];
  for (const item of runs) {
    const previous = lines.at(-1);
    const [x,y] = item.transform.slice(4);
    if (!previous || Math.abs(previous.y - y) > normal * 0.4) {
      lines.push({text:item.str, y, h:item.height, right:x+item.width});
    } else {
      previous.text += (x-previous.right > normal*0.12 ? ' ' : '') + item.str;
      previous.right = x + item.width;
    }
  }
  return lines.map((line,i) => {
    const heading = line.h >= normal*1.55 ? '# ' : line.h >= normal*1.2 ? '## ' : '';
    const before = lines[i-1];
    const join = before && !heading && before.h < normal*1.2 &&
      before.y > line.y && before.y-line.y <= normal*1.8 &&
      !/[。！？.!?：:]$/.test(before.text.trim()) &&
      !/^\s*(?:[\d一二三四五六七八九十]+[.)、]|[•●▪-])\s*/.test(line.text);
    const gap = !i ? '' : !join ? '\n\n' :
      /[a-z0-9]$/i.test(before.text) && /^[a-z0-9]/i.test(line.text) ? ' ' : '';
    return gap + heading + line.text.trim().replace(/([\\`*_[\]<>])/g,'\\$1');
  }).join('');
}

async function snapshot(page, signal) {
  const canvas = document.createElement('canvas');
  const base = page.getViewport({scale:1});
  const scale = 1800 / Math.max(base.width,base.height);
  if (!Number.isFinite(scale) || scale <= 0) throw Error('invalid');
  const viewport = page.getViewport({scale});
  canvas.width = Math.max(1, Math.ceil(viewport.width));
  canvas.height = Math.max(1, Math.ceil(viewport.height));
  const context = canvas.getContext('2d', {willReadFrequently:true});
  const job = page.render({canvasContext:context, viewport});
  const cancel = () => job.cancel();
  signal.addEventListener('abort',cancel,{once:true});
  try {
    await job.promise;
    signal.throwIfAborted();
    const pixels = context.getImageData(0,0,canvas.width,canvas.height).data;
    if (!pixels.some(v => v < 248)) return null;
    const blob = await new Promise(resolve => canvas.toBlob(resolve, 'image/jpeg',0.86));
    if (!blob) throw Error('invalid');
    return new Uint8Array(await blob.arrayBuffer());
  } finally {
    signal.removeEventListener('abort',cancel);
    canvas.width = canvas.height = 0;
  }
}

export async function readPdf(file, signal, onProgress) {
  const data = await file.arrayBuffer();
  signal.throwIfAborted();
  const task = getDocument({
    data, maxImageSize:24000000, useWasm:false, useSystemFonts:true, verbosity:0,
    cMapUrl:local('cmaps/'), standardFontDataUrl:local('standard_fonts/'), wasmUrl:local('wasm/')
  });
  const cancel = () => { task.destroy().catch(() => {}); };
  signal.addEventListener('abort',cancel,{once:true});
  try {
    const pdf = await task.promise;
    if (pdf.numPages > 120) throw Error('limit');
    const permissions = await pdf.getPermissions();
    if (permissions && !permissions.includes(PermissionFlag.COPY)) throw Error('locked');
    const pages = [];
    const assets = new Map();
    let size = 0;
    let count = 0;
    let partial = false;
    for (let n = 1; n <= pdf.numPages; n++) {
      signal.throwIfAborted();
      onProgress?.(n,pdf.numPages);
      signal.throwIfAborted();
      const page = await pdf.getPage(n);
      try {
        const {items} = await page.getTextContent();
        // Reuse the clipboard's Unicode radical mapping for searchable CJK
        // text without folding full-width digits or other identifier symbols.
        const text = window.flowConvert('',pageText(items)).markdown.trim();
        count += text.length;
        if (count > 4*1024*1024) throw Error('limit');
        if (text) pages.push(text);
        // A searchable page number over a scanned page is not the page's body.
        if (text.length >= 100 && !text.includes('\uFFFD')) continue;
        if (text && !text.includes('\uFFFD')) {
          const ops = await page.getOperatorList();
          if (!ops.fnArray.some(op => [OPS.paintImageXObject, OPS.paintInlineImageXObject,
            OPS.paintImageXObjectRepeat, OPS.paintImageMaskXObject].includes(op))) continue;
        }
        const image = await snapshot(page, signal);
        if (!image) continue;
        if ((size += image.length) > 32*1024*1024) throw Error('limit');
        const path = 'assets/page-' + n + '.jpg';
        assets.set(path,image);
        pages.push('![' + n + '](' + path + ')');
        partial = true;
      } finally {
        page.cleanup();
      }
    }
    return {markdown:pages.join('\n\n'), assets, partial};
  } catch (error) {
    if (error.name === 'PasswordException') throw Error('locked');
    throw error;
  } finally {
    signal.removeEventListener('abort',cancel);
    if (!signal.aborted) await task.destroy();
  }
}

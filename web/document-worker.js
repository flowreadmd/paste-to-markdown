// One local parser per request. Terminating this worker also stops decompression.
import { unzipSync, zipSync } from 'fflate';

const MiB = 1024 * 1024;

function officeParts(bytes, kind) {
  const names = new Set();
  let total = 0;
  const files = unzipSync(bytes, {
    filter({name, size, originalSize, compression}) {
      if (names.size >= 2500 || originalSize > 16*MiB || (total += originalSize) > 48*MiB) {
        throw Error('limit');
      }
      if (!name || names.has(name) || ![0, 8].includes(compression) ||
          (compression === 0 && size !== originalSize) ||
          /(?:^|\/)(?:\.\.?|__proto__|constructor|prototype)(?:\/|$)|^\/|[\\:\0]|vbaProject\.bin/i.test(name)) {
        throw Error('invalid');
      }
      names.add(name);
      return !name.endsWith('/') && (kind === 'docx' || /^xl\/.+\.(xml|rels)$/.test(name));
    }
  });
  if (!names.has('[Content_Types].xml') ||
      !names.has(kind === 'docx' ? 'word/document.xml' : 'xl/workbook.xml')) {
    throw Error('invalid');
  }
  return files;
}

function cell(value) {
  return value.replaceAll('\\', '\\\\').replaceAll('|','\\|').replace(/[\r\n]+/g, ' ')
    .replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
    .replace(/([`*_\[\]~])/g, '\\$1');
}

function table(rows) {
  if (!rows.length) return '';
  const width = rows.reduce((w, row) => Math.max(w, row.length), 0);
  if (width > 128 || width * rows.length > 100000) throw Error('limit');
  const lines = rows.map(row =>
    '| ' + Array.from({length:width}, (_, i) => cell(row[i] ?? '')).join(' | ') + ' |'
  );
  lines.splice(1, 0, '|' + ' --- |'.repeat(width));
  return lines.join('\n');
}

async function delimited(text, kind) {
  const {default: papa} = await import('papaparse');
  const rows = [];
  let partial = false;
  papa.parse(text, {
    delimiter:kind === 'tsv' ? '\t' : '', delimitersToGuess:[',',';','\t'],
    skipEmptyLines:true,
    step({data, errors}) {
      if (data.length > 128 || rows.length >= 10000) throw Error('limit');
      if (errors.some(e => e.type === 'Quotes')) throw Error('invalid');
      if (rows.length && rows[0].length !== data.length) partial = true;
      rows.push(data);
    }
  });
  return {markdown:table(rows), partial};
}

async function word(parts) {
  const {default: mammoth} = await import('mammoth');
  const assets = new Map();
  let bytes = 0;
  let omitted = false;
  // Feed only bounded, unpacked content into Mammoth's own ZIP reader.
  const input = {arrayBuffer:zipSync(parts, {level:0}).buffer};
  const result = await mammoth.convertToHtml(input, {
    externalFileAccess:false,
    includeEmbeddedStyleMap:false,
    styleMap:[
      "p[style-name='Code'] => pre:separator('\\n')",
      "p[style-name='Source Code'] => pre:separator('\\n')",
      "p[style-name='Title'] => h1:fresh",
      "p[style-name='标题'] => h1:fresh"
    ],
    convertImage:mammoth.images.imgElement(async image => {
      const ext = new Map([['image/png','png'], ['image/jpeg','jpg'], ['image/gif','gif'],
        ['image/webp','webp']]).get(image.contentType);
      if (ext && assets.size < 160 && bytes < 32*MiB) {
        const data = new Uint8Array(await image.readAsArrayBuffer());
        if ((bytes += data.byteLength) <= 32*MiB) {
          const src = 'assets/figure-' + (assets.size+1) + '.' + ext;
          assets.set(src, data);
          return {src};
        }
      }
      omitted = true;
      return {src:''};
    })
  });
  if (result.value.length > 4*MiB) throw Error('limit');
  return {html:result.value, assets, partial:omitted || result.messages.length > 0};
}

async function convert({file, kind, text}) {
  if (typeof text === 'string') return delimited(text, kind);
  const parts = officeParts(new Uint8Array(await file.arrayBuffer()), kind);
  if (kind === 'docx') return word(parts);
  const {workbook} = await import('./workbook.js');
  return workbook(parts, table);
}

self.onmessage = async ({data}) => {
  try {
    const value = await convert(data);
    const transfer = Array.from(value.assets?.values() || [], image => image.buffer);
    self.postMessage({value}, transfer);
  } catch (e) {
    self.postMessage({error:e.message === 'limit' ? 'limit' : 'invalid'});
  }
};

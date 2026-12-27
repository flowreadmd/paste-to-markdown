import { strToU8, zipSync } from 'fflate';

export const extensions = ['pdf','docx','html','htm','txt','md','markdown','csv','tsv','xlsx',
  'png','jpg','jpeg','webp','url','webloc'];

const MiB = 1024*1024;
const images = {png:'png', jpeg:'jpg', jpg:'jpg', webp:'webp', gif:'gif'};
const zipPath = /^assets\/(?:figure|page)-[1-9]\d*\.(?:png|jpg|gif|webp)$/;

function isImage(bytes, ext) {
  const magic = String.fromCharCode(...bytes.subarray(0,12));
  return ext === 'png' ? magic.startsWith('\x89PNG\r\n\x1a\n') :
    ext === 'jpg' ? magic.startsWith('\xff\xd8\xff') :
    ext === 'webp' ? /^RIFF[\s\S]{4}WEBP/.test(magic) :
    ext === 'gif' && /^GIF8[79]a/.test(magic);
}

function safeUrl(value, base) {
  const raw = value?.trim();
  if (!raw || /[\u0000-\u001f\u007f\\]/.test(raw)) return '';
  try {
    const url = new URL(raw, base || undefined);
    if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password) return '';
    let params = url.search + url.hash;
    for (let i=0;i<3;i++) {
      if (/[?&#;](?:access_token|auth|authorization|token|code|key|api_key|signature|sig|password|session|sessionid|jwt|ticket|x-amz-[^=]+|x-goog-[^=]+)=/i.test(params)) return '';
      if (!/%[\da-f]{2}/i.test(params)) break;
      params = decodeURIComponent(params);
    }
    return url.href;
  } catch {
    return '';
  }
}

function imageSource(node, assets) {
  const attr = key => node.getAttribute(key)?.trim();
  const src = attr('src');
  if (assets.has(src)) return src;
  const lazy = ['data-src','data-original','data-actualsrc','data-lazy-src']
    .map(attr).find(Boolean);
  const set = attr('srcset') || node.closest('picture')?.querySelector('source[srcset]')?.getAttribute('srcset');
  const responsive = set?.trim().split(/[\s,]/)[0];
  const raw = attr('data-canonical-src') ||
    (lazy && (!src || /^data:|placeholder|blank\.gif/i.test(src)) ? lazy : src) || responsive;
  const data = /^data:image\/(png|jpeg|gif|webp);base64,([\w+/=\s]+)$/i.exec(raw || '');
  if (data) {
    const ext = images[data[1].toLowerCase()];
    try {
      const bytes = Uint8Array.from(atob(data[2]), ch => ch.charCodeAt(0));
      if (isImage(bytes, ext)) {
        const path = 'assets/figure-' + (assets.size+1) + '.' + ext;
        assets.set(path, bytes);
        return path;
      }
    } catch {}
  }
  return raw;
}

function htmlDocument({html, partial=false, assets=new Map()}, word=false) {
  // template.content stays inert. Scripts, styles, forms and external images
  // must not run or load as a side effect of opening a saved page.
  const template = document.createElement('template');
  template.innerHTML = html;
  const root = template.content;
  const attr = (selector, name) => root.querySelector(selector)?.getAttribute(name);
  const hint = attr('link[rel~="canonical" i]', 'href') || attr('meta[property="og:url"]','content');
  const explicit = attr('base[href]','href');
  const saved = /^\s*<!--\s*saved from url=\(\d+\)(https?:\/\/[^\s>]+?)\s*-->/i.exec(html)?.[1];
  const source = safeUrl(saved) || safeUrl(hint, safeUrl(explicit));
  const base = safeUrl(explicit, source) || source;
  root.querySelectorAll('script,style,noscript,template,svg,object,embed,iframe,input,button,' +
    'textarea,select,base,title,link,meta').forEach(node => node.remove());
  if (!word) {
    root.querySelectorAll('form').forEach(form => form.replaceWith(...form.childNodes));
    root.querySelectorAll('[hidden],[aria-hidden="true"],[style]').forEach(node => {
      if (node.hasAttribute('hidden') || node.getAttribute('aria-hidden') === 'true' ||
          /(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden)\b/i.test(node.getAttribute('style'))) {
        node.remove();
      }
    });
    const primary = 'main,[role="main"]';
    const selector = root.querySelector(primary) ? primary : 'article';
    const items = Array.from(root.querySelectorAll(selector))
      .filter(x => !x.parentElement?.closest(selector));
    if (items.some(x => x.textContent.trim() || x.querySelector('img'))) root.replaceChildren(...items);
    for (const p of root.querySelectorAll('p[class]')) {
      const role = /\bMso(Title|Heading[1-6])\b/i.exec(p.className)?.[1];
      if (!role) continue;
      const heading = document.createElement('h' + Math.min(6,(parseInt(role.at(-1),10) || 0)+1));
      heading.append(...p.childNodes);
      p.replaceWith(heading);
    }
  }
  for (const a of root.querySelectorAll('a[href]')) {
    const raw = a.getAttribute('href').trim();
    if (/^mailto:[^?\s]+@[^?\s]+$/i.test(raw) || /^#[\w.-]+$/.test(raw)) continue;
    const url = safeUrl(raw, base);
    if (url) a.setAttribute('href',url);
    else { a.removeAttribute('href'); partial = true; }
  }
  for (const img of root.querySelectorAll('img')) {
    const raw = imageSource(img,assets);
    const url = assets.has(raw) ? raw : safeUrl(raw,base);
    for (const name of img.getAttributeNames()) if (name !== 'alt') img.removeAttribute(name);
    if (url) img.setAttribute('src',url);
    else {
      img.replaceWith(document.createTextNode(img.alt || ''));
      partial = true;
    }
  }
  for (const pre of root.querySelectorAll('pre:not(:has(code))')) {
    const code = document.createElement('code');
    code.textContent = pre.textContent;
    if (/^\s*[\[{]/.test(code.textContent)) {
      try { JSON.parse(code.textContent); code.className = 'language-json'; } catch {}
    }
    pre.replaceChildren(code);
  }
  if (root.querySelector('[rowspan],[colspan]')) partial = true;
  const result = window.flowConvert(template.innerHTML, '');
  let markdown = result.markdown.trim();
  if (source && markdown) markdown += '\n\n<' + source + '>';
  return {markdown, assets, source, partial:partial || result.lossy};
}

function parseWorker(data, signal) {
  return new Promise((resolve, reject) => {
    const worker = new Worker(new URL('./document-worker.js', import.meta.url), {type:'module'});
    function stop() {
      signal.removeEventListener('abort', cancel);
      worker.terminate();
    }
    function cancel() { stop(); reject(signal.reason); }
    signal.addEventListener('abort', cancel, {once:true});
    worker.onmessage = ({data}) => {
      stop();
      if (data.error) reject(Error(data.error));
      else resolve(data.value);
    };
    worker.onerror = worker.onmessageerror = () => { stop(); reject(Error('unavailable')); };
    worker.postMessage(data);
  });
}

function decode(bytes, html) {
  const prefix = new TextDecoder().decode(bytes.subarray(0,4096));
  const charset = html && /<meta\b[^>]*charset\s*=\s*["']?([\w.-]+)/i.exec(prefix)?.[1];
  const endian = bytes[0] === 0xff && bytes[1] === 0xfe ? 'utf-16le' :
    bytes[0] === 0xfe && bytes[1] === 0xff ? 'utf-16be' : '';
  let text;
  try {
    text = new TextDecoder(endian || charset || 'utf-8', {fatal:true}).decode(bytes);
  } catch {
    if (charset || endian) throw Error('invalid');
    // Older Chinese spreadsheet exports often omit a byte-order mark.
    text = new TextDecoder('gb18030', {fatal:true}).decode(bytes);
    if (!/[\u4e00-\u9fff]{2}/.test(text)) throw Error('invalid');
  }
  if (text.includes('\0')) throw Error('invalid');
  return text;
}

async function read(file, signal, onProgress) {
  const kind = /\.([a-z0-9]+)$/i.exec(file.name)?.[1].toLowerCase();
  if (!extensions.includes(kind)) throw Error('unsupported');
  if (!file.size) throw Error('empty');
  if (file.size > 32*MiB) throw Error('limit');
  if (kind === 'pdf') {
    const {readPdf} = await import('./pdf.js');
    signal.throwIfAborted();
    return readPdf(file,signal,onProgress);
  }
  if (kind === 'docx' || kind === 'xlsx') {
    const result = await parseWorker({file,kind},signal);
    return kind === 'docx' ? htmlDocument(result,true) : result;
  }
  if (!images[kind] && file.size > 4*MiB) throw Error('limit');
  const bytes = new Uint8Array(await file.arrayBuffer());
  signal.throwIfAborted();
  if (images[kind]) {
    const ext = images[kind];
    if (!isImage(bytes, ext)) throw Error('invalid');
    const path = 'assets/figure-1.'+ext;
    return {markdown:'![]('+path+')', assets:new Map([[path,bytes]])};
  }
  const html = kind === 'htm' || kind === 'html';
  const text = decode(bytes,html);
  if (!text.trim()) throw Error('empty');
  if (html) return htmlDocument({html:text});
  if (kind === 'url' || kind === 'webloc') {
    let raw = /^URL[ \t]*=[ \t]*(.+)$/im.exec(text)?.[1];
    if (kind === 'webloc') {
      const xml = new DOMParser().parseFromString(text,'application/xml');
      const field = [...xml.querySelectorAll('plist > dict > key')]
        .find(k => k.textContent === 'URL')?.nextElementSibling;
      raw = field?.localName === 'string' ? field.textContent : '';
    }
    const source = safeUrl(raw);
    if (!source) throw Error('invalid');
    return {source, markdown:'<'+source+'>'};
  }
  if (kind === 'csv' || kind === 'tsv') return parseWorker({text,kind},signal);
  return {markdown:kind === 'txt' ? window.flowConvert('',text).markdown : text};
}

export async function convertFile(file, {signal, onProgress} = {}) {
  signal?.throwIfAborted();
  const controller = new AbortController();
  const cancel = () => controller.abort();
  const timeout = setTimeout(cancel, 120000);
  signal?.addEventListener('abort',cancel,{once:true});
  try {
    const value = await read(file,controller.signal,onProgress);
    signal?.throwIfAborted();
    if (controller.signal.aborted) throw Error('limit');
    if (!value.markdown.trim()) throw Error('empty');
    if (value.markdown.length > 8*MiB) throw Error('limit');
    return {assets:new Map(), partial:false, ...value};
  } catch (error) {
    if (signal?.aborted) throw new DOMException('Aborted', 'AbortError');
    if (controller.signal.aborted) throw Error('limit');
    if (['locked','empty','limit','unsupported','unavailable'].includes(error.message)) throw error;
    throw Error('invalid');
  } finally {
    clearTimeout(timeout);
    signal?.removeEventListener('abort',cancel);
  }
}

export function pack(markdown, assets) {
  const files = {'note.md':strToU8(markdown)};
  for (const [path,bytes] of assets) {
    if (!zipPath.test(path) || !(bytes instanceof Uint8Array)) throw Error('invalid');
    files[path] = bytes;
  }
  // Images are already compressed. Store them directly to minimize UI blocking.
  return zipSync(files, {level:0});
}

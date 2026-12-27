import { extensions, convertFile, pack } from './documents.js';
import { readPictures } from './recognize.js';
import { integrated } from './config.js';
import { pageCopy, guideLinks, formats } from './guides.js';
import { languages } from './locales.js';

const $ = id => document.getElementById(id);
const editor = $('editor');
const frame = document.querySelector('iframe');
const dialog = document.querySelector('dialog');
const root = new URL('./',import.meta.url);
// Keep assets at the build root when switching from / to a localized path.
for (const asset of document.querySelectorAll('link[rel=icon],link[rel=stylesheet],img[src]')) {
  if (asset.tagName === 'LINK') asset.href = asset.href;
  else asset.src = asset.src;
}
const kind = document.body.dataset.format;
const suffix = kind ? kind+'-to-markdown/' : '';
const requested = new URLSearchParams(location.search).get('lang');
const system = navigator.language;
const preferred = /^zh-(TW|HK|MO|Hant)/i.test(system) ? 'zh-Hant' : system.split('-')[0];
const has = code => Object.hasOwn(languages,code) && (!kind || Object.hasOwn(formats[kind],code));
const initial = location.pathname === root.pathname ? preferred : document.documentElement.lang;
let info = null;
let l;
function localize(code) {
  l = pageCopy(languages[code],code,kind);
  $('guides').innerHTML = guideLinks(code,kind,l,root.pathname);
  if (kind) {
    $('runSample').onclick = runSample;
    $('runSample').disabled = $('choose').disabled;
  }
  document.documentElement.lang = code;
  document.title = l.title + ' | Flow Markdown Converter';
  $('lang').value = code;
  const reader = new URL($('readerLink').href);
  reader.pathname = '/reader/'+code+'/';
  reader.searchParams.delete('lang');
  $('readerLink').href = reader.href;
  $('language').textContent = l.name;
  $('lead').innerHTML = l.lead.replace('Markdown','<em>Markdown</em>');
  for (const key of ['sub','hint','try','faq','help','privacy','privateAnswer','clear','copy','save','view','expand','back','pitch']) $(key).textContent = l[key];
  for (const key of ['answer','article','table']) $(key).querySelector('span').textContent = l[key];
  $('pasteText').textContent = l.paste;
  $('mac').textContent = l.mac + ' ↗';
  $('input').setAttribute('aria-label',l.hint);
  $('theme').setAttribute('aria-label',l.theme);
  $('notice').textContent = '';
  for (const [id,key] of Object.entries({chooseLabel:'choose',formatTitle:'formats',
      local:'local',cancel:'cancel',pictures:'pictures'})) $(id).textContent = l[key];
  renderFormats();
  localizeResult();
  const link = document.querySelector('link[hreflang="'+code+'"]');
  document.querySelector('link[rel=canonical]').href = link.href;
  document.querySelector('meta[name=description]').content = l.description;
  const image = new URL((kind?'../../':'../')+(code.startsWith('zh')?'cover-zh.png':'social.png'),link.href).href;
  const schema = document.querySelector('[type="application/ld+json"]');
  schema.textContent = JSON.stringify({...JSON.parse(schema.textContent), inLanguage:code, description:l.description, url:link.href, image});
  for (const [name,value] of Object.entries({title:document.title,description:l.description,url:link.href,image})) {
    document.querySelector('meta[property="og:'+name+'"]').content = value;
  }
}
$('lang').onchange = () => {
  localize($('lang').value);
  const next = new URL($('lang').value+'/'+suffix,root);
  next.search = location.search;
  next.searchParams.delete('lang');
  history.replaceState(null,'',next);
};
$('mod').textContent = navigator.platform.includes('Mac') ? '⌘' : 'Ctrl';
document.documentElement.classList.toggle('dark', matchMedia('(prefers-color-scheme:dark)').matches);
$('theme').onclick = () => document.documentElement.classList.toggle('dark');
$('expand').hidden = !integrated;
localize(has(requested) ? requested : has(initial) ? initial : 'en');

function localizeResult() {
  const pictures = info?.assets?.size > 0;
  $('save').textContent = pictures ? l.zip : l.save;
  $('save').classList.toggle('primary',pictures);
  $('copy').classList.toggle('primary',!pictures);
  $('expand').hidden = !integrated || pictures;
  if (!info) return;
  const state = pictures ? l.kept : info.lossy || info.partial ? l.loss : l.done;
  $('status').textContent = info.name ? info.name+' · '+state : state;
  $('skipped').hidden = !info.skipped?.length;
  $('skipped').textContent = info.skipped?.length
    ? info.skipped.map(([name,reason])=>name+' · '+fileError(reason)).join(' / ') : '';
}
const fileError = code => ['locked','empty','limit','unsupported'].includes(code) ? l[code] : l.failed;
function renderFormats() {
  const groups = [
    ['PDF · Word', ['pdf','docx']],
    ['Excel', ['xlsx','csv','tsv']],
    [l.article, ['html','htm','url','webloc']],
    ['Markdown', ['md','markdown','txt']],
    [l.pictures, ['png','jpg','jpeg','webp']]
  ];
  $('formatsList').replaceChildren();
  for (const [title,types] of groups) {
    const line = document.createElement('div');
    const list = document.createElement('span');
    list.textContent = types.filter(type=>extensions.includes(type)).join(' · ').toUpperCase();
    line.append(document.createTextNode(title),list);
    $('formatsList').append(line);
  }
}
let pinned = false;
function showFormats(open) {
  if (!open) pinned = false;
  $('formatPanel').hidden = !open;
  $('more').setAttribute('aria-expanded',String(open));
}
$('formats').onpointerenter = e => { if (e.pointerType === 'mouse') showFormats(true); };
$('formats').onpointerleave = () => { if (!pinned) showFormats(false); };
$('more').onclick = () => { pinned = !pinned; showFormats(pinned); };
$('formats').onfocusout = e => { if (!$('formats').contains(e.relatedTarget)) showFormats(false); };
document.addEventListener('pointerdown',e=>{
  if (!$('formats').contains(e.target)) showFormats(false);
});
document.addEventListener('keydown',e=>{
  if (e.key === 'Escape' && !$('formatPanel').hidden) {
    showFormats(false);
    $('more').focus();
  } else if (e.key === 'Escape' && job) cancelJob();
});

const pictures = new Map();
function forgetPictures() {
  for (const url of pictures.values()) URL.revokeObjectURL(url);
  pictures.clear();
}
function preview() {
  // Raw markup is never inserted. Only create image nodes from known,
  // validated local attachments, after sanitizing all other output.
  const renderer = new marked.Renderer();
  const slots = [];
  renderer.image = ({href}) => {
    if (!pictures.has(href)) return '';
    slots.push(href);
    return '<span data-slot="'+(slots.length-1)+'"></span>';
  };
  const html = marked.parse(editor.value,{renderer});
  $('preview').innerHTML = DOMPurify.sanitize(html, {
    ALLOWED_TAGS: 'p h1 h2 h3 h4 h5 h6 blockquote pre code strong em del hr br ul ol li table thead tbody tr th td a sup sub span'.split(' '),
    ALLOWED_ATTR: ['href','title','start','data-slot'], ALLOW_DATA_ATTR:false
  });
  for (const slot of $('preview').querySelectorAll('span[data-slot]')) {
    const url = pictures.get(slots[Number(slot.dataset.slot)]);
    if (!url) continue;
    const image = document.createElement('img');
    image.src = url;
    image.alt = l.pictures;
    image.loading = 'lazy';
    slot.replaceWith(image);
  }
  for (const a of $('preview').querySelectorAll('a')) {
    if (!/^https?:\/\//i.test(a.getAttribute('href') || '')) a.removeAttribute('href');
    a.rel = 'noopener noreferrer'; a.target = '_blank';
  }
}
editor.oninput = () => { preview(); $('notice').textContent = ''; };

function present(result) {
  if (!result.markdown?.trim()) throw Error('empty');
  forgetPictures();
  for (const [key,bytes] of result.assets || []) {
    const type = key.endsWith('.jpg') ? 'jpeg' : key.split('.').pop();
    pictures.set(key,URL.createObjectURL(new Blob([bytes],{type:'image/'+type})));
  }
  info = result;
  editor.value = info.markdown;
  preview();
  editor.scrollTop = $('preview').scrollTop = 0;
  showFormats(false);
  $('start').hidden = true;
  $('result').hidden = false;
  $('notice').textContent = '';
  localizeResult();
  window.scrollTo(0,0);
}
function convert(html, text = '') {
  if (job || $('start').hidden) return;
  try { present(window.flowConvert(html, text)); }
  catch { $('notice').textContent = l.error; }
}

let job = null;
function setBusy(active) {
  $('working').hidden = !active;
  $('pad').setAttribute('aria-busy',String(active));
  for (const id of ['choose','input','paste','article','answer','table','more']) $(id).disabled = active;
  if (kind) $('runSample').disabled = active;
  if (active) $('cancel').focus({preventScroll:true});
}
function cancelJob() {
  job?.abort();
  job = null;
  setBusy(false);
  $('choose').focus({preventScroll:true});
}

async function runSample() {
  if (job || $('start').hidden) return;
  const controller = job = new AbortController();
  const name = 'trail-'+document.documentElement.lang+'.'+formats[kind].ext;
  $('notice').textContent = '';
  $('progress').textContent = l.converting+'…';
  setBusy(true);
  let file;
  try {
    const response = await fetch(new URL('examples/'+name,root),{signal:controller.signal});
    if (!response.ok) throw Error('Sample unavailable');
    file = new File([await response.blob()],name);
  } catch {
    if (job === controller) $('notice').textContent = l.failed;
  }
  if (job !== controller) return;
  job = null;
  setBusy(false);
  if (file) await openFiles([file]);
}

const MAX_BYTES = 64 * 1024 * 1024;
async function openFiles(files) {
  if (job || !files.length || $('start').hidden) return;
  if (files.length > 12 || files.reduce((n,f)=>n+f.size,0)>MAX_BYTES) {
    $('notice').textContent = l.limit+' · 12 / 64 MiB';
    return;
  }
  const controller = job = new AbortController();
  const {signal} = controller;
  const notes = [], assets = new Map(), skipped = [];
  let size = 0, partial = false, serial = 0;
  $('notice').textContent = '';
  showFormats(false);
  setBusy(true);
  try {
    for (const [index,file] of files.entries()) {
      const prefix = files.length === 1 ? '' : (index+1)+' / '+files.length+' · ';
      const onProgress = (page,total) => {
        if (controller === job) $('progress').textContent = prefix + file.name + ' · ' + l.converting +
          (total > 1 ? ' '+page+' / '+total : '…');
      };
      onProgress();
      try {
        const plain = await convertFile(file,{signal,onProgress});
        const result = await readPictures(plain,file,signal,onProgress);
        signal.throwIfAborted();
        const incoming = [...result.assets.values()].reduce((n,b)=>n+b.length,result.markdown.length*2);
        if (size+incoming > MAX_BYTES) throw Error('limit');
        size += incoming;
        const mapping = new Map();
        for (const [path,bytes] of result.assets) {
          const name = path.replace(/-\d+\./,'-'+(++serial)+'.');
          mapping.set(path,name);
          assets.set(name,bytes);
        }
        const body = result.markdown.replace(/\]\((assets\/[\w.-]+)\)/g,
          (match,key)=>mapping.has(key) ? ']('+mapping.get(key)+')' : match);
        const title = file.name.replace(/\.[^.]+$/,'').replace(/[\\`*_[\]<>#|\r\n]/g,' ');
        notes.push((files.length>1 ? '# '+title+'\n\n' : '')+body);
        partial ||= result.partial;
      } catch (e) {
        if (signal.aborted) return;
        skipped.push([file.name,e.message]);
      }
    }
    if (!notes.length) {
      $('notice').textContent = skipped.slice(0,3).map(([file,code])=>file+' · '+fileError(code)).join(' / ');
      return;
    }
    const name = files.length === 1 ? files[0].name : notes.length+' / '+files.length;
    present({markdown:notes.join('\n\n---\n\n'),assets,name,partial,skipped});
  } catch {
    if (!signal.aborted) $('notice').textContent = l.failed;
  } finally {
    if (controller === job) {
      job = null;
      setBusy(false);
    }
  }
}
$('file').accept = extensions.map(x=>'.'+x).join(',');
$('choose').onclick = ()=>$('file').click();
$('file').onchange = e => {
  const files = Array.from(e.target.files);
  e.target.value = '';
  openFiles(files);
};
for (const event of ['dragover','drop','dragleave','dragend']) {
  document.addEventListener(event, e=>{
    if (event==='dragleave' || event==='dragend') {
      if (!e.relatedTarget || !document.documentElement.contains(e.relatedTarget))
        $('pad').classList.remove('dragging');
      return;
    }
    if (!e.dataTransfer?.types.includes('Files')) return;
    e.preventDefault();
    if ($('start').hidden || job) { e.dataTransfer.dropEffect='none'; return; }
    $('pad').classList.toggle('dragging',event === 'dragover');
    if (event==='drop') openFiles(Array.from(e.dataTransfer.files));
  });
}
$('cancel').onclick = cancelJob;
document.addEventListener('paste', event => {
  if ($('start').hidden || !event.clipboardData || job) return;
  event.preventDefault();
  const data = event.clipboardData;
  const html = data.getData('text/html');
  const files = Array.from(data.files);
  if (files.length && (!html || !data.getData('text/plain').trim())) return openFiles(files);
  convert(html,data.getData('text/plain'));
});
$('input').oninput = e => {
  if (e.isComposing) return;
  const text = e.target.value;
  e.target.value = '';
  if (text.trim()) convert('', text);
};
$('paste').onclick = async () => {
  try {
    const items = await navigator.clipboard.read();
    const read = async type => {
      const item = items.find(x => x.types.includes(type));
      return item ? (await item.getType(type)).text() : '';
    };
    const html = await read('text/html');
    const image = items.find(item=>item.types.includes('image/png'));
    const text = await read('text/plain');
    if (image && (!html || !text.trim())) {
      return openFiles([new File([await image.getType('image/png')],'Clipboard.png',{type:'image/png'})]);
    }
    convert(html,text);
  } catch {
    $('input').focus();
    $('notice').textContent = l.manual;
  }
};
$('answer').onclick = () => convert(`<h1>${l.note}</h1><ol><li><strong>${l.question}</strong></li><li>${l.example}</li></ol>`);
$('article').onclick = () => convert(`<h1>${l.lake} · ${l.forest}</h1><blockquote>${l.route} 01</blockquote><p><em>${l.distance}</em> · 6 km</p>`);
$('table').onclick = () => convert(`<table><tr><th>${l.route}</th><th>${l.distance}</th></tr><tr><td>${l.lake}</td><td>6 km</td></tr><tr><td>${l.forest}</td><td>4 km</td></tr></table>`);
$('copy').onclick = async () => {
  try { await navigator.clipboard.writeText(editor.value); $('notice').textContent = l.copied; }
  catch { editor.select(); $('notice').textContent = l.manual; }
};
$('save').onclick = () => {
  const a = document.createElement('a');
  const zip = info.assets?.size > 0;
  const data = zip ? pack(editor.value,info.assets) : editor.value;
  a.href = URL.createObjectURL(new Blob([data],{type:zip?'application/zip':'text/markdown;charset=utf-8'}));
  const name = info.name && !info.name.includes('/') ? info.name.replace(/\.[^.]+$/,'') : 'flow';
  a.download = name + (zip ? '.zip' : '.md'); a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
};
$('clear').onclick = () => {
  forgetPictures();
  info = null; editor.value = ''; $('preview').replaceChildren();
  $('start').hidden = false; $('result').hidden = true;
  $('notice').textContent = ''; $('input').focus();
};
$('expand').onclick = () => { dialog.showModal(); frame.src = new URL('reader/?from=paste#lang='+$('lang').value,root).href; };
window.addEventListener('message', e => {
  if (dialog.open && e.origin === location.origin && e.source === frame.contentWindow && e.data?.type === 'flow:ready') {
    frame.contentWindow.postMessage({ type:'flow:markdown', text:editor.value }, location.origin);
  }
});
$('back').onclick = () => dialog.close();
dialog.onclose = () => frame.removeAttribute('src');

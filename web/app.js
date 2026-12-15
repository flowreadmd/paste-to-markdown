import { integrated } from './config.js';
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
const requested = new URLSearchParams(location.search).get('lang');
const system = navigator.language;
const preferred = /^zh-(TW|HK|MO|Hant)/i.test(system) ? 'zh-Hant' : system.split('-')[0];
const has = code => Object.hasOwn(languages,code);
const initial = location.pathname === root.pathname ? preferred : document.documentElement.lang;
let info = null;
let l;
function localize(code) {
  l = languages[code];
  document.documentElement.lang = code;
  document.title = l.title + ' | Flow Paste';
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
  if (info) $('status').textContent = info.lossy ? l.loss : l.done;
  const link = document.querySelector('link[hreflang="'+code+'"]');
  document.querySelector('link[rel=canonical]').href = link.href;
  document.querySelector('meta[name=description]').content = l.faq + ' ' + l.sub;
  const image = new URL('../'+(code.startsWith('zh')?'cover-zh.png':'social.png'),link.href).href;
  const schema = document.querySelector('[type="application/ld+json"]');
  schema.textContent = JSON.stringify({...JSON.parse(schema.textContent), inLanguage:code, description:l.sub, url:link.href, image});
  for (const [name,value] of Object.entries({title:document.title,description:l.sub,url:link.href,image})) {
    document.querySelector('meta[property="og:'+name+'"]').content = value;
  }
}
$('lang').onchange = () => {
  localize($('lang').value);
  const next = new URL($('lang').value+'/',root);
  next.search = location.search;
  next.searchParams.delete('lang');
  history.replaceState(null,'',next);
};
$('mod').textContent = navigator.platform.includes('Mac') ? '⌘' : 'Ctrl';
document.documentElement.classList.toggle('dark', matchMedia('(prefers-color-scheme:dark)').matches);
$('theme').onclick = () => document.documentElement.classList.toggle('dark');
$('expand').hidden = !integrated;
localize(has(requested) ? requested : has(initial) ? initial : 'en');

function preview() {
  const html = marked.parse(editor.value);
  // Keep only text formatting. Never put original clipboard HTML into the document.
  $('preview').innerHTML = DOMPurify.sanitize(html, {
    ALLOWED_TAGS: 'p h1 h2 h3 h4 h5 h6 blockquote pre code strong em del hr br ul ol li table thead tbody tr th td a sup sub'.split(' '),
    ALLOWED_ATTR: ['href','title','start'], ALLOW_DATA_ATTR:false
  });
  for (const a of $('preview').querySelectorAll('a')) {
    if (!/^https?:\/\//i.test(a.getAttribute('href') || '')) a.removeAttribute('href');
    a.rel = 'noopener noreferrer'; a.target = '_blank';
  }
}
editor.oninput = () => { preview(); $('notice').textContent = ''; };
function convert(html, text = '') {
  try {
    info = window.flowConvert(html, text);
    if (!info.markdown.trim()) throw new Error('empty');
    editor.value = info.markdown;
    preview();
    $('start').hidden = true;
    $('result').hidden = false;
    localize($('lang').value);
  } catch {
    $('notice').textContent = l.error;
  }
}
document.addEventListener('paste', event => {
  if ($('start').hidden || !event.clipboardData) return;
  event.preventDefault();
  convert(event.clipboardData.getData('text/html'),event.clipboardData.getData('text/plain'));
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
    convert(await read('text/html'), await read('text/plain'));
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
  a.href = URL.createObjectURL(new Blob([editor.value], {type:'text/markdown;charset=utf-8'}));
  a.download = 'flow.md'; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
};
$('clear').onclick = () => {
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

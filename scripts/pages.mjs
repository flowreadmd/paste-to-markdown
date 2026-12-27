import { copyFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { languages } from '../web/locales.js';

const base = new URL(process.env.SITE_URL || 'https://flowreadmd.com/paste/');
if (!base.pathname.endsWith('/')) throw Error('SITE_URL needs a trailing slash');
const version = name => createHash('sha256').update(readFileSync('dist/'+name)).digest('hex').slice(0,12);
const app = readFileSync('dist/app.js','utf8').replace(/\.\/(config|locales|documents|recognize)\.js/g,
  (path,name) => path+'?v='+version(name+'.js'));
writeFileSync('dist/app.js',app);
const template = readFileSync('web/index.html','utf8').replace(/{{root}}([\w.-]+)/g,
  (path,name) => path+'?v='+version(name));
const url = code => new URL(code + '/', base).href;
const codes = Object.keys(languages);
const alternate = [...codes,'x-default'].map(code =>
  `<link rel="alternate" hreflang="${code}" href="${code==='x-default'?base:url(code)}">`).join('\n');

copyFileSync('media/social.png','dist/social.png');
copyFileSync('media/cover-zh.png','dist/cover-zh.png');
for (const code of ['', ...codes]) {
  const l = languages[code || 'en'];
  const canonical = code ? url(code) : base.href;
  const image = new URL(code.startsWith('zh')?'cover-zh.png':'social.png',base).href;
  const schema = {
    '@context':'https://schema.org', '@type':'WebApplication', name:'Flow Paste',
    url:canonical, inLanguage:code || 'en', description:l.sub, image,
    applicationCategory:'ProductivityApplication', operatingSystem:'Web',
    sameAs:'https://github.com/flowreadmd/paste-to-markdown'
  };
  const data = {...l, code:code || 'en', root:code?'../':'./',
    links: `<link rel="canonical" href="${canonical}">\n<meta property="og:url" content="${canonical}">\n${alternate}
<meta property="og:image" content="${image}">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">${JSON.stringify(schema).replaceAll('<','\\u003c')}</script>`,
    heading:l.lead.replace('Markdown','<em>Markdown</em>'),
    options:codes.map(k=>`<option value="${k}" ${k===code?'selected':''}>${languages[k].name}</option>`).join('')};
  mkdirSync('dist/'+code,{recursive:true});
  writeFileSync('dist/'+code+'/index.html',template.replace(/{{(\w+)}}/g, (_,key)=>data[key]));
}
writeFileSync('dist/sitemap.xml','<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'+
  [base.href,...codes.map(url)].map(href=>'<url><loc>'+href+'</loc></url>').join('\n')+'\n</urlset>');

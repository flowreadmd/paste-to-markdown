import { formats, pageCopy, guideLinks } from '../web/guides.js';
import { copyFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { languages } from '../web/locales.js';

const base = new URL(process.env.SITE_URL || 'https://flowreadmd.com/paste/');
if (!base.pathname.endsWith('/')) throw Error('SITE_URL needs a trailing slash');
const version = name => createHash('sha256').update(readFileSync('dist/'+name)).digest('hex').slice(0,12);
const app = readFileSync('dist/app.js','utf8').replace(/\.\/(config|guides|locales|documents|recognize)\.js/g,
  (path,name) => path+'?v='+version(name+'.js'));
writeFileSync('dist/app.js',app);
const template = readFileSync('web/index.html','utf8').replace(/{{root}}([\w.-]+)/g,
  (path,name) => path+'?v='+version(name));
copyFileSync('media/social.png','dist/social.png');
copyFileSync('media/cover-zh.png','dist/cover-zh.png');
mkdirSync('dist/examples',{recursive:true});
const pages=[];
for (const kind of ['', ...Object.keys(formats)]) {
 const codes = kind ? ['en','zh'] : Object.keys(languages);
 const url = code => new URL(code + '/' + (kind ? kind+'-to-markdown/' : ''), base).href;
 const alternate = [...codes,'x-default'].map(code =>
  `<link rel="alternate" hreflang="${code}" href="${code==='x-default'?(kind?url('en'):base):url(code)}">`).join('\n');
 for (const code of (kind?codes:['', ...codes])) {
  const root=kind?'../../':code?'../':'./';
  const lang=code || 'en';
  const l=pageCopy(languages[lang],lang,kind);
  const canonical = code ? url(code) : base.href;
  pages.push(canonical);
  if (kind) {
    const sample='examples/trail-'+code+'.'+formats[kind].ext;
    copyFileSync(sample,'dist/'+sample);
  }
  const image = new URL(code.startsWith('zh')?'cover-zh.png':'social.png',base).href;
  const schema = {
    '@context':'https://schema.org', '@type':'WebApplication', name:'Flow Markdown Converter',
    url:canonical, inLanguage:code || 'en', description:l.description, image,
    applicationCategory:'ProductivityApplication', operatingSystem:'Web',
    sameAs:'https://github.com/flowreadmd/paste-to-markdown'
  };
  const data = {...l, code:code || 'en', root, kind, otherSamples:kind?'hidden':'',
    guides:guideLinks(lang,kind,l,root),
    links: `<link rel="canonical" href="${canonical}">\n<meta property="og:url" content="${canonical}">\n${alternate}
<meta property="og:image" content="${image}">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">${JSON.stringify(schema).replaceAll('<','\\u003c')}</script>`,
    heading:l.lead.replace('Markdown','<em>Markdown</em>'),
    options:codes.map(k=>`<option value="${k}" ${k===code?'selected':''}>${languages[k].name}</option>`).join('')};
  const dir='dist/'+(code?code+'/':'')+(kind?kind+'-to-markdown/':'');
  mkdirSync(dir,{recursive:true});
  writeFileSync(dir+'index.html',template.replace(/{{(\w+)}}/g, (_,key)=>data[key]));
 }
}
writeFileSync('dist/sitemap.xml','<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'+
  pages.map(href=>'<url><loc>'+href+'</loc></url>').join('\n')+'\n</urlset>');

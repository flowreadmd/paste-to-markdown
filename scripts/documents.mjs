import { build } from 'esbuild';
import { cpSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

// Split by parser so pasting clipboard HTML never loads a document engine.
const output = await build({
  entryPoints:['web/documents.js','web/document-worker.js'],
  bundle:true, splitting:true, format:'esm', minify:true, metafile:true,
  target:'es2022', platform:'browser', outdir:'dist', external:['./vendor/pdf.js']
});
const digest = createHash('sha256').update(readFileSync('dist/document-worker.js')).digest('hex').slice(0,12);
const entry = readFileSync('dist/documents.js','utf8');
writeFileSync('dist/documents.js',entry.replace('./document-worker.js','./document-worker.js?v='+digest));

mkdirSync('dist/vendor/wasm',{recursive:true});
const pdf = 'node_modules/pdfjs-dist/';
for (const name of ['pdf','pdf.worker']) {
  cpSync(pdf+'build/'+name+'.min.mjs','dist/vendor/'+name+'.js');
}
for (const dir of ['standard_fonts','cmaps']) {
  cpSync(pdf+dir,'dist/vendor/'+dir,{recursive:true});
}
for (const name of readdirSync(pdf+'wasm')) {
  if (name.endsWith('_nowasm_fallback.js') || name.startsWith('LICENSE')) {
    cpSync(pdf+'wasm/'+name,'dist/vendor/wasm/'+name);
  }
}

// Include the notices for the actual browser bundle, including transitive packages.
// JSZip ships its browser entry pre-bundled, including the inflater and
// Promise/scheduling shims. They do not appear in the build's module graph.
const packages = new Set(['pdfjs-dist','pako','lie','immediate','setimmediate']);
for (const filename of Object.keys(output.metafile.inputs)) {
  const name = /^node_modules\/((?:@[^/]+\/)?[^/]+)\//.exec(filename)?.[1];
  if (name) packages.add(name);
}
mkdirSync('dist/licenses',{recursive:true});
for (const name of packages) {
  const dir = 'node_modules/'+name;
  const notice = readdirSync(dir).find(n => /^licen[cs]e(\.\w+)?$/i.test(n));
  if (!notice) throw Error('No license for '+name);
  cpSync(dir+'/'+notice,'dist/licenses/'+name.replace('/','-')+'.txt');
}

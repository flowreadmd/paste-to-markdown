import { cpSync, mkdirSync, writeFileSync } from 'node:fs';

// Self-host every runtime, language file and worker. Nothing fetches models
// until a supported picture or a scanned page actually needs text recognition.
const assets = 'dist/ocr/';
mkdirSync(assets, {recursive:true});
const root = 'node_modules/';
for (const file of ['tesseract.esm.min.js','worker.min.js']) {
  cpSync(root+'tesseract.js/dist/'+file,assets+file);
}
for (const file of ['tesseract.min.js.LICENSE.txt','worker.min.js.LICENSE.txt']) {
  cpSync(root+'tesseract.js/dist/'+file, 'dist/licenses/'+file);
}
for (const variant of ['', 'simd-', 'relaxedsimd-']) {
  const file = 'tesseract-core-'+variant+'lstm.wasm.js';
  cpSync(root+'tesseract.js-core/'+file,assets+file);
}
for (const lang of ['chi_sim','eng']) {
  const file = lang+'.traineddata.gz';
  cpSync(root+'@tesseract.js-data/'+lang+'/4.0.0_best_int/'+file,assets+file);
}
cpSync(root+'tesseract.js/LICENSE.md','dist/licenses/Tesseract.js.md');
cpSync(root+'tesseract.js-core/LICENSE','dist/licenses/Tesseract.js-core.txt');
writeFileSync('dist/licenses/Tesseract-data.txt',
  'Tesseract eng and chi_sim traineddata (4.0.0_best_int)\n'+
  'https://github.com/tesseract-ocr/tessdata_best — Apache License 2.0\n'+
  'Packaged by @tesseract.js-data/eng and @tesseract.js-data/chi_sim (MIT).\n'+
  'https://github.com/naptha/tessdata\n');

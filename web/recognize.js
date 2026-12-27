// OCR is a best effort supplement. Neither recognition nor a failed model
// request may block saving the image itself or silently replace user edits.
const base = new URL('./ocr/', import.meta.url);
const url = path => new URL(path,base).href;

async function openEngine() {
  const { default: Tesseract } = await import('./ocr/tesseract.esm.min.js');
  const worker = await Tesseract.createWorker(['chi_sim','eng'],1,{
    workerPath:url('worker.min.js'), workerBlobURL:false,
    corePath:base.href.slice(0,-1), langPath:base.href.slice(0,-1),
    cacheMethod:'none', gzip:true, errorHandler:()=>{}
  });
  return worker;
}

async function recognize(worker, bytes, signal) {
  const image = await createImageBitmap(new Blob([bytes]));
  try {
    if (signal.aborted || !image.width || !image.height) return '';
    const scale = Math.min(2, 2150/Math.max(image.width,image.height),
        Math.sqrt(3800000/(image.width*image.height)));
    const canvas = document.createElement('canvas');
    const w = canvas.width = Math.max(1, Math.round(image.width*scale));
    const h = canvas.height = Math.max(1, Math.round(image.height*scale));
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = 'white';
    ctx.fillRect(0,0,w,h);
    ctx.drawImage(image,0,0,w,h);
    const {data} = await worker.recognize(canvas);
    if (data.confidence < 42 || !data.text.trim()) return '';
    // Treat recognized text as literal text, including Markdown delimiters.
    return data.text.trim().slice(0,40000)
      .replace(/([\u3400-\u9fff]) +(?=[\u3400-\u9fff])/g,'$1')
      .replace(/([^\n])\n(?=[^\n])/g,'$1  \n')
      .replace(/([\\`*_[\]<>#|~])/g,'\\$1');
  } finally { image.close(); }
}

export async function readPictures(result, file, signal, progress) {
  if (!result.assets.size || !/\.(pdf|png|jpe?g|webp)$/i.test(file.name) ||
      !window.WebAssembly || !window.Worker || !window.createImageBitmap) return result;
  const pages = [...result.assets].filter(([key]) =>
    !/\.pdf$/i.test(file.name) || key.startsWith('assets/page-')).slice(0,5);
  if (!pages.length || signal.aborted) return result;
  let worker, finished = false, timer, stop;
  const fallback = new Promise(resolve => {
    stop = resolve;
    timer = setTimeout(resolve, 19000);
    signal.addEventListener('abort',stop,{once:true});
  });
  let markdown = result.markdown;
  async function extract() {
    const instance = await openEngine();
    if (finished) return instance.terminate();
    worker = instance;
    for (const [i,[path,bytes]] of pages.entries()) {
      if (finished || signal.aborted) return;
      progress(i+1,pages.length);
      const text = await recognize(worker,bytes,signal);
      if (text && !finished) {
        const needle = new RegExp('!\\[\\d*\\]\\('+path.replace('.','\\.')+'\\)');
        markdown = markdown.replace(needle, match=>text+'\n\n'+match);
      }
    }
  }
  try {
    await Promise.race([extract(),fallback]);
  } catch {
    // The original image and already recognized pages remain available.
  } finally {
    finished = true;
    clearTimeout(timer);
    signal.removeEventListener('abort',stop);
    if (worker) await worker.terminate().catch(()=>{});
  }
  signal.throwIfAborted();
  return {...result, markdown};
}

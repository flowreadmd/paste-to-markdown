// Shared by the static generator and the language switcher. All copy is bundled.
export const formats = {
  pdf: {
    ext:'pdf',
    en:['PDF to Markdown','Convert PDF to Markdown with Local OCR',
      'Drop a PDF to extract its text. Scanned pages stay attached as images, even if OCR misses a word.',
      'How are scanned pages handled?',
      'The browser reads the text layer first. For each PDF it tries English and Simplified Chinese OCR on the first five scanned pages. Page images remain available in the ZIP. A multi-column layout, an equation or a table may need a second look.',
      'Trail report · PDF','The sample contains a title, a route and two short sections. Try converting it, then edit a line or download the Markdown. PDFs can have up to 120 pages and must fit within 32 MiB.'],
    zh:['PDF 转 Markdown','PDF 转 Markdown · 本地识别扫描页',
      '拖入 PDF，提取可编辑的文字。扫描页保留原图，识别不完整也能直接下载。',
      '扫描件和普通 PDF 会怎样处理？',
      '先读取可用的文字层。每份 PDF 的前 5 个扫描页会尝试识别简体中文和英文，扫描页图像随 Markdown 一起打包。双栏排版、公式和复杂表格可能需要对照原页核对。',
      '徒步路线报告 · PDF','示例含标题、路线和两节正文。试转后可以直接改一行文字，或下载 Markdown。单份 PDF 最多 120 页，文件不超过 32 MiB。']
  },
  word: {
    ext:'docx',
    en:['Word to Markdown','Word to Markdown · DOCX with Images',
      'Drop a DOCX to convert headings, lists and tables. Download the Markdown with its embedded pictures.',
      'Where do the Word images go?',
      'Supported embedded images are saved in the assets folder beside note.md. Unzip the folder before opening the note. Copying the text alone keeps the references but leaves the pictures behind. Save older .doc files as .docx first.',
      'Walk schedule · DOCX','The Word sample includes a table and an illustrated route. Compare the preview with the Markdown, then download the ZIP to keep both files.'],
    zh:['Word 转 Markdown','Word 转 Markdown · 保留 DOCX 表格和图片',
      '拖入 DOCX，提取标题、列表和表格。文档里的配图随 Markdown 一起下载。',
      'Word 里的图片保存在哪里？',
      '可以读取的内嵌图片会放进 ZIP 的 assets 文件夹，和 note.md 一起解压后再打开。复制按钮只复制 Markdown 文字和图片引用。旧版 .doc 文件请先另存为 .docx。',
      '徒步行程表 · DOCX','示例里有一张行程表和一幅路线图。试转后可对照预览查看表格，下载 ZIP 查看原始配图。']
  },
  image: {
    ext:'png',
    en:['Image to Markdown','Image to Markdown · Screenshot OCR',
      'Paste a screenshot or drop a PNG, JPEG or WebP. Edit the recognized text and keep the original picture.',
      'What if the screenshot is hard to read?',
      'The browser loads OCR resources on first use and tries to read English and Simplified Chinese. Small type, handwriting and table layouts can be tricky. Even if no text is found, you can download the picture with the Markdown.',
      'Meeting details · PNG','Use the sample to check how a time, a distance and a place appear in the result. You can compare them with the original picture in the preview.'],
    zh:['图片转 Markdown','图片转 Markdown · 粘贴截图本地识字',
      '粘贴截图或拖入 PNG、JPEG、WebP。自动提取可编辑文字，同时保留原图。',
      '如果截图里的字太小，识别不出来怎么办？',
      '首次使用会加载本地识字资源，支持简体中文和英文。小字、手写内容和表格布局可能有误。即使没有识别出文字，也能直接下载 Markdown 和原图。',
      '集合通知 · PNG','试转这张集合通知，看看时间、里程和地点能否提取出来。原图留在预览里，随时可以对照。']
  }
};

export function pageCopy(base,code,kind) {
  const item = formats[kind];
  if (!item) return {...base, description:code==='zh'
    ? 'PDF、Word、Excel、HTML 和图片一键转 Markdown。粘贴截图、网页或 AI 回答，在浏览器本地转换，编辑后下载 Markdown 和配图。'
    : code==='en' ? 'Convert PDF, DOCX, Excel, HTML and images to Markdown locally in your browser. Paste a screenshot or AI answer. Edit the result and download it with images.'
    : base.sub+' '+base.faq};
  const [lead,title,sub,faq,help,sample,detail] = item[code];
  return {...base,lead,title,sub,faq,help,sample,detail,description:sub+(code==='zh'?'':' ')+detail};
}
export function guideLinks(code,kind,l,base) {
  if (!['zh','en'].includes(code)) return '';
  const zh=code==='zh';
  const demo=kind ? `<section class="demo">
    <div><h2>${l.sample}</h2><p>${l.detail}</p></div>
    <div><button type="button" id="runSample">${zh?'试转示例':'Try this file'} ↗</button>
    <a download href="${base}examples/trail-${code}.${formats[kind].ext}">${zh?'下载原件':'Download original'}</a></div>
  </section>`:'';
  const links=Object.entries(formats).filter(([key])=>key!==kind).map(([key,v])=>
    `<a href="${base}${code}/${key}-to-markdown/">${v[code][0]}</a>`);
  if(kind) links.unshift(`<a href="${base}${code}/">${zh?'全部格式':'All formats'}</a>`);
  return demo+`<div class="related">${links.join('')}</div>`;
}

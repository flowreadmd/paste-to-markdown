import { DOMParser } from '@xmldom/xmldom';

const children = (root, name) =>
  Array.from(root?.childNodes || []).filter(n => n.localName === name);
const tags = (root, name) => Array.from(root.getElementsByTagNameNS('*', name));
const content = item => tags(item,'t').map(t => t.textContent).join('');

function xml(bytes) {
  if (!bytes) throw Error('invalid');
  const text = new TextDecoder('utf-8', {fatal:true}).decode(bytes);
  if (/<!DOCTYPE|<!ENTITY/i.test(text)) throw Error('invalid');
  const doc = new DOMParser({errorHandler:() => { throw Error('invalid'); }})
    .parseFromString(text, 'application/xml');
  if (!doc?.documentElement) throw Error('invalid');
  return doc.documentElement;
}

function column(name, fallback) {
  if (!name) return fallback;
  const letters = /^([A-Z]+)[1-9]\d*$/.exec(name)?.[1];
  if (!letters) throw Error('invalid');
  return [...letters].reduce((n,c) => n*26 + c.charCodeAt(0) - 64, 0) - 1;
}

function valueFormat(styles) {
  if (!styles) return () => 'General';
  const root = xml(styles);
  const formats = new Map(tags(root,'numFmt').map(n =>
    [n.getAttribute('numFmtId'), n.getAttribute('formatCode')]));
  const ids = children(tags(root,'cellXfs')[0], 'xf').map(n => n.getAttribute('numFmtId'));
  return index => {
    const id = ids[index];
    if ([14,15,16,17].includes(+id)) return 'yyyy-mm-dd';
    if (+id === 22) return 'yyyy-mm-dd hh:mm';
    if (+id === 9 || +id === 10) return '0%';
    return formats.get(id) || 'General';
  };
}

// Read cached values, never run formulas. Preserve date and zero-padded identifiers.
function displayed(value, fmt, epoch) {
  if (!value || !Number.isFinite(+value)) return value;
  if (/^0{2,32}$/.test(fmt)) return value.padStart(fmt.length,'0');
  if (/^0(?:\.0+)?%$/.test(fmt)) return Number((+value*100).toPrecision(12)) + '%';
  if (/[yd]/i.test(fmt.replace(/".*?"|\[[^\]]*\]/g,'')) && +value >= 0 && +value < 3000000) {
    const day = epoch ? 24107 : (+value < 60 ? 25568 : 25569);
    const iso = new Date(Math.round((+value-day)*86400000)).toISOString();
    return /[hs]/i.test(fmt) ? iso.slice(0,19).replace('T',' ') : iso.slice(0,10);
  }
  return value;
}

export function workbook(parts, table) {
  const root = xml(parts['xl/workbook.xml']);
  const rels = xml(parts['xl/_rels/workbook.xml.rels']);
  const targets = new Map(tags(rels,'Relationship')
    .filter(r => r.getAttribute('TargetMode') !== 'External')
    .map(r => [r.getAttribute('Id'), r.getAttribute('Target')]));
  const strings = parts['xl/sharedStrings.xml']
    ? tags(xml(parts['xl/sharedStrings.xml']), 'si').map(content) : [];
  const fmt = valueFormat(parts['xl/styles.xml']);
  const epoch = /^(1|true)$/.test(tags(root,'workbookPr')[0]?.getAttribute('date1904'));
  const results = [];
  let partial = false;
  let cells = 0;
  let length = 0;
  for (const sheet of tags(root, 'sheet')) {
    if (/hidden/i.test(sheet.getAttribute('state'))) continue;
    if (results.length >= 64) throw Error('limit');
    const target = targets.get(sheet.getAttribute('r:id'));
    if (!target) { partial = true; continue; }
    const path = target.startsWith('/') ? target.slice(1) : 'xl/' + target.replace(/^\.\//,'');
    if (!/^xl\/worksheets\/[^/]+\.xml$/.test(path) || !parts[path]) {
      partial = true;
      continue;
    }
    const doc = xml(parts[path]);
    if (tags(doc, 'mergeCells').length || tags(doc,'drawing').length) partial = true;
    const rows = [];
    const hidden = tags(doc,'col').filter(c => /^(1|true)$/.test(c.getAttribute('hidden')))
      .map(c => [+c.getAttribute('min'), +c.getAttribute('max')]);
    for (const record of tags(doc,'row')) {
      if (/^(1|true)$/.test(record.getAttribute('hidden'))) continue;
      const row = [];
      for (const field of children(record,'c')) {
        if (++cells > 100000) throw Error('limit');
        const i = column(field.getAttribute('r'), row.length);
        if (hidden.some(([min,max]) => min <= i+1 && i+1 <= max)) continue;
        const type = field.getAttribute('t');
        let value = children(field,'v')[0]?.textContent || '';
        if (type === 'inlineStr') value = content(field);
        else if (type === 's') value = strings[+value] ?? '';
        else if (type === 'b') value = value === '1' ? 'TRUE' : 'FALSE';
        else if (type === 'n' || !type) value = displayed(value, fmt(+field.getAttribute('s')), epoch);
        if (children(field,'f').length && !value) partial = true;
        if (!value) continue;
        length += value.length;
        if (i >= 128 || length > 4*1024*1024) throw Error('limit');
        row[i] = value;
      }
      if (row.length) rows.push(row);
    }
    if (!rows.length) continue;
    const name = sheet.getAttribute('name').replace(/[\r\n]/g,' ').replace(/([\\`*_<>\[\]])/g,'\\$1');
    results.push('## '+name+'\n\n'+table(rows));
  }
  return {markdown:results.join('\n\n'), partial};
}

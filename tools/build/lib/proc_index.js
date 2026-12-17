/**
 * The admin proc browser's description index (code/modules/admin/callproc/proc_browser.dm).
 *
 * The game lists a target's procs itself at runtime (typesof() up the parent_type chain), so
 * this index only carries what the runtime can't see: the argument list and the description of
 * every documented proc or verb. A description is the `///` or `/** *\/` doc comment right above
 * the definition (the comments dmdoc reads), or failing that a verb's `set desc`. Undocumented
 * definitions are left out.
 *
 * Written to strings/proc_index.json, which is gitignored and shipped by tools/deploy.sh. The
 * browser still lists every proc without it, only without arguments and descriptions.
 * Ported from Civ13's scripts/build_proc_index.py.
 */
import fs from 'fs';

export const PROC_INDEX_OUTPUT = 'strings/proc_index.json';

const INCLUDE = /^#include\s+"([^"]+\.dm)"/gm;
// A full-path definition at column 0: /type/proc/name(, /type/verb/name(, /type/name( or /proc/name(
const FULL_DEF = /^(\/\w[\w/]*?)?\/(?:(proc|verb)\/)?(\w+)\s*\((.*)$/;
const GLOBAL_DEF = /^\/(proc|verb)\/(\w+)\s*\((.*)$/;
const TYPE_LINE = /^(\/?\w[\w/]*)\s*(?:\/\/.*)?$/;
const NESTED_DEF = /^(?:(proc|verb)\/)?(\w+)\s*\((.*)$/;
const SET_DESC = /^\s+set\s+desc\s*=\s*"((?:[^"\\]|\\.)*)"/;
const SET_NAME = /^\s+set\s+name\s*=\s*"((?:[^"\\]|\\.)*)"/;
const KEYWORDS = new Set(['if', 'for', 'while', 'switch', 'return', 'spawn', 'del', 'sleep', 'else', 'do', 'try', 'catch', 'set', 'var', 'new']);

const squash = (text) => text.replace(/\s+/g, ' ').trim();

/** A definition's argument list never runs this many lines; past it the parentheses don't match. */
const MAX_ARG_LINES = 64;

/**
 * The text between the definition's parentheses, read through the closing one on whatever
 * line it is. If it is never found, only the first line is kept, marked as cut short.
 */
const splitArgs = (rest, lines, index) => {
  let text = rest;
  let depth = 1;
  let out = '';
  let i = index;
  for (;;) {
    let inStr = null;
    for (const ch of text) {
      if (inStr) {
        out += ch;
        if (ch === inStr) {
          inStr = null;
        }
        continue;
      }
      if (ch === '"' || ch === "'") {
        inStr = ch;
      } else if (ch === '(') {
        depth++;
      } else if (ch === ')') {
        depth--;
        if (depth === 0) {
          return squash(out);
        }
      }
      out += ch;
    }
    i++;
    if (i >= lines.length || i - index > MAX_ARG_LINES) {
      return `${squash(rest)} ...`;
    }
    text = lines[i];
    out += ' ';
  }
};

const cleanDoc = (docLines) => squash(docLines
  .map((line) => {
    let s = line.trim();
    if (s.startsWith('///')) {
      s = s.slice(3);
    } else {
      s = s.replace(/^\/\*\*/, '').replace(/\*\/$/, '').replace(/^\*(?!\*)/, '');
    }
    return s.trim();
  })
  .filter(Boolean)
  .join(' '));

/** The `///` run or `/** *\/` block that ends right above line `index`. */
const docAbove = (lines, index) => {
  const i = index - 1;
  if (i < 0) {
    return '';
  }
  if (lines[i].trim().startsWith('///')) {
    let start = i;
    while (start - 1 >= 0 && lines[start - 1].trim().startsWith('///')) {
      start--;
    }
    return cleanDoc(lines.slice(start, i + 1));
  }
  if (lines[i].trimEnd().endsWith('*/')) {
    let start = i;
    while (start >= 0 && !lines[start].includes('/**') && index - start < 60) {
      if (start < i && lines[start].includes('/*')) {
        return '';
      }
      start--;
    }
    if (start >= 0 && lines[start].includes('/**')) {
      return cleanDoc(lines.slice(start, i + 1));
    }
  }
  return '';
};

const bodySettings = (lines, index) => {
  let desc = '';
  let name = '';
  for (const line of lines.slice(index + 1, index + 8)) {
    if (line.trim() && !/^\s/.test(line)) {
      break;
    }
    let m = SET_DESC.exec(line);
    if (m) {
      desc = m[1];
    }
    m = SET_NAME.exec(line);
    if (m) {
      name = m[1];
    }
  }
  return { desc, name };
};

const indentOf = (line) => line.length - line.replace(/^\t+/, '').length;

const scan = (text, entries) => {
  const lines = text.split(/\r?\n/);
  // Open blocks, innermost last: [indent, kind, path] with kind type, procblock, body or other.
  const stack = [];
  let comment = false;
  lines.forEach((line, index) => {
    const stripped = line.trim();
    if (comment) {
      if (stripped.includes('*/')) {
        comment = false;
      }
      return;
    }
    if (!stripped || stripped.startsWith('//') || stripped.startsWith('#')) {
      return;
    }
    if (stripped.startsWith('/*')) {
      if (!stripped.slice(2).includes('*/')) {
        comment = true;
      }
      return;
    }
    const ind = line[0] === '\t' ? indentOf(line) : (/^\s/.test(line) ? 99 : 0);
    while (stack.length && stack[stack.length - 1][0] >= ind) {
      stack.pop();
    }
    const parent = stack.length ? stack[stack.length - 1] : null;
    let found = null;
    if (ind === 0) {
      let m = GLOBAL_DEF.exec(line);
      if (m) {
        found = ['', m[1], m[2], m[3]];
      } else {
        m = FULL_DEF.exec(line);
        if (m && m[1] && !`${m[1]}/`.includes('/var/') && !m[1].endsWith('/var')) {
          found = [m[1], m[2], m[3], m[4]];
        }
      }
      if (found) {
        stack.push([0, 'body', null]);
      } else {
        m = TYPE_LINE.exec(line);
        if (m) {
          const typePath = '/' + m[1].replace(/^\/+/, '');
          const kind = (typePath.endsWith('/proc') || typePath.endsWith('/verb')) ? 'procblock' : 'type';
          stack.push([0, kind, typePath]);
        } else {
          stack.push([0, 'other', null]);
        }
      }
    } else if (parent && (parent[1] === 'type' || parent[1] === 'procblock')) {
      let m = NESTED_DEF.exec(stripped);
      if (m && !KEYWORDS.has(m[2]) && !stripped.split('(')[0].includes('=')) {
        if (parent[1] === 'procblock') {
          const cut = parent[2].lastIndexOf('/');
          found = [parent[2].slice(0, cut), parent[2].slice(cut + 1), m[2], m[3]];
        } else {
          found = [parent[2], m[1], m[2], m[3]];
        }
        stack.push([ind, 'body', null]);
      } else {
        m = TYPE_LINE.exec(stripped);
        if (m && parent[1] === 'type' && !KEYWORDS.has(m[1])) {
          const seg = m[1];
          const full = parent[2].replace(/\/+$/, '') + '/' + seg.replace(/^\/+/, '');
          stack.push([ind, (seg === 'proc' || seg === 'verb') ? 'procblock' : 'type', full]);
        } else {
          stack.push([ind, 'other', null]);
        }
      }
    } else {
      stack.push([ind, 'other', null]);
    }
    if (!found) {
      return;
    }
    let [typePath, kind, name, rest] = found;
    if (typePath.startsWith('/')) {
      typePath = typePath.replace(/\/+$/, '');
    }
    if (typePath === '/proc' || typePath === '/verb') {
      kind = typePath.slice(1);
      typePath = '';
    }
    const doc = docAbove(lines, index);
    const settings = bodySettings(lines, index);
    const desc = doc || settings.desc.replace(/\\"/g, '"');
    if (!desc) {
      return;
    }
    const key = `${typePath}:${name}`;
    // The first documented definition of a key wins, so a later override
    // without its own comment never hides the base description.
    if (!(key in entries)) {
      const entry = [splitArgs(rest, lines, index), desc];
      if (settings.name) {
        entry.push(settings.name);
      }
      entries[key] = entry;
    }
  });
};

/** Reads every file the .dme includes and writes the index. Returns the entry count. */
export const buildProcIndex = (dme) => {
  const entries = {};
  const includes = fs.readFileSync(dme, 'utf-8').matchAll(INCLUDE);
  for (const [, rel] of includes) {
    const path = rel.replace(/\\/g, '/');
    if (fs.existsSync(path)) {
      scan(fs.readFileSync(path, 'utf-8'), entries);
    }
  }
  const keys = Object.keys(entries).sort();
  const body = keys.map((key) => `${JSON.stringify(key)}: ${JSON.stringify(entries[key])}`).join(',\n');
  fs.writeFileSync(PROC_INDEX_OUTPUT, `{\n${body}\n}\n`);
  return keys.length;
};

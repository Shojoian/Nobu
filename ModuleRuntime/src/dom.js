// HTML parsing for modules, on cheerio: Mangayomi's Document and Element, and Seanime's LoadDoc.

import * as cheerio from 'cheerio';
import { textContent } from 'domutils';

/** Pseudo-classes jsoup has and CSS doesn't, which Mangayomi sources use. */
const ownText = (element) =>
  (element.children || []).filter((child) => child.type === 'text').map((child) => child.data).join('');
const allText = (element) => textContent(element);
const toRegExp = (value) => {
  try { return new RegExp(value); } catch { return new RegExp(value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')); }
};

export const pseudos = {
  containsOwn: (element, value) => ownText(element).toLowerCase().includes(String(value).toLowerCase()),
  containsWholeText: (element, value) => allText(element).includes(String(value)),
  containsWholeOwnText: (element, value) => ownText(element).includes(String(value)),
  containsData: (element, value) => allText(element).includes(String(value)),
  matches: (element, value) => toRegExp(value).test(allText(element)),
  matchesOwn: (element, value) => toRegExp(value).test(ownText(element)),
  matchesWholeText: (element, value) => toRegExp(value).test(allText(element)),
  matchesWholeOwnText: (element, value) => toRegExp(value).test(ownText(element)),
};

/** jsoup matches :contains without regard to case; CSS-select's is case-sensitive. */
function fixSelector(selector) {
  return String(selector).replace(/:contains\(/g, ':icontains(');
}

pseudos.icontains = (element, value) => {
  const needle = String(value).replace(/^["']|["']$/g, '').toLowerCase();
  return allText(element).toLowerCase().includes(needle);
};

export function loadHtml(html, fragment = false) {
  return cheerio.load(String(html ?? ''), { pseudos }, !fragment);
}

function safeFind($, selection, selector) {
  try {
    return selection.find(fixSelector(selector));
  } catch {
    return $([]);
  }
}

function rawFind($, selection, selector) {
  try {
    return selection.find(String(selector));
  } catch {
    return $([]);
  }
}

// ---- Mangayomi ----

function regAttr(html, name) {
  const match = new RegExp(`${name}="([^"]+)"`).exec(html);
  return match ? match[1] : '';
}

export class MElement {
  constructor($, node) {
    this._$ = $;
    this._node = node || null;
  }
  get _sel() { return this._node ? this._$(this._node) : this._$([]); }
  getString(type) {
    switch (type) {
      case 'text': return this.text;
      case 'outerHtml': return this.outerHtml;
      case 'innerHtml': return this.innerHtml;
      default: return this[type] ?? '';
    }
  }
  get text() { return this._node ? this._sel.text() : ''; }
  get outerHtml() { return this._node ? this._$.html(this._node) : ''; }
  get innerHtml() { return this._node ? this._sel.html() || '' : ''; }
  get className() { return this._node ? this._sel.attr('class') || '' : ''; }
  get localName() { return this._node && this._node.name ? this._node.name : ''; }
  get namespaceUri() { return this._node ? this._node.namespace || 'http://www.w3.org/1999/xhtml' : ''; }
  get getSrc() { return regAttr(this.outerHtml, 'src'); }
  get getImg() { return regAttr(this.outerHtml, 'img'); }
  get getHref() { return regAttr(this.outerHtml, 'href'); }
  get getDataSrc() { return regAttr(this.outerHtml, 'data-src'); }
  getElementSibling(type) {
    return type === 'nextElementSibling' ? this.nextElementSibling : this.previousElementSibling;
  }
  get previousElementSibling() { return new MElement(this._$, this._sel.prev().get(0)); }
  get nextElementSibling() { return new MElement(this._$, this._sel.next().get(0)); }
  get parent() { return new MElement(this._$, this._sel.parent().get(0)); }
  get children() { return this._sel.children().toArray().map((node) => new MElement(this._$, node)); }
  getElementsListBy(type, name) {
    if (type === 'children') return this.children;
    if (type === 'getElementsByTagName') return this.getElementsByTagName(name);
    return this.getElementsByClassName(name);
  }
  getElementsByTagName(name) { return this.select(String(name)); }
  getElementsByClassName(name) { return this.select('.' + String(name).trim().split(/\s+/).join('.')); }
  attr(name) {
    if (!this._node) return '';
    const value = this._sel.attr(String(name));
    return value === undefined ? '' : value;
  }
  hasAttr(name) { return this._node ? this._sel.attr(String(name)) !== undefined : false; }
  selectFirst(selector) {
    if (!this._node) return new MElement(this._$, null);
    return new MElement(this._$, safeFind(this._$, this._sel, selector).get(0));
  }
  select(selector) {
    if (!this._node) return [];
    return safeFind(this._$, this._sel, selector).toArray().map((node) => new MElement(this._$, node));
  }
  xpathFirst() { return ''; }
  xpath() { return []; }
  toString() { return this.outerHtml; }
}

export class MDocument extends MElement {
  constructor(html) {
    const $ = loadHtml(html);
    super($, $.root().get(0));
    this.html = String(html ?? '');
  }
  getElement(type) {
    if (type === 'body') return this.body;
    if (type === 'head') return this.head;
    return this.documentElement;
  }
  get body() { return new MElement(this._$, this._$('body').get(0)); }
  get head() { return new MElement(this._$, this._$('head').get(0)); }
  get documentElement() { return new MElement(this._$, this._$('html').get(0)); }
  get parent() { return new MElement(this._$, null); }
  get outerHtml() { return this._$.html(); }
  getElementById(id) { return new MElement(this._$, this._$.root().find(`[id="${String(id).replace(/"/g, '\\"')}"]`).get(0)); }
}

// ---- Seanime ----

/** goquery's Selection, as Seanime's LoadDoc returns it. */
export class DocSelection {
  constructor($, selection) {
    this._$ = $;
    this._s = selection;
  }
  _wrap(selection) { return new DocSelection(this._$, selection); }
  _each(callback) { return this._s.toArray().map((node, index) => callback(index, this._wrap(this._$(node)))); }
  _predicate(test) {
    if (typeof test === 'function') return (index, node) => test(index, this._wrap(this._$(node)));
    return (test);
  }
  attr(name) { return this._s.attr(name); }
  attrs() { return { ...(this._s.get(0)?.attribs || {}) }; }
  children(selector) { return this._wrap(selector ? this._s.children((selector)) : this._s.children()); }
  closest(selector) { return this._wrap(this._s.closest((selector))); }
  contents() { return this._wrap(this._s.contents()); }
  contentsFiltered(selector) { return this._wrap(this._s.contents().filter((selector))); }
  data(name) { return this._s.attr('data-' + name); }
  each(callback) { this._each(callback); return this; }
  end() { return this._wrap(this._s.end()); }
  eq(index) { return this._wrap(this._s.eq(index)); }
  filter(test) { return this._wrap(this._s.filter(this._predicate(test))); }
  find(selector) { return this._wrap(rawFind(this._$, this._s, selector)); }
  first() { return this._wrap(this._s.first()); }
  has(selector) { return this._wrap(this._s.has((selector))); }
  hasClass(name) { return this._s.hasClass(name); }
  text() { return this._s.text(); }
  html() { return this._s.length ? this._s.html() : null; }
  outerHtml() { return this._s.length ? this._$.html(this._s.first()) : null; }
  is(test) { return this._s.is(this._predicate(test)); }
  last() { return this._wrap(this._s.last()); }
  length() { return this._s.length; }
  size() { return this._s.length; }
  map(callback) { return this._each(callback); }
  next(selector) { return this._wrap(selector ? this._s.next((selector)) : this._s.next()); }
  nextAll(selector) { return this._wrap(selector ? this._s.nextAll((selector)) : this._s.nextAll()); }
  nextUntil(selector, filter) { return this._wrap(this._s.nextUntil((selector), filter)); }
  not(test) { return this._wrap(this._s.not(this._predicate(test))); }
  parent(selector) { return this._wrap(selector ? this._s.parent((selector)) : this._s.parent()); }
  parents(selector) { return this._wrap(selector ? this._s.parents((selector)) : this._s.parents()); }
  parentsUntil(selector, filter) { return this._wrap(this._s.parentsUntil((selector), filter)); }
  prev(selector) { return this._wrap(selector ? this._s.prev((selector)) : this._s.prev()); }
  prevAll(selector) { return this._wrap(selector ? this._s.prevAll((selector)) : this._s.prevAll()); }
  prevUntil(selector, filter) { return this._wrap(this._s.prevUntil((selector), filter)); }
  siblings(selector) { return this._wrap(selector ? this._s.siblings((selector)) : this._s.siblings()); }
}

export function LoadDoc(html) {
  const $ = loadHtml(html);
  const root = $.root();
  const select = (selector) => new DocSelection($, rawFind($, root, selector));
  return select;
}

export class Doc extends DocSelection {
  constructor(html) {
    const $ = loadHtml(html);
    super($, $.root());
  }
}

export { cheerio };

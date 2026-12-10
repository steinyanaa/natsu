// Minimal DOM shim sufficient for mounting React 19 components via react-dom/client in Vitest's node environment.

type Listener = (event: MiniEvent) => void;

export class MiniEvent {
  type: string;
  bubbles: boolean;
  cancelable: boolean;
  defaultPrevented = false;
  cancelBubble = false;
  target: unknown = null;
  currentTarget: unknown = null;
  ctrlKey = false;
  metaKey = false;
  key = "";

  constructor(type: string, init: Record<string, unknown> = {}) {
    this.type = type;
    this.bubbles = Boolean(init.bubbles);
    this.cancelable = Boolean(init.cancelable);
    Object.assign(this, init);
  }

  preventDefault() {
    this.defaultPrevented = true;
  }

  stopPropagation() {
    this.cancelBubble = true;
  }

  stopImmediatePropagation() {
    this.cancelBubble = true;
  }
}

class MiniStyle {
  private props = new Map<string, string>();
  cssText = "";

  setProperty(name: string, value: string) {
    this.props.set(name, String(value));
  }

  removeProperty(name: string) {
    const prev = this.props.get(name) ?? "";
    this.props.delete(name);
    return prev;
  }

  getPropertyValue(name: string) {
    return this.props.get(name) ?? "";
  }
}

class MiniClassList {
  private set = new Set<string>();
  private sync: (val: string) => void;

  constructor(sync: (val: string) => void) {
    this.sync = sync;
  }

  setFromString(val: string) {
    this.set = new Set(val.split(/\s+/).filter(Boolean));
  }

  add(...tokens: string[]) {
    for (const t of tokens) if (t) this.set.add(t);
    this.sync([...this.set].join(" "));
  }

  remove(...tokens: string[]) {
    for (const t of tokens) this.set.delete(t);
    this.sync([...this.set].join(" "));
  }

  toggle(token: string, force?: boolean) {
    const next = force === undefined ? !this.set.has(token) : force;
    if (next) this.set.add(token);
    else this.set.delete(token);
    this.sync([...this.set].join(" "));
    return next;
  }

  contains(token: string) {
    return this.set.has(token);
  }
}

export class MiniNode {
  nodeType: number;
  nodeName: string;
  ownerDocument: MiniDocument | null = null;
  parentNode: MiniNode | null = null;
  childNodes: MiniNode[] = [];
  protected listeners = new Map<string, Set<Listener>>();

  constructor(nodeType: number, nodeName: string, ownerDocument: MiniDocument | null) {
    this.nodeType = nodeType;
    this.nodeName = nodeName;
    this.ownerDocument = ownerDocument;
  }

  get firstChild(): MiniNode | null {
    return this.childNodes[0] ?? null;
  }

  get lastChild(): MiniNode | null {
    return this.childNodes[this.childNodes.length - 1] ?? null;
  }

  get nextSibling(): MiniNode | null {
    if (!this.parentNode) return null;
    const idx = this.parentNode.childNodes.indexOf(this);
    return idx >= 0 ? (this.parentNode.childNodes[idx + 1] ?? null) : null;
  }

  get previousSibling(): MiniNode | null {
    if (!this.parentNode) return null;
    const idx = this.parentNode.childNodes.indexOf(this);
    return idx > 0 ? (this.parentNode.childNodes[idx - 1] ?? null) : null;
  }

  get textContent(): string {
    return this.childNodes.map((c) => c.textContent).join("");
  }

  set textContent(value: string) {
    for (const child of this.childNodes) child.parentNode = null;
    this.childNodes = [];
    if (value) {
      const text = new MiniText(value, this.ownerDocument);
      this.appendChild(text);
    }
  }

  appendChild<T extends MiniNode>(child: T): T {
    if (child.parentNode) child.parentNode.removeChild(child);
    child.parentNode = this;
    this.childNodes.push(child);
    return child;
  }

  insertBefore<T extends MiniNode>(child: T, refNode: MiniNode | null): T {
    if (!refNode) return this.appendChild(child);
    if (child.parentNode) child.parentNode.removeChild(child);
    const idx = this.childNodes.indexOf(refNode);
    child.parentNode = this;
    if (idx < 0) this.childNodes.push(child);
    else this.childNodes.splice(idx, 0, child);
    return child;
  }

  removeChild<T extends MiniNode>(child: T): T {
    const idx = this.childNodes.indexOf(child);
    if (idx >= 0) {
      this.childNodes.splice(idx, 1);
      child.parentNode = null;
    }
    return child;
  }

  contains(other: MiniNode | null): boolean {
    let cur = other;
    while (cur) {
      if (cur === this) return true;
      cur = cur.parentNode;
    }
    return false;
  }

  addEventListener(type: string, listener: Listener) {
    let set = this.listeners.get(type);
    if (!set) {
      set = new Set();
      this.listeners.set(type, set);
    }
    set.add(listener);
  }

  removeEventListener(type: string, listener: Listener) {
    this.listeners.get(type)?.delete(listener);
  }

  dispatchEvent(event: MiniEvent): boolean {
    if (!event.target) event.target = this;
    let cur: MiniNode | null = this;
    while (cur) {
      event.currentTarget = cur;
      const handlers = cur.listeners.get(event.type);
      if (handlers) {
        for (const fn of [...handlers]) fn(event);
      }
      if (!event.bubbles || event.cancelBubble) break;
      cur = cur.parentNode;
    }
    return !event.defaultPrevented;
  }
}

export class MiniText extends MiniNode {
  private _data: string;

  constructor(data: string, ownerDocument: MiniDocument | null) {
    super(3, "#text", ownerDocument);
    this._data = String(data);
  }

  get nodeValue(): string {
    return this._data;
  }

  set nodeValue(val: string) {
    this._data = String(val);
  }

  get data(): string {
    return this._data;
  }

  set data(val: string) {
    this._data = String(val);
  }

  override get textContent(): string {
    return this._data;
  }

  override set textContent(val: string) {
    this._data = String(val);
  }
}

export class MiniComment extends MiniNode {
  data: string;
  constructor(data: string, ownerDocument: MiniDocument | null) {
    super(8, "#comment", ownerDocument);
    this.data = data;
  }
}

export class MiniElement extends MiniNode {
  tagName: string;
  namespaceURI: string;
  private attrs = new Map<string, string>();
  style = new MiniStyle();
  classList: MiniClassList;
  dataset: Record<string, string>;
  value = "";
  checked = false;
  disabled = false;
  selected = false;
  defaultSelected = false;
  defaultValue = "";
  defaultChecked = false;
  tabIndex = 0;

  get options(): MiniElement[] {
    return this.querySelectorAll("option");
  }

  constructor(tagName: string, ownerDocument: MiniDocument | null, namespaceURI = "http://www.w3.org/1999/xhtml") {
    super(1, tagName.toUpperCase(), ownerDocument);
    this.tagName = tagName.toUpperCase();
    this.namespaceURI = namespaceURI;
    this.classList = new MiniClassList((val) => {
      if (val) this.attrs.set("class", val);
      else this.attrs.delete("class");
    });
    this.dataset = new Proxy(
      {},
      {
        get: (_target, prop: string) => {
          const attr = `data-${prop.replace(/[A-Z]/g, (m) => `-${m.toLowerCase()}`)}`;
          return this.attrs.get(attr);
        },
        set: (_target, prop: string, val: string) => {
          const attr = `data-${prop.replace(/[A-Z]/g, (m) => `-${m.toLowerCase()}`)}`;
          this.attrs.set(attr, String(val));
          return true;
        },
        deleteProperty: (_target, prop: string) => {
          const attr = `data-${prop.replace(/[A-Z]/g, (m) => `-${m.toLowerCase()}`)}`;
          this.attrs.delete(attr);
          return true;
        }
      }
    );
  }

  get className(): string {
    return this.attrs.get("class") ?? "";
  }

  set className(val: string) {
    const str = String(val ?? "");
    this.attrs.set("class", str);
    this.classList.setFromString(str);
  }

  get id(): string {
    return this.attrs.get("id") ?? "";
  }

  set id(val: string) {
    this.attrs.set("id", String(val));
  }

  get title(): string {
    return this.attrs.get("title") ?? "";
  }

  set title(val: string) {
    this.attrs.set("title", String(val));
  }

  get lang(): string {
    return this.attrs.get("lang") ?? "";
  }

  set lang(val: string) {
    this.attrs.set("lang", String(val));
  }

  setAttribute(name: string, value: string) {
    const str = String(value);
    this.attrs.set(name, str);
    if (name === "class") this.classList.setFromString(str);
    if (name === "disabled") this.disabled = true;
  }

  setAttributeNS(_ns: string | null, name: string, value: string) {
    this.setAttribute(name, value);
  }

  removeAttribute(name: string) {
    this.attrs.delete(name);
    if (name === "class") this.classList.setFromString("");
    if (name === "disabled") this.disabled = false;
  }

  getAttribute(name: string): string | null {
    return this.attrs.has(name) ? (this.attrs.get(name) ?? null) : null;
  }

  hasAttribute(name: string): boolean {
    return this.attrs.has(name);
  }

  getBoundingClientRect() {
    return { top: 0, left: 0, bottom: 100, right: 100, width: 100, height: 100, x: 0, y: 0, toJSON: () => ({}) };
  }

  focus() {
    if (this.ownerDocument) this.ownerDocument.activeElement = this;
  }

  blur() {
    if (this.ownerDocument && this.ownerDocument.activeElement === this) {
      this.ownerDocument.activeElement = this.ownerDocument.body;
    }
  }

  querySelectorAll(selector: string): MiniElement[] {
    const results: MiniElement[] = [];
    const match = (el: MiniElement): boolean => {
      if (selector.startsWith(".")) return el.classList.contains(selector.slice(1));
      return el.tagName.toLowerCase() === selector.toLowerCase();
    };
    const walk = (node: MiniNode) => {
      for (const child of node.childNodes) {
        if (child instanceof MiniElement) {
          if (match(child)) results.push(child);
          walk(child);
        }
      }
    };
    walk(this);
    return results;
  }

  querySelector(selector: string): MiniElement | null {
    return this.querySelectorAll(selector)[0] ?? null;
  }
}

export class MiniDocument extends MiniNode {
  documentElement: MiniElement;
  head: MiniElement;
  body: MiniElement;
  activeElement: MiniElement | null = null;
  defaultView: Record<string, unknown> | null = null;

  constructor() {
    super(9, "#document", null);
    this.ownerDocument = this;
    this.documentElement = new MiniElement("html", this);
    this.head = new MiniElement("head", this);
    this.body = new MiniElement("body", this);
    this.appendChild(this.documentElement);
    this.documentElement.appendChild(this.head);
    this.documentElement.appendChild(this.body);
    this.activeElement = this.body;
  }

  createElement(tag: string) {
    return new MiniElement(tag, this);
  }

  createElementNS(ns: string, tag: string) {
    return new MiniElement(tag, this, ns);
  }

  createTextNode(text: string) {
    return new MiniText(text, this);
  }

  createComment(data: string) {
    return new MiniComment(data, this);
  }
}

export interface MiniDomEnv {
  document: MiniDocument;
  window: Record<string, unknown>;
  matchMediaListeners: Set<() => void>;
  setDarkMode: (dark: boolean) => void;
  cleanup: () => void;
}

export function installMiniDom(): MiniDomEnv {
  const doc = new MiniDocument();
  const winListeners = new Map<string, Set<Listener>>();
  const matchMediaListeners = new Set<() => void>();
  let darkMode = false;

  const mediaQueryList = {
    get matches() {
      return darkMode;
    },
    media: "(prefers-color-scheme: dark)",
    addEventListener: (_type: string, fn: () => void) => matchMediaListeners.add(fn),
    removeEventListener: (_type: string, fn: () => void) => matchMediaListeners.delete(fn)
  };

  const win: Record<string, unknown> = {
    document: doc,
    navigator: { userAgent: "node" },
    location: { href: "http://localhost/" },
    HTMLElement: MiniElement,
    HTMLIFrameElement: class HTMLIFrameElement extends MiniElement {},
    ShadowRoot: class ShadowRoot extends MiniNode {},
    Element: MiniElement,
    SVGElement: MiniElement,
    Node: MiniNode,
    Text: MiniText,
    Event: MiniEvent,
    CustomEvent: MiniEvent,
    MouseEvent: MiniEvent,
    KeyboardEvent: MiniEvent,
    matchMedia: () => mediaQueryList,
    addEventListener: (type: string, fn: Listener) => {
      let set = winListeners.get(type);
      if (!set) {
        set = new Set();
        winListeners.set(type, set);
      }
      set.add(fn);
    },
    removeEventListener: (type: string, fn: Listener) => {
      winListeners.get(type)?.delete(fn);
    },
    dispatchEvent: (event: MiniEvent) => {
      const set = winListeners.get(event.type);
      if (set) for (const fn of [...set]) fn(event);
      return !event.defaultPrevented;
    }
  };
  doc.defaultView = win;

  const prevGlobals: Record<string, PropertyDescriptor | undefined> = {};
  const assignGlobal = (key: string, val: unknown) => {
    prevGlobals[key] = Object.getOwnPropertyDescriptor(globalThis, key);
    Object.defineProperty(globalThis, key, { value: val, configurable: true, writable: true });
  };

  assignGlobal("window", win);
  assignGlobal("document", doc);
  assignGlobal("HTMLElement", MiniElement);
  assignGlobal("HTMLIFrameElement", win.HTMLIFrameElement);
  assignGlobal("ShadowRoot", win.ShadowRoot);
  assignGlobal("Element", MiniElement);
  assignGlobal("SVGElement", MiniElement);
  assignGlobal("Node", MiniNode);
  assignGlobal("Text", MiniText);
  assignGlobal("Event", MiniEvent);
  assignGlobal("CustomEvent", MiniEvent);
  assignGlobal("MouseEvent", MiniEvent);
  assignGlobal("KeyboardEvent", MiniEvent);
  assignGlobal("IS_REACT_ACT_ENVIRONMENT", true);

  return {
    document: doc,
    window: win,
    matchMediaListeners,
    setDarkMode(dark: boolean) {
      darkMode = dark;
      for (const fn of [...matchMediaListeners]) fn();
    },
    cleanup() {
      for (const [key, desc] of Object.entries(prevGlobals)) {
        if (desc) Object.defineProperty(globalThis, key, desc);
        else delete (globalThis as Record<string, unknown>)[key];
      }
    }
  };
}

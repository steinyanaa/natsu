import { BrowserWindow, net, type Session } from "electron";
import type { HtmlSourceConfig } from "../../ipc/types.js";

export async function fetchJson(url: string, headers?: Record<string, string>): Promise<unknown> {
  const response = await net.fetch(url, {
    headers: headers ? new Headers(headers) : undefined
  });

  if (!response.ok) {
    return [];
  }

  return response.json();
}

export async function fetchHtml(url: string, headers?: Record<string, string>): Promise<string> {
  const response = await net.fetch(url, {
    headers: headers ? new Headers(headers) : undefined
  });

  if (!response.ok) {
    return "";
  }

  return response.text();
}

export function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export async function withTimeout<T>(promise: Promise<T>, timeoutMs: number, fallback: T): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  try {
    return await Promise.race([
      promise,
      new Promise<T>((resolve) => {
        timer = setTimeout(() => resolve(fallback), timeoutMs);
      })
    ]);
  } finally {
    if (timer) {
      clearTimeout(timer);
    }
  }
}

export type HtmlRenderer = (url: string, config: HtmlSourceConfig, sess?: Session) => Promise<string>;

function createHiddenBrowserWindow(sess?: Session): BrowserWindow {
  return new BrowserWindow({
    show: false,
    width: 1280,
    height: 900,
    webPreferences: {
      contextIsolation: true,
      javascript: true,
      nodeIntegration: false,
      sandbox: true,
      webSecurity: true,
      ...(sess ? { session: sess } : {})
    }
  });
}

async function fetchRenderedHtmlWithWindow(
  win: BrowserWindow,
  url: string,
  config: HtmlSourceConfig
): Promise<string> {
  try {
    const headers = config.headers ?? {};
    const userAgent = headers["User-Agent"] || headers["user-agent"];
    const extraHeaders = Object.entries(headers)
      .filter(([key]) => key.toLowerCase() !== "user-agent")
      .map(([key, value]) => `${key}: ${value}`)
      .join("\n");
    const timeout = Math.max(1000, Math.min(config.timeout ?? 10000, 30000));
    const previousUrl = win.webContents.getURL();

    const loaded = await withTimeout(
      win
        .loadURL(url, {
          userAgent,
          extraHeaders: extraHeaders || undefined
        })
        .then(() => true)
        .catch(() => false),
      timeout,
      false
    );

    const currentUrl = win.webContents.getURL();
    if (!loaded && (!currentUrl || currentUrl === previousUrl)) {
      return "";
    }

    if (config.waitForSelector) {
      const selector = JSON.stringify(config.waitForSelector);
      await withTimeout(
        win.webContents
          .executeJavaScript(
            `new Promise((resolve) => {
            const selector = ${selector};
            const deadline = Date.now() + ${timeout};
            const tick = () => {
              if (document.querySelector(selector)) return resolve(true);
              if (Date.now() > deadline) return resolve(false);
              setTimeout(tick, 120);
            };
            tick();
          })`,
            true
          )
          .then(() => true)
          .catch(() => false),
        timeout + 500,
        false
      );
    }

    if (config.autoScroll) {
      await withTimeout(
        win.webContents
          .executeJavaScript(
            `new Promise((resolve) => {
            let y = 0;
            const step = Math.max(260, Math.floor(window.innerHeight * 0.7));
            const timer = setInterval(() => {
              y += step;
              window.scrollTo(0, y);
              if (y >= Math.max(document.body.scrollHeight, document.documentElement.scrollHeight) - window.innerHeight) {
                clearInterval(timer);
                setTimeout(resolve, 350);
              }
            }, 120);
            setTimeout(() => {
              clearInterval(timer);
              resolve();
            }, 5000);
          })`,
            true
          )
          .then(() => undefined)
          .catch(() => undefined),
        6500,
        undefined
      );
    }

    await sleep(Math.max(0, Math.min(config.delay ?? 800, 5000)));

    return await withTimeout(
      win.webContents.executeJavaScript("document.documentElement.outerHTML", true).catch(() => ""),
      3000,
      ""
    );
  } catch {
    return "";
  }
}

export async function fetchRenderedHtml(
  url: string,
  config: HtmlSourceConfig,
  sess?: Session
): Promise<string> {
  const win = createHiddenBrowserWindow(sess);

  try {
    return await fetchRenderedHtmlWithWindow(win, url, config);
  } finally {
    if (!win.isDestroyed()) {
      win.destroy();
    }
  }
}

export async function withRenderedHtmlPool<T>(
  maxWindows: number,
  sess: Session | undefined,
  fn: (renderHtml: HtmlRenderer) => Promise<T>
): Promise<T> {
  const limit = Math.max(1, Math.floor(maxWindows) || 1);
  const idle: BrowserWindow[] = [];
  const all = new Set<BrowserWindow>();
  const waiters: Array<(win: BrowserWindow | undefined) => void> = [];
  let activeCount = 0;
  let closed = false;

  const acquire = (windowSess?: Session): Promise<BrowserWindow | undefined> => {
    if (closed) {
      return Promise.resolve(undefined);
    }

    while (idle.length > 0) {
      const candidate = idle.pop()!;
      if (!candidate.isDestroyed()) {
        activeCount += 1;
        return Promise.resolve(candidate);
      }
      all.delete(candidate);
    }

    if (activeCount < limit) {
      const win = createHiddenBrowserWindow(windowSess ?? sess);
      all.add(win);
      activeCount += 1;
      return Promise.resolve(win);
    }

    return new Promise<BrowserWindow | undefined>((resolve) => {
      waiters.push(resolve);
    });
  };

  const release = (win: BrowserWindow, windowSess?: Session): void => {
    if (closed) {
      activeCount = Math.max(0, activeCount - 1);
      all.delete(win);
      if (!win.isDestroyed()) {
        win.destroy();
      }
      return;
    }

    if (win.isDestroyed()) {
      all.delete(win);
      if (waiters.length > 0) {
        const replacement = createHiddenBrowserWindow(windowSess ?? sess);
        all.add(replacement);
        waiters.shift()!(replacement);
      } else {
        activeCount = Math.max(0, activeCount - 1);
      }
      return;
    }

    if (waiters.length > 0) {
      waiters.shift()!(win);
      return;
    }

    activeCount = Math.max(0, activeCount - 1);
    idle.push(win);
  };

  const renderHtml: HtmlRenderer = async (url, config, windowSess) => {
    const win = await acquire(windowSess);
    if (!win) {
      return "";
    }

    try {
      if (closed || win.isDestroyed()) {
        return "";
      }
      return await fetchRenderedHtmlWithWindow(win, url, config);
    } finally {
      release(win, windowSess);
    }
  };

  try {
    return await fn(renderHtml);
  } finally {
    closed = true;
    while (waiters.length > 0) {
      waiters.shift()!(undefined);
    }
    idle.length = 0;
    for (const win of all) {
      if (!win.isDestroyed()) {
        win.destroy();
      }
    }
    all.clear();
  }
}

export async function loadHtml(
  url: string,
  config: HtmlSourceConfig,
  sess?: Session,
  renderHtml: HtmlRenderer = fetchRenderedHtml
): Promise<string> {
  if (config.renderJs) {
    const rendered = await renderHtml(url, config, sess);
    if (rendered) {
      return rendered;
    }
  }

  if (config.delay && config.delay > 0) {
    await sleep(Math.max(0, Math.min(config.delay, 5000)));
  }

  return fetchHtml(url, config.headers);
}

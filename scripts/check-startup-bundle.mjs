import fs from "node:fs";
import path from "node:path";

const rootDir = process.cwd();
const distDir = path.join(rootDir, "dist");
const sourceHtmlPath = path.join(rootDir, "index.html");
const builtHtmlPath = path.join(distDir, "index.html");

function fail(message) {
  console.error(`[check-startup-bundle] FAIL: ${message}`);
  process.exit(1);
}

function extractCspContent(html) {
  const match = html.match(
    /<meta\s+[^>]*http-equiv=["']Content-Security-Policy["'][^>]*content=["']([^"']+)["'][^>]*>/i
  );
  return match?.[1] ?? null;
}

function resolveDistAsset(href) {
  const cleanHref = href.replace(/^\.\//, "");
  return path.join(distDir, cleanHref);
}

function readSourceMapSources(jsFilePath) {
  const mapPath = `${jsFilePath}.map`;
  if (!fs.existsSync(mapPath)) return [];
  const raw = JSON.parse(fs.readFileSync(mapPath, "utf8"));
  return Array.isArray(raw.sources) ? raw.sources : [];
}

if (!fs.existsSync(builtHtmlPath)) {
  fail(`Built HTML not found at ${builtHtmlPath}. Run "npm run build" first.`);
}

const sourceHtml = fs.readFileSync(sourceHtmlPath, "utf8");
const builtHtml = fs.readFileSync(builtHtmlPath, "utf8");

const expectedCsp = extractCspContent(sourceHtml);
const actualCsp = extractCspContent(builtHtml);
if (!expectedCsp || actualCsp !== expectedCsp) {
  fail("dist/index.html Content-Security-Policy meta tag does not match index.html.");
}

const entryMatch = builtHtml.match(
  /<script\s+[^>]*type=["']module["'][^>]*src=["']([^"']+)["'][^>]*>/i
);
if (!entryMatch?.[1]) {
  fail("Could not find module entry script in dist/index.html.");
}
const entryHref = entryMatch[1];

const preloadHrefs = [
  ...builtHtml.matchAll(/<link\s+[^>]*rel=["']modulepreload["'][^>]*href=["']([^"']+)["'][^>]*>/gi)
].map((m) => m[1]);

const forbiddenChunkName = /(?:^|\/)(?:pdfjs|pdf|zip)(?:[.-]|$)/i;
const forbiddenParserSources = /(?:pdfjs-dist|@zip\.js\/zip\.js)/i;
const forbiddenEntrySources = /(?:@material\/web|lit-html|pdfjs-dist|@zip\.js\/zip\.js)/i;

for (const href of preloadHrefs) {
  if (forbiddenChunkName.test(href)) {
    fail(`dist/index.html preloads forbidden parser chunk: ${href}`);
  }
  const chunkPath = resolveDistAsset(href);
  if (!fs.existsSync(chunkPath)) {
    fail(`Preloaded chunk does not exist on disk: ${href}`);
  }
  const sources = readSourceMapSources(chunkPath);
  const bad = sources.filter((s) => forbiddenParserSources.test(s));
  if (bad.length > 0) {
    fail(`Preloaded chunk ${href} includes forbidden parser modules: ${bad.slice(0, 3).join(", ")}`);
  }
}

const entryPath = resolveDistAsset(entryHref);
if (!fs.existsSync(entryPath)) {
  fail(`Entry chunk does not exist on disk: ${entryHref}`);
}

const entryCode = fs.readFileSync(entryPath, "utf8");
const staticImports = [
  ...entryCode.matchAll(/\bimport\s*(?:[^"'`]*?\s+from\s*)?["'](\.[^"']+\.js)["']/g)
].map((m) => m[1]);

for (const spec of staticImports) {
  if (forbiddenChunkName.test(spec)) {
    fail(`Entry chunk ${entryHref} statically imports forbidden parser chunk: ${spec}`);
  }
  const importedPath = path.resolve(path.dirname(entryPath), spec);
  const sources = readSourceMapSources(importedPath);
  const bad = sources.filter((s) => forbiddenParserSources.test(s));
  if (bad.length > 0) {
    fail(`Entry chunk ${entryHref} statically imports chunk ${spec} containing parser modules: ${bad.slice(0, 3).join(", ")}`);
  }
}

const entrySources = readSourceMapSources(entryPath);
const badEntrySources = entrySources.filter((s) => forbiddenEntrySources.test(s));
if (badEntrySources.length > 0) {
  fail(`Entry chunk ${entryHref} source map includes forbidden modules: ${badEntrySources.slice(0, 5).join(", ")}`);
}

const eagerFiles = [entryHref, ...preloadHrefs];
let totalBytes = 0;
const breakdown = eagerFiles.map((href) => {
  const bytes = fs.statSync(resolveDistAsset(href)).size;
  totalBytes += bytes;
  return `${path.basename(href)} (${bytes.toLocaleString("en-US")} B)`;
});

console.log(
  `[check-startup-bundle] PASS: ${breakdown.join(" + ")} = ${totalBytes.toLocaleString("en-US")} bytes total`
);

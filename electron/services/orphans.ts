import { app } from "electron";
import path from "node:path";
import fs from "node:fs/promises";
import { log } from "./logger.js";
import { getStore } from "./store.js";

// Tracks book files that failed to delete (e.g. locked on Windows because the
// file is still open in a reader). The DB record is removed regardless, so the
// file would otherwise linger as an orphan on disk forever. We persist the
// failed paths to userData/orphans.json and retry deleting them on startup.

function orphansFile(): string {
  return path.join(app.getPath("userData"), "orphans.json");
}

function normalizeOrphanPath(filePath: string): string {
  const resolved = path.resolve(filePath);
  return process.platform === "win32" ? resolved.toLowerCase() : resolved;
}

async function readOrphans(): Promise<string[]> {
  try {
    const raw = await fs.readFile(orphansFile(), "utf-8");
    const parsed = JSON.parse(raw);
    if (Array.isArray(parsed)) {
      return parsed.filter((entry): entry is string => typeof entry === "string");
    }
  } catch {
    // missing or malformed file → treat as empty list
  }
  return [];
}

async function writeOrphans(paths: string[]): Promise<void> {
  try {
    await fs.writeFile(orphansFile(), JSON.stringify(paths, null, 2), "utf-8");
  } catch (error) {
    log.error("orphans: failed to persist orphans.json", error);
  }
}

// Record a file path that could not be deleted so it can be retried later.
export async function recordOrphan(filePath: string): Promise<void> {
  try {
    const current = await readOrphans();
    const target = normalizeOrphanPath(filePath);
    if (current.some((entry) => normalizeOrphanPath(entry) === target)) return;
    current.push(filePath);
    await writeOrphans(current);
    log.warn("orphans: recorded undeletable file for later sweep", filePath);
  } catch (error) {
    log.error("orphans: failed to record orphan", filePath, error);
  }
}

// Remove any recorded orphan entries matching filePath (e.g. when a book is
// re-imported to the same deterministic SHA-256 path). Best-effort: never throws.
export async function clearOrphan(filePath: string): Promise<void> {
  try {
    const current = await readOrphans();
    if (current.length === 0) return;

    const target = normalizeOrphanPath(filePath);
    const remaining = current.filter((entry) => normalizeOrphanPath(entry) !== target);
    if (remaining.length === current.length) return;

    await writeOrphans(remaining);
    log.info("orphans: cleared orphan entry for active file", filePath);
  } catch (error) {
    log.error("orphans: failed to clear orphan", filePath, error);
  }
}

// Retry deleting any recorded orphan paths; drop the ones that succeed (or no
// longer exist), and never delete files referenced by an active library record.
// Best-effort: never throws.
export async function sweepOrphans(): Promise<void> {
  try {
    const current = await readOrphans();
    if (current.length === 0) return;

    const activePaths = new Set(
      getStore()
        .get("books", [])
        .map((book) => book.filePath)
        .filter((filePath): filePath is string => typeof filePath === "string")
        .map((filePath) => normalizeOrphanPath(filePath))
    );

    const remaining: string[] = [];
    for (const filePath of current) {
      if (activePaths.has(normalizeOrphanPath(filePath))) {
        log.info("orphans: skipping active library file and dropping stale entry", filePath);
        continue;
      }

      try {
        await fs.rm(filePath);
        log.info("orphans: swept orphaned file", filePath);
      } catch (error) {
        const code = (error as NodeJS.ErrnoException)?.code;
        if (code === "ENOENT") {
          // already gone — drop it
          log.info("orphans: orphan no longer exists, dropping", filePath);
          continue;
        }
        // still locked / inaccessible — keep for next startup
        remaining.push(filePath);
      }
    }

    if (remaining.length === current.length) return;
    await writeOrphans(remaining);
  } catch (error) {
    log.error("orphans: sweep failed", error);
  }
}

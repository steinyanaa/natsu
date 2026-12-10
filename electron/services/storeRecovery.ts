import { app } from "electron";
import Store from "electron-store";
import fs from "node:fs";
import path from "node:path";
import { log } from "./logger.js";

export interface StoreRecoveryOptions<T extends Record<string, any>> {
  name: string;
  defaults: T;
}

function formatBackupTimestamp(date = new Date()): string {
  return date.toISOString().replace(/[:.]/g, "-");
}

function backupCorruptedStoreFile(name: string, parseError: SyntaxError): void {
  let sourcePath: string;
  let backupPath: string;

  try {
    const userDataDir = app.getPath("userData");
    sourcePath = path.join(userDataDir, `${name}.json`);
    backupPath = path.join(userDataDir, `${name}.corrupt-${formatBackupTimestamp()}.json`);
  } catch (pathError) {
    log.error(
      `Store "${name}" is corrupted and userData path could not be resolved; recovering with defaults:`,
      parseError,
      pathError
    );
    return;
  }

  try {
    fs.renameSync(sourcePath, backupPath);
    log.error(
      `Store "${name}" is corrupted; backed up to "${backupPath}" and recovering with defaults:`,
      parseError
    );
    return;
  } catch (renameError) {
    try {
      fs.copyFileSync(sourcePath, backupPath);
      log.error(
        `Store "${name}" is corrupted; rename failed so copied backup to "${backupPath}" and recovering with defaults:`,
        parseError,
        renameError
      );
      return;
    } catch (copyError) {
      log.error(
        `Store "${name}" is corrupted and could not be backed up from "${sourcePath}"; recovering with defaults:`,
        parseError,
        renameError,
        copyError
      );
    }
  }
}

export function openStoreWithRecovery<T extends Record<string, any>>(
  options: StoreRecoveryOptions<T>
): Store<T> {
  try {
    return new Store<T>({
      name: options.name,
      defaults: options.defaults
    });
  } catch (error) {
    if (!(error instanceof SyntaxError)) {
      throw error;
    }

    backupCorruptedStoreFile(options.name, error);

    return new Store<T>({
      name: options.name,
      defaults: options.defaults,
      clearInvalidConfig: true
    });
  }
}

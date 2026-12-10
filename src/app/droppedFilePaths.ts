export function extractDroppedFilePaths(
  files: Iterable<File> | ArrayLike<File>,
  getPathForFile: (file: File) => string
): string[] {
  const seen = new Set<string>();
  const paths: string[] = [];

  for (const file of Array.from(files)) {
    let filePath = "";
    try {
      filePath = getPathForFile(file);
    } catch {
      continue;
    }

    if (typeof filePath !== "string" || !filePath || seen.has(filePath)) {
      continue;
    }

    seen.add(filePath);
    paths.push(filePath);
  }

  return paths;
}

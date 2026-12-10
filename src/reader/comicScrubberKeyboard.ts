export function resolveComicScrubberKeyPage(
  key: string,
  currentPage: number,
  pageCount: number,
  rtl: boolean
): number | undefined {
  if (pageCount <= 1) return undefined;
  const maxPage = pageCount - 1;
  const clamp = (page: number) => Math.max(0, Math.min(maxPage, page));

  if (key === "ArrowRight") {
    return clamp(rtl ? currentPage - 1 : currentPage + 1);
  }
  if (key === "ArrowLeft") {
    return clamp(rtl ? currentPage + 1 : currentPage - 1);
  }
  if (key === "ArrowDown") {
    return clamp(currentPage + 1);
  }
  if (key === "ArrowUp") {
    return clamp(currentPage - 1);
  }
  if (key === "Home") {
    return 0;
  }
  if (key === "End") {
    return maxPage;
  }
  return undefined;
}

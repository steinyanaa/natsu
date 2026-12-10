import Foundation

/// Pure value helper ported from `src/reader/readerProgressPersistence.ts:L3-L28`.
/// Shared by WKWebView, manga, and PDFKit readers to suppress sub-threshold progress noise.
public enum ProgressPersistence {
    public static let PROGRESS_PERCENT_EPSILON: Double = 0.0015

    public static func shouldUpdateProgressState(
        current: ReaderProgress,
        next: ReaderProgress,
        epsilon: Double = PROGRESS_PERCENT_EPSILON
    ) -> Bool {
        abs(current.percent - next.percent) >= epsilon ||
        current.current != next.current ||
        current.total != next.total ||
        current.kind != next.kind ||
        current.chapterId != next.chapterId ||
        current.chapterOffset != next.chapterOffset ||
        current.pageIndex != next.pageIndex ||
        current.pageOffset != next.pageOffset
    }

    public static func shouldPersistProgress(
        lastSavedPercent: Double,
        pending: ReaderProgress,
        epsilon: Double = PROGRESS_PERCENT_EPSILON
    ) -> Bool {
        abs(lastSavedPercent - pending.percent) >= epsilon
    }
}

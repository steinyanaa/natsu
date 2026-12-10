import Foundation

/// Merges reading sessions matching `electron/services/sessions.ts:L37-L56`:
/// deduplicates on `start|end` when both timestamps are non-empty, keeps sessions
/// missing either timestamp, preserves order (existing then incoming), and caps
/// to the most recent `SESSION_CAP` (500) entries.
public enum SessionMerger {
    public static let sessionCap = 500

    public static func merge(
        existing: [ReadingSession],
        incoming: [ReadingSession],
        cap: Int = sessionCap
    ) -> [ReadingSession] {
        var seen = Set<String>()
        var out: [ReadingSession] = []
        out.reserveCapacity(existing.count + incoming.count)

        for session in existing + incoming {
            if !session.start.isEmpty && !session.end.isEmpty {
                let key = "\(session.start)|\(session.end)"
                if seen.contains(key) {
                    continue
                }
                seen.insert(key)
            }
            out.append(session)
        }

        guard cap > 0 else { return [] }
        if out.count > cap {
            return Array(out.suffix(cap))
        }
        return out
    }
}

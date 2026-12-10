import Foundation

/// Validates external hyperlinks clicked inside the reader before forwarding to NSWorkspace.
/// Mirrors `openExternalUrl` in `src/reader/TextPane.tsx:L43-L51`.
public enum ExternalUrlValidator {
    public static func validatedExternalURL(from rawHref: String) -> URL? {
        let trimmed = rawHref.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let normalized: String
        if trimmed.hasPrefix("//") {
            normalized = "https:\(trimmed)"
        } else {
            normalized = trimmed
        }

        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.isEmpty == false else {
            return nil
        }

        return url
    }
}

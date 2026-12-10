import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum AtomicFileWriterError: Error, LocalizedError {
    case renameFailed(code: Int32, path: String)

    public var errorDescription: String? {
        switch self {
        case .renameFailed(let code, let path):
            return "Atomic rename failed for \(path) with errno \(code)"
        }
    }
}

/// Writes files using atomic write-to-sibling-temp-and-rename semantics so crashes
/// or power loss never leave `natsu.json` or `natsu-sessions.json` partially written.
public enum AtomicFileWriter {
    public static func write(_ data: Data, to destinationURL: URL) throws {
        let fm = FileManager.default
        let directory = destinationURL.deletingLastPathComponent()
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        let tempName = ".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp"
        let tempURL = directory.appendingPathComponent(tempName, isDirectory: false)

        do {
            try data.write(to: tempURL, options: [])
            // Ensure file contents are flushed to disk before rename.
            if let handle = try? FileHandle(forWritingTo: tempURL) {
                try? handle.synchronize()
                try? handle.close()
            }

            let rc = tempURL.path.withCString { src in
                destinationURL.path.withCString { dst in
                    rename(src, dst)
                }
            }
            if rc != 0 {
                let err = errno
                try? fm.removeItem(at: tempURL)
                throw AtomicFileWriterError.renameFailed(code: err, path: destinationURL.path)
            }
        } catch {
            try? fm.removeItem(at: tempURL)
            throw error
        }
    }

    public static func writeJSON<T: Encodable>(_ value: T, to destinationURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        try write(data, to: destinationURL)
    }
}

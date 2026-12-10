import SwiftUI
import UniformTypeIdentifiers
import NatsuCore

struct ContentView: View {
    @Binding var openedURLs: [URL]
    @State private var isImporting = false
    @State private var importError: String?

    private var supportedContentTypes: [UTType] {
        let types = BookFormat.allCases.compactMap { format in
            UTType(format.utTypeIdentifier) ?? UTType(filenameExtension: format.rawValue)
        }
        return types.isEmpty ? [.data] : types
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(NatsuAppInfo.productName)
                    .font(.largeTitle.weight(.semibold))
                Text("v\(NatsuAppInfo.marketingVersion)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Open Book…") {
                    isImporting = true
                }
            }

            Text("Supported formats: \(BookFormat.supportedExtensions.map { ".\($0)" }.joined(separator: ", "))")
                .font(.callout)
                .foregroundStyle(.secondary)

            if let importError {
                Text(importError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Divider()

            if openedURLs.isEmpty {
                ContentUnavailableView(
                    "No Books Opened",
                    systemImage: "books.vertical",
                    description: Text("Open a supported e-book or comic from Finder or use Open Book… above.")
                )
            } else {
                List(openedURLs, id: \.self) { url in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(BookFormat.titleFromFile(url.path))
                            .font(.headline)
                        Text(url.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(24)
        .frame(minWidth: 560, minHeight: 380)
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: supportedContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                importError = nil
                for url in urls where BookFormat.from(fileURL: url) != nil {
                    if !openedURLs.contains(url) {
                        openedURLs.append(url)
                    }
                }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
    }
}

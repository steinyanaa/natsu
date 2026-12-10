import SwiftUI
import NatsuMacCore

/// Native macOS Keyboard Shortcuts reference sheet opened from Help → Keyboard Shortcuts (`⌘/`).
/// Uses localized labels and standard macOS modifier symbols (`⌘`, `⇧`, `⌥`, `⌃`).
struct ShortcutReferenceSheet: View {
    let language: LanguageCode
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Keyboard Shortcuts", systemImage: "keyboard")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(ShortcutsCatalog.grouped(for: language), id: \.category) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.category.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            VStack(spacing: 0) {
                                ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                                    HStack(alignment: .center, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 13, weight: .medium))
                                            Text(item.detail)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        Text(item.keys)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)

                                    if index < section.items.count - 1 {
                                        Divider().padding(.leading, 12)
                                    }
                                }
                            }
                            .liquidGlassSurface(cornerRadius: 10)
                        }
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 520, height: 540)
    }
}

import SwiftUI
import NatsuCore

@main
struct NatsuApp: App {
    @State private var openedURLs: [URL] = []

    var body: some Scene {
        WindowGroup {
            ContentView(openedURLs: $openedURLs)
                .onOpenURL { url in
                    if BookFormat.from(fileURL: url) != nil, !openedURLs.contains(url) {
                        openedURLs.append(url)
                    }
                }
        }
        .defaultSize(width: 960, height: 680)
    }
}

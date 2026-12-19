import SwiftUI

@main
struct KeifuQuickLookApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 420, minHeight: 260)
        }
    }
}

struct ContentView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Keifu QuickLook").font(.title2).bold()
            Text("Files ending in .keifu.json can be previewed in Finder with the Space key: a lineage chart, a table and cards, drawn natively. Other .json files show their text, as before.")
            Text("If the preview does not appear, open System Settings > General > Login Items & Extensions > Quick Look and enable keifu QuickLook.")
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }
}

import SwiftUI

@main
struct DnevnikApp: App {
    @StateObject private var store = DiaryStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .tint(store.accent.color)
                .preferredColorScheme(store.appearance.colorScheme)
        }
    }
}

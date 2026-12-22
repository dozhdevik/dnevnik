import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var selectedTab = 0

    var body: some View {
        tabContent
            .sheet(isPresented: $store.showLoginSheet) {
                EpguLoginView()
                    .environmentObject(store)
            }
            .task {
                if store.isSignedIn {
                    await store.syncNow()
                }
            }
    }

    @ViewBuilder
    private var tabContent: some View {
        TabView(selection: $selectedTab) {
            ScheduleView()
                .tabItem {
                    Label("Дневник", systemImage: "calendar")
                }
                .tag(0)

            HomeworkView()
                .tabItem {
                    Label("ДЗ", systemImage: "drop.fill")
                }
                .tag(1)

            GradesView()
                .tabItem {
                    Label("Оценки", systemImage: "chart.bar.xaxis")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("Настройки", systemImage: "slider.horizontal.3")
                }
                .tag(3)
        }
    }
}

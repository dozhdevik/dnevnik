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
            HomeView()
                .tabItem {
                    Label("Главная", systemImage: "house.fill")
                }
                .tag(0)

            ScheduleView()
                .tabItem {
                    Label("Уроки", systemImage: "calendar")
                }
                .tag(1)

            HomeworkView()
                .tabItem {
                    Label("ДЗ", systemImage: "checklist")
                }
                .tag(2)

            GradesView()
                .tabItem {
                    Label("Оценки", systemImage: "chart.bar.xaxis")
                }
                .tag(3)

            SettingsView()
                .tabItem {
                    Label("Настройки", systemImage: "slider.horizontal.3")
                }
                .tag(4)
        }
    }
}

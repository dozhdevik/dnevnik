import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var showSignOutConfirm = false

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                var c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                c.hour = store.hwReminderHour
                c.minute = store.hwReminderMinute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.hwReminderHour = c.hour ?? 18
                store.hwReminderMinute = c.minute ?? 0
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                Form {
                    // Account Section
                    Section("Моя школа (Госуслуги)") {
                        if store.isSignedIn {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.profile?.fullName ?? "Ученик")
                                    .font(.headline)
                                HStack(spacing: 8) {
                                    if let cls = store.profile?.className, !cls.isEmpty {
                                        Text(cls)
                                    }
                                    if let sync = store.lastSync {
                                        Text("· Обновлено \(sync.formatted(date: .omitted, time: .shortened))")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)

                            Button {
                                Task { await store.syncNow() }
                            } label: {
                                HStack {
                                    Label("Синхронизировать сейчас", systemImage: "arrow.clockwise")
                                    Spacer()
                                    if store.isSyncing { ProgressView() }
                                }
                            }
                            .disabled(store.isSyncing)

                            Button("Выйти из аккаунта", role: .destructive) {
                                showSignOutConfirm = true
                            }
                        } else {
                            Button {
                                store.showLoginSheet = true
                            } label: {
                                Label("Войти через Госуслуги", systemImage: "building.columns.fill")
                                    .fontWeight(.semibold)
                            }
                            Text("Сейчас показан демо-дневник, чтобы сразу оценить дизайн и капли Liquid Glass.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Grading & School Year
                    Section("Учебный год и оценки") {
                        Picker("Исходная система", selection: $store.sourceGradeScale) {
                            ForEach(GradeScale.allCases) { scale in
                                Text(scale.title).tag(scale)
                            }
                        }
                        Picker("Показывать оценки в", selection: $store.gradeScale) {
                            ForEach(GradeScale.allCases) { scale in
                                Text(scale.title).tag(scale)
                            }
                        }
                        if store.sourceGradeScale != store.gradeScale {
                            Text("Конвертация: \(store.gradeScale.conversionPreview(from: store.sourceGradeScale))")
                                .font(.caption)
                                .foregroundStyle(store.accent.color)
                        } else {
                            Text(store.gradeScale.hint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Picker("Учебный год", selection: $store.schoolYearSystem) {
                            ForEach(SchoolYearSystem.allCases) { sys in
                                Text(sys.title).tag(sys)
                            }
                        }
                        Text(store.schoolYearSystem.hint)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Toggle("Строгое округление (порог 0,6)", isOn: $store.strictRounding)
                    }

                    // Appearance & Glass
                    Section("Оформление и стекло") {
                        Picker("Тема", selection: $store.appearance) {
                            ForEach(AppAppearance.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Акцент")
                                .font(.subheadline)
                            HStack(spacing: 12) {
                                ForEach(AppAccent.allCases) { acc in
                                    Button {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            store.accent = acc
                                        }
                                    } label: {
                                        Circle()
                                            .fill(acc.color.gradient)
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                if store.accent == acc {
                                                    Circle()
                                                        .strokeBorder(.white, lineWidth: 2.5)
                                                        .padding(2)
                                                }
                                            }
                                            .shadow(color: acc.color.opacity(store.accent == acc ? 0.45 : 0), radius: 6)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)

                        Toggle("Капли оценок в расписании", isOn: $store.showGradeDroplets)
                    }

                    // Schedule & Data
                    Section("Расписание и данные") {
                        NavigationLink {
                            ExtraLessonsEditorView()
                        } label: {
                            HStack {
                                Label("Внешкольные уроки", systemImage: "sparkles")
                                Spacer()
                                if !store.extraLessons.isEmpty {
                                    Text("\(store.extraLessons.count)")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        NavigationLink {
                            BellsEditorView()
                        } label: {
                            Label("Расписание звонков", systemImage: "bell")
                        }
                        NavigationLink {
                            HolidaysEditorView()
                        } label: {
                            Label("Каникулы и выходные", systemImage: "sun.max")
                        }
                        NavigationLink {
                            TrashView()
                        } label: {
                            HStack {
                                Label("Корзина ДЗ", systemImage: "trash")
                                Spacer()
                                if !store.trashedHomework.isEmpty {
                                    Text("\(store.trashedHomework.count)")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    // Reminders
                    Section("Напоминания") {
                        Toggle("Напоминать о ДЗ на завтра", isOn: Binding(
                            get: { store.hwReminderEnabled },
                            set: { newVal in
                                if newVal {
                                    Task {
                                        let ok = await NotificationService.requestPermission()
                                        await MainActor.run {
                                            store.hwReminderEnabled = ok
                                        }
                                    }
                                } else {
                                    store.hwReminderEnabled = false
                                }
                            }
                        ))
                        if store.hwReminderEnabled {
                            DatePicker("Время", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                        }
                    }

                    // Diagnostics
                    Section("Диагностика") {
                        NavigationLink {
                            DebugLogView()
                        } label: {
                            Label("Журнал запросов (без токенов)", systemImage: "terminal")
                        }
                        HStack {
                            Text("Версия порта")
                            Spacer()
                            Text("3.2-iOS (Liquid Glass)")
                                .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Настройки")
            .confirmationDialog("Выйти из «Моей школы»?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Выйти", role: .destructive) {
                    store.signOut()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Токены Госуслуг будут удалены с устройства.")
            }
        }
    }
}

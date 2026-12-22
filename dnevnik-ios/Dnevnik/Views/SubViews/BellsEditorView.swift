import SwiftUI

struct BellsEditorView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var selectedWeekday = 1 // 1=Mon ... 7=Sun
    @State private var slots: [BellSlot] = []
    @State private var syncedBanner: String?

    private let dayNames = [(1, "Пн"), (2, "Вт"), (3, "Ср"), (4, "Чт"), (5, "Пт"), (6, "Сб")]

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(accent: store.accent.color)

            List {
                Section {
                    Picker("День недели", selection: $selectedWeekday) {
                        ForEach(dayNames, id: \.0) { id, label in
                            Text(label).tag(id)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Уроки") {
                    ForEach($slots) { $slot in
                        HStack {
                            Text("Урок \(slot.number)")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 72, alignment: .leading)
                            DatePicker(
                                "Начало",
                                selection: minutesBinding(for: $slot.startMinutes),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            Text("–")
                                .foregroundStyle(.secondary)
                            DatePicker(
                                "Конец",
                                selection: minutesBinding(for: $slot.endMinutes),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                        }
                    }
                    .onDelete { idx in
                        slots.remove(atOffsets: idx)
                        renumberAndSave()
                    }

                    Button {
                        let nextNum = (slots.last?.number ?? 0) + 1
                        let start = (slots.last?.endMinutes ?? 8 * 60 + 20) + 10
                        slots.append(BellSlot(number: nextNum, startMinutes: start, endMinutes: start + 45))
                        store.setBellSlots(slots, for: selectedWeekday)
                    } label: {
                        Label("Добавить урок", systemImage: "plus.circle")
                    }
                }

                Section {
                    Button {
                        let count = store.syncBellsFromLessons(overwriteManual: true)
                        slots = store.bellSlots(for: selectedWeekday)
                        syncedBanner = count > 0
                            ? "Обновлено дней из «Моей школы»: \(count)"
                            : "В расписании пока нет времени уроков"
                    } label: {
                        Label("Подтянуть из расписания «Моей школы»", systemImage: "arrow.triangle.2.circlepath")
                    }
                    if let syncedBanner {
                        Text(syncedBanner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("Сбросить к стандартным звонкам") {
                        store.resetBellSlots(for: selectedWeekday)
                        slots = store.bellSlots(for: selectedWeekday)
                    }
                    .foregroundStyle(.orange)
                } footer: {
                    Text("Звонки автоматически подтягиваются из времени уроков (student_lessons) при каждой синхронизации с «Моей школой».")
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Звонки")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { slots = store.bellSlots(for: selectedWeekday) }
        .onChange(of: selectedWeekday) { _, newDay in
            slots = store.bellSlots(for: newDay)
        }
    }

    private func renumberAndSave() {
        for i in slots.indices { slots[i].number = i + 1 }
        store.setBellSlots(slots, for: selectedWeekday)
    }

    private func minutesBinding(for minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                var c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                c.hour = minutes.wrappedValue / 60
                c.minute = minutes.wrappedValue % 60
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                minutes.wrappedValue = (c.hour ?? 8) * 60 + (c.minute ?? 0)
                store.setBellSlots(slots, for: selectedWeekday)
            }
        )
    }
}

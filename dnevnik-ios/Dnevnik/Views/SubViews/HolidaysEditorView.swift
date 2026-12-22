import SwiftUI

struct HolidaysEditorView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var name = ""
    @State private var fromDate = Date()
    @State private var toDate = DateUtils.addingDays(6, to: Date())

    private var autoBreaks: [HolidaySpan] {
        store.schoolYearSystem.breaks(schoolYear: DateUtils.schoolYearStart())
    }

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(accent: store.accent.color)

            List {
                Section("Добавить свои") {
                    TextField("Название (например, Карантин / Выходной)", text: $name)
                    DatePicker("С", selection: $fromDate, displayedComponents: .date)
                    DatePicker("По", selection: $toDate, in: fromDate..., displayedComponents: .date)
                    Button {
                        store.addCustomHoliday(name: name.trimmingCharacters(in: .whitespaces), from: fromDate, to: toDate)
                        name = ""
                    } label: {
                        Label("Добавить", systemImage: "plus.circle.fill")
                    }
                }

                if !store.customHolidays.isEmpty {
                    Section("Твои даты") {
                        ForEach(store.customHolidays) { span in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(span.name).font(.subheadline.weight(.semibold))
                                    Text(span.rangeText).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(span.dayCount) дн.")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.removeCustomHoliday(id: store.customHolidays[idx].id)
                            }
                        }
                    }
                }

                Section("Ориентировочные (\(store.schoolYearSystem.title))") {
                    if autoBreaks.isEmpty {
                        Text("В режиме «Свои даты» периоды строятся только по добавленным выше каникулам.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(autoBreaks) { span in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(span.name)
                                        .font(.subheadline.weight(.medium))
                                    Text(span.rangeText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if span.contains(Date()) {
                                    Text("Сейчас")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.orange.opacity(0.2), in: Capsule())
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Каникулы")
        .navigationBarTitleDisplayMode(.inline)
    }
}

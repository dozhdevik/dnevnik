import SwiftUI

struct AddHomeworkSheet: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss

    @State private var subject = ""
    @State private var text = ""
    @State private var dueDate: Date

    init(defaultDate: Date) {
        _dueDate = State(initialValue: defaultDate)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Задание") {
                    TextField("Предмет (например, Алгебра)", text: $subject)
                    DatePicker("Срок", selection: $dueDate, displayedComponents: .date)
                    TextField("Что задано", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle("Новое ДЗ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        store.addManualHomework(subject: subject, text: text, dueDate: dueDate)
                        dismiss()
                    }
                    .disabled(subject.trimmingCharacters(in: .whitespaces).isEmpty || text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct AddGradeSheet: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss

    @State private var subject = ""
    @State private var value = ""
    @State private var weight = 1
    @State private var date = Date()
    @State private var comment = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Оценка") {
                    TextField("Предмет", text: $subject)
                    HStack {
                        TextField("Оценка (напр. \(store.gradeScale.label(for: store.gradeScale.bestValue)))", text: $value)
                            .keyboardType(store.gradeScale == .letters ? .default : .numbersAndPunctuation)
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(store.gradeScale.steps.prefix(4), id: \.self) { step in
                                let lbl = store.gradeScale.label(for: step)
                                Button(lbl) { value = lbl }
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    Stepper("Вес: ×\(weight)", value: $weight, in: 1...5)
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                    TextField("Комментарий (необязательно)", text: $comment)
                }
            }
            .navigationTitle("Добавить оценку")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        store.addManualGrade(subject: subject, value: value, weight: weight, date: date, comment: comment)
                        dismiss()
                    }
                    .disabled(subject.trimmingCharacters(in: .whitespaces).isEmpty || value.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct AddEditExtraLessonSheet: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss

    let editing: ExtraLesson?
    let onDelete: (() -> Void)?

    @State private var title: String
    @State private var location: String
    @State private var teacher: String
    @State private var note: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var isDistant: Bool
    @State private var isRecurring: Bool
    @State private var weekdays: Set<Int>
    @State private var oneOffDate: Date
    @State private var showDeleteConfirm = false

    private let weekdayOptions: [(Int, String)] = [
        (1, "Пн"), (2, "Вт"), (3, "Ср"), (4, "Чт"), (5, "Пт"), (6, "Сб"), (7, "Вс")
    ]

    init(defaultDate: Date = Date(), editing: ExtraLesson? = nil, onDelete: (() -> Void)? = nil) {
        self.editing = editing
        self.onDelete = onDelete

        let startMin = editing.flatMap { DateUtils.hhmmToMinutes($0.startTime) } ?? (16 * 60)
        let endMin = editing.flatMap { DateUtils.hhmmToMinutes($0.endTime) } ?? (17 * 60)
        let safeEndMin = endMin > startMin ? endMin : min(23 * 60 + 59, startMin + 60)

        _title = State(initialValue: editing?.title ?? "")
        _location = State(initialValue: editing?.location ?? "")
        _teacher = State(initialValue: editing?.teacher ?? "")
        _note = State(initialValue: editing?.note ?? "")
        _startDate = State(initialValue: Self.dateFromMinutes(startMin))
        _endDate = State(initialValue: Self.dateFromMinutes(safeEndMin))
        _isDistant = State(initialValue: editing?.isDistant ?? false)
        _isRecurring = State(initialValue: editing?.isRecurring ?? true)
        _weekdays = State(initialValue: editing?.weekdays ?? [DateUtils.isoWeekday(defaultDate)])
        _oneOffDate = State(initialValue: editing.flatMap { DateUtils.parseDate($0.dateISO) } ?? defaultDate)
    }

    private static func dateFromMinutes(_ minutes: Int) -> Date {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        var c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        c.hour = clamped / 60
        c.minute = clamped % 60
        c.second = 0
        return Calendar.current.date(from: c) ?? Date()
    }

    private static func minutesFromDate(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private var startMinutes: Int { Self.minutesFromDate(startDate) }
    private var endMinutes: Int { Self.minutesFromDate(endDate) }

    private var canSave: Bool {
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let validTime = endMinutes > startMinutes
        let validSchedule = !isRecurring || !weekdays.isEmpty
        return hasTitle && validTime && validSchedule
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Занятие") {
                    TextField("Название (например, Репетитор, Бассейн)", text: $title)
                    TextField(isDistant ? "Платформа или ссылка (необязательно)" : "Место или кабинет (необязательно)", text: $location)
                    Toggle("Онлайн", isOn: $isDistant)
                    TextField("Преподаватель или тренер (необязательно)", text: $teacher)
                }

                Section("Время и расписание") {
                    DatePicker("Начало", selection: $startDate, displayedComponents: .hourAndMinute)
                        .onChange(of: startDate) { _, newValue in
                            let newStart = Self.minutesFromDate(newValue)
                            if endMinutes <= newStart {
                                endDate = Self.dateFromMinutes(min(23 * 60 + 59, newStart + 60))
                            }
                        }
                    DatePicker("Конец", selection: $endDate, displayedComponents: .hourAndMinute)

                    if endMinutes <= startMinutes {
                        Text("Время окончания должно быть позже начала")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Toggle("Повторять каждую неделю", isOn: $isRecurring.animation())

                    if isRecurring {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Дни недели")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                ForEach(weekdayOptions, id: \.0) { day, label in
                                    let isSelected = weekdays.contains(day)
                                    Button {
                                        if isSelected {
                                            weekdays.remove(day)
                                        } else {
                                            weekdays.insert(day)
                                        }
                                    } label: {
                                        Text(label)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                isSelected ? store.accent.color : Color.primary.opacity(0.08),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            if weekdays.isEmpty {
                                Text("Выбери хотя бы один день недели")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                        .padding(.vertical, 4)
                    } else {
                        DatePicker("Дата", selection: $oneOffDate, displayedComponents: .date)
                    }
                }

                Section("Заметка") {
                    TextField("Например: взять форму, оплатить занятие", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }

                if editing != nil {
                    Section {
                        Button("Удалить занятие", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Внешкольный урок" : "Изменить занятие")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        save()
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .confirmationDialog("Удалить внешкольный урок?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let editing {
                        store.removeExtraLesson(id: editing.id)
                        onDelete?()
                    }
                    dismiss()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                if editing?.isRecurring == true {
                    Text("Занятие будет удалено из всех дней недели.")
                }
            }
        }
    }

    private func save() {
        let model = ExtraLesson(
            id: editing?.id ?? "extra_\(UUID().uuidString)",
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            startTime: DateUtils.minutesToHHMM(startMinutes),
            endTime: DateUtils.minutesToHHMM(endMinutes),
            isDistant: isDistant,
            isRecurring: isRecurring,
            weekdays: isRecurring ? weekdays : [],
            dateISO: DateUtils.isoString(oneOffDate)
        )
        if editing == nil {
            store.addExtraLesson(model)
        } else {
            store.updateExtraLesson(model)
        }
    }
}

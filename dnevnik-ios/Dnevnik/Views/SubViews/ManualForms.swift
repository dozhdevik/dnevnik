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
                        TextField("Оценка (напр. 5)", text: $value)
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

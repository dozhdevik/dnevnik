import SwiftUI

struct GradeCalculatorSheet: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    let subject: SubjectGrades
    let initialMarks: [GradeEntry]

    @State private var addedMarks: [GradeEntry] = []
    @State private var selectedWeight: Int = 1

    private var allMarks: [GradeEntry] { initialMarks + addedMarks }
    private var currentAvg: Double { store.gradeScale.weightedAverage(of: initialMarks) }
    private var nextAvg: Double { store.gradeScale.weightedAverage(of: allMarks) }
    private var nextForecast: Int { store.gradeScale.forecast(average: nextAvg, strictRounding: store.strictRounding) }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Current vs Projected Hero Card
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("СЕЙЧАС")
                                    .font(.caption2.weight(.bold))
                                    .tracking(1.2)
                                    .foregroundStyle(.secondary)
                                Text(store.gradeScale.formatAverage(currentAvg))
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundStyle(.primary)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("БУДЕТ")
                                    .font(.caption2.weight(.bold))
                                    .tracking(1.2)
                                    .foregroundStyle(.secondary)
                                Text(store.gradeScale.formatAverage(nextAvg))
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundStyle(GradeTheme.color(forTier: store.gradeScale.tier(of: nextAvg)))
                                if nextForecast > 0 {
                                    Text("Итог: \(store.gradeScale.label(for: nextForecast))")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(GradeTheme.color(forTier: store.gradeScale.tier(of: nextAvg)))
                                }
                            }
                        }
                        .padding(20)
                        .liquidGlassCard(cornerRadius: 26, tint: store.accent.color.opacity(0.12))

                        // Simulator controls
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Если получу…")
                                    .font(.headline)
                                Spacer()
                                Picker("Вес", selection: $selectedWeight) {
                                    Text("×1").tag(1)
                                    Text("×2").tag(2)
                                    Text("×3").tag(3)
                                    Text("×4").tag(4)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 170)
                            }

                            AdaptiveGlassContainer(spacing: 10) {
                                HStack(spacing: 10) {
                                    ForEach(store.gradeScale.steps, id: \.self) { step in
                                        let label = store.gradeScale.label(for: step)
                                        let color = GradeTheme.color(forTier: store.gradeScale.tier(of: Double(step)))
                                        Button {
                                            withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                                addedMarks.append(GradeEntry(
                                                    id: UUID().uuidString,
                                                    value: label,
                                                    weight: selectedWeight,
                                                    dateISO: DateUtils.isoString(Date()),
                                                    workKind: "Прогноз",
                                                    comment: "",
                                                    periodId: "",
                                                    periodName: "",
                                                    isManual: false,
                                                    isHypothetical: true
                                                ))
                                            }
                                        } label: {
                                            Text(label)
                                                .font(.title3.weight(.bold))
                                                .foregroundStyle(color)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 12)
                                                .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: color.opacity(0.22), interactive: true)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            if !addedMarks.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(addedMarks) { m in
                                            GradeDroplet(value: m.value, weight: m.weight, scale: store.gradeScale)
                                                .onTapGesture {
                                                    withAnimation {
                                                        addedMarks.removeAll { $0.id == m.id }
                                                    }
                                                }
                                        }
                                        Button("Сбросить") {
                                            withAnimation { addedMarks.removeAll() }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 4)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)

                        // "How many needed to reach target"
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Сколько нужно до цели")
                                .font(.headline)

                            ForEach(store.gradeScale.steps.prefix(4), id: \.self) { target in
                                let needBest = store.gradeScale.countNeeded(
                                    base: allMarks,
                                    target: target,
                                    value: store.gradeScale.bestValue,
                                    weight: selectedWeight,
                                    strictRounding: store.strictRounding
                                )
                                HStack {
                                    Text("До «\(store.gradeScale.label(for: target))»")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    if let n = needBest {
                                        if n == 0 {
                                            Text("Уже хватает")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.green)
                                        } else {
                                            Text("\(n) × «\(store.gradeScale.label(for: store.gradeScale.bestValue))» (вес ×\(selectedWeight))")
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(store.accent.color)
                                        }
                                    } else {
                                        Text("> 40 оценок")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)
                    }
                    .padding(16)
                }
            }
            .navigationTitle(subject.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}

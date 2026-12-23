import Charts
import SwiftUI

enum GradesTab: String, CaseIterable, Identifiable {
    case current = "Текущие"
    case finals = "Итоговые"
    var id: String { rawValue }
}

struct GradesView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var activeTab: GradesTab = .current
    @State private var selectedPeriodIndex: Int = 0
    @State private var selectedSubject: SubjectGrades?
    @State private var showAddGrade = false
    @State private var initializedPeriod = false

    private var schoolYear: Int {
        DateUtils.schoolYearStart()
    }

    private var periods: [SchoolYearSystem.Period] {
        store.schoolYearSystem.periods(schoolYear: schoolYear, customHolidays: store.customHolidays)
    }

    private var periodTitles: [String] {
        ["Весь год"] + periods.map(\.name)
    }

    private var activeRange: (from: Date, to: Date)? {
        guard selectedPeriodIndex > 0, let p = periods[safe: selectedPeriodIndex - 1] else {
            return nil
        }
        let end = selectedPeriodIndex >= periods.count
            ? DateUtils.makeDate(year: schoolYear + 1, month: 8, day: 31)
            : p.to
        return (p.from, end)
    }

    private func filterMarks(_ marks: [GradeEntry]) -> [GradeEntry] {
        guard let range = activeRange else { return marks }
        return marks.filter { entry in
            guard let d = entry.date else { return false }
            return d >= range.from && d <= range.to
        }
    }

    private var shownSubjects: [(subject: SubjectGrades, marks: [GradeEntry], avg: Double)] {
        store.mergedGrades.compactMap { sg in
            let filtered = filterMarks(sg.marks)
            guard !filtered.isEmpty else { return nil }
            let avg = store.gradeScale.weightedAverage(of: filtered)
            guard avg > 0 else { return nil }
            return (sg, filtered, avg)
        }
    }

    private var allMarks: [GradeEntry] {
        shownSubjects.flatMap(\.marks)
    }

    private var overallMean: Double {
        guard !shownSubjects.isEmpty else { return 0 }
        return shownSubjects.map(\.avg).reduce(0, +) / Double(shownSubjects.count)
    }

    private var totalNumericCount: Int {
        allMarks.reduce(0) { sum, entry in
            sum + entry.splitValues.compactMap { store.gradeScale.numericValue(of: $0) }.count
        }
    }

    private var trendText: String {
        let cut = DateUtils.addingDays(-30, to: Date())
        let recent = allMarks.filter { ($0.date ?? .distantPast) > cut }
        let before = allMarks.filter { ($0.date ?? .distantPast) <= cut }
        let rAvg = store.gradeScale.weightedAverage(of: recent)
        let bAvg = store.gradeScale.weightedAverage(of: before)
        guard rAvg > 0, bAvg > 0 else { return "" }
        let diff = rAvg - bAvg
        let better = store.gradeScale.isInverted ? -diff : diff
        let threshold = 0.05 * max(1, Double(store.gradeScale.maxValue - store.gradeScale.minValue) / 4.0)
        if abs(diff) >= threshold {
            let arrow = better > 0 ? "↗" : "↘"
            let sign = diff > 0 ? "+" : "−"
            let formatted = String(format: "%.2f", abs(diff)).replacingOccurrences(of: ".", with: ",")
            return "\(arrow) \(sign)\(formatted) за месяц"
        }
        return "→ стабильно"
    }

    private var distribution: [(tier: Int, label: String, count: Int)] {
        var counts: [Int: Int] = [2: 0, 3: 0, 4: 0, 5: 0]
        for entry in allMarks {
            for part in entry.splitValues {
                if let v = store.gradeScale.numericValue(of: part) {
                    let t = store.gradeScale.tier(of: Double(v))
                    if t >= 2 { counts[t, default: 0] += 1 }
                }
            }
        }
        return [5, 4, 3, 2].map { t in (t, store.gradeScale.tierLabel(t), counts[t] ?? 0) }
    }

    private var trendPoints: [(date: Date, avg: Double)] {
        var flat: [(Date, Int, Int)] = []
        for entry in allMarks {
            guard let d = entry.date else { continue }
            for part in entry.splitValues {
                if let v = store.gradeScale.numericValue(of: part) {
                    flat.append((d, v, max(1, entry.weight)))
                }
            }
        }
        flat.sort { $0.0 < $1.0 }
        var sum = 0.0
        var wSum = 0.0
        var points: [(Date, Double)] = []
        for (d, v, w) in flat {
            sum += Double(v * w)
            wSum += Double(w)
            points.append((d, sum / wSum))
        }
        return points
    }

    private var tips: [String] {
        var out: [String] = []
        let scale = store.gradeScale
        guard scale.maxValue <= 20 else { return out }
        for item in shownSubjects {
            let f = scale.forecast(average: item.avg, strictRounding: store.strictRounding)
            if f > 0 && f != scale.bestValue {
                let next = scale.isInverted ? f - 1 : f + 1
                if let n = scale.countNeeded(base: item.marks, target: next, value: scale.bestValue, weight: 1, strictRounding: store.strictRounding),
                   n > 0 && n <= 2 {
                    let word: String
                    if scale == .five {
                        word = n == 1 ? "одна пятёрка" : "две пятёрки"
                    } else {
                        word = (n == 1 ? "одна " : "две ") + "«\(scale.label(for: scale.bestValue))»"
                    }
                    out.append("\(item.subject.name): \(word) — и будет \(scale.label(for: next))")
                }
            }
        }
        return Array(out.prefix(5))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        Picker("Раздел оценок", selection: $activeTab) {
                            ForEach(GradesTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)

                        if activeTab == .finals {
                            FinalGradesView()
                        } else {
                            periodChips

                            if shownSubjects.isEmpty {
                                emptyCard
                            } else {
                                heroCard
                                distributionCard
                                if trendPoints.count >= 2 {
                                    trendCard
                                }
                                if !tips.isEmpty {
                                    tipsCard
                                }

                                Text("Предметы и прогноз")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)

                                ForEach(shownSubjects, id: \.subject.id) { item in
                                    subjectCard(item.subject, marks: item.marks, avg: item.avg)
                                }
                            }
                        }

                        Color.clear.frame(height: 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .refreshable {
                    await store.syncNow()
                }
            }
            .navigationTitle("Оценки")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddGrade = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $selectedSubject) { sg in
                GradeCalculatorSheet(subject: sg, initialMarks: filterMarks(sg.marks))
                    .environmentObject(store)
            }
            .sheet(isPresented: $showAddGrade) {
                AddGradeSheet()
                    .environmentObject(store)
            }
            .onAppear {
                if !initializedPeriod {
                    initializedPeriod = true
                    let cur = store.schoolYearSystem.currentPeriodIndex(customHolidays: store.customHolidays)
                    if cur > 0 {
                        selectedPeriodIndex = cur
                        if shownSubjects.isEmpty { selectedPeriodIndex = 0 }
                    }
                }
            }
        }
    }

    private var periodChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            AdaptiveGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Array(periodTitles.enumerated()), id: \.offset) { idx, title in
                        let selected = selectedPeriodIndex == idx
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedPeriodIndex = idx
                            }
                        } label: {
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? .white : .primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), tint: selected ? store.accent.color : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("СРЕДНИЙ БАЛЛ")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            HStack(alignment: .lastTextBaseline, spacing: 14) {
                Text(store.gradeScale.formatAverage(overallMean))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .foregroundStyle(GradeTheme.color(forTier: store.gradeScale.tier(of: overallMean)))

                if !trendText.isEmpty {
                    Text(trendText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                }
            }

            HStack {
                Text("\(totalNumericCount) \(DateUtils.plural(totalNumericCount, "оценка", "оценки", "оценок")) · \(shownSubjects.count) \(DateUtils.plural(shownSubjects.count, "предмет", "предмета", "предметов"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(store.strictRounding ? "Строгое (0,6)" : "Обычное (0,5)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .liquidGlassCard(cornerRadius: 28, tint: GradeTheme.color(forTier: store.gradeScale.tier(of: overallMean)).opacity(0.12))
    }

    private var distributionCard: some View {
        let maxCount = max(1, distribution.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Из чего складывается")
                .font(.subheadline.weight(.bold))
            ForEach(distribution, id: \.tier) { row in
                HStack(spacing: 10) {
                    Text(row.label)
                        .font(.caption.weight(.bold))
                        .frame(width: 44, alignment: .leading)
                        .foregroundStyle(GradeTheme.color(forTier: row.tier))

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(GradeTheme.color(forTier: row.tier).gradient)
                                .frame(width: max(row.count > 0 ? 10 : 0, geo.size.width * CGFloat(row.count) / CGFloat(maxCount)))
                        }
                    }
                    .frame(height: 10)

                    Text("\(row.count)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24)
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Как менялся средний")
                .font(.subheadline.weight(.bold))
            Chart(Array(trendPoints.enumerated()), id: \.offset) { _, pt in
                LineMark(
                    x: .value("Дата", pt.date),
                    y: .value("Средний", pt.avg)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(store.accent.color.gradient)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                AreaMark(
                    x: .value("Дата", pt.date),
                    yStart: .value("Min", Double(store.gradeScale.minValue)),
                    yEnd: .value("Средний", pt.avg)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [store.accent.color.opacity(0.28), store.accent.color.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .chartYScale(domain: Double(store.gradeScale.minValue)...Double(store.gradeScale.maxValue))
            .frame(height: 160)
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24)
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Стоит подтянуть", systemImage: "lightbulb.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.orange)
            ForEach(tips, id: \.self) { tip in
                Text("• \(tip)")
                    .font(.subheadline)
                    .foregroundStyle(.primary.opacity(0.9))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .liquidGlassCard(cornerRadius: 24, tint: .orange.opacity(0.10))
    }

    private func subjectCard(_ subject: SubjectGrades, marks: [GradeEntry], avg: Double) -> some View {
        let forecast = store.gradeScale.forecast(average: avg, strictRounding: store.strictRounding)
        let color = GradeTheme.color(forTier: store.gradeScale.tier(of: avg))

        return Button {
            selectedSubject = subject
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(subject.name)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("\(marks.count) \(DateUtils.plural(marks.count, "запись", "записи", "записей"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.gradeScale.formatAverage(avg))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(color)
                        if forecast > 0 {
                            Text("→ \(store.gradeScale.label(for: forecast))")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(color.opacity(0.9))
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    AdaptiveGlassContainer(spacing: 6) {
                        HStack(spacing: 8) {
                            ForEach(marks) { entry in
                                GradeDroplet(value: entry.value, weight: entry.weight, scale: store.gradeScale)
                                    .contextMenu {
                                        if entry.isManual {
                                            Button(role: .destructive) {
                                                store.removeManualGrade(subject: subject.name, entryId: entry.id)
                                            } label: {
                                                Label("Удалить оценку", systemImage: "trash")
                                            }
                                        }
                                        Button {
                                            UIPasteboard.general.string = "\(subject.name): \(entry.value) (\(entry.dateISO))"
                                        } label: {
                                            Label("Скопировать", systemImage: "doc.on.doc")
                                        }
                                    } preview: {
                                        GradePreviewCard(
                                            subject: subject.name,
                                            value: entry.value,
                                            weight: entry.weight,
                                            dateText: entry.date.map { DateUtils.dayTitle($0) } ?? entry.dateISO,
                                            workKind: entry.workKind,
                                            comment: entry.comment,
                                            scale: store.gradeScale
                                        )
                                    }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(16)
            .liquidGlassCard(cornerRadius: 24, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar")
                .font(.system(size: 36))
                .foregroundStyle(store.accent.color.opacity(0.75))
            Text("Оценок за этот период нет")
                .font(.headline)
            Text("Выбери другой период или нажми «+», чтобы добавить оценку вручную.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .liquidGlassCard(cornerRadius: 24)
    }
}

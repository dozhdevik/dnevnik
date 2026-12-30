import Charts
import SwiftUI

enum GradesTab: String, CaseIterable, Identifiable {
    case current = "Текущие"
    case finals = "Итоговые"
    var id: String { rawValue }
}

private struct GradesSnapshot {
    struct SubjectRow: Identifiable {
        var id: String { subject.id }
        let subject: SubjectGrades
        let marks: [GradeEntry]
        let originalValues: [String: String]
        let avg: Double
        let forecast: Int
    }

    let periodTitles: [String]
    let rows: [SubjectRow]
    let overallMean: Double
    let totalNumericCount: Int
    let trendText: String
    let distribution: [(tier: Int, label: String, count: Int)]
    let trendPoints: [(date: Date, avg: Double)]
    let tips: [String]

    static let empty = GradesSnapshot(
        periodTitles: ["Весь год"],
        rows: [],
        overallMean: 0,
        totalNumericCount: 0,
        trendText: "",
        distribution: [],
        trendPoints: [],
        tips: []
    )
}

struct GradesView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var activeTab: GradesTab = .current
    @State private var selectedPeriodIndex: Int = 0
    @State private var selectedSubject: SubjectGrades?
    @State private var showAddGrade = false
    @State private var initializedPeriod = false
    @State private var snapshot: GradesSnapshot = .empty

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let err = store.syncError {
                            syncErrorBanner(err)
                        }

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

                            if snapshot.rows.isEmpty {
                                emptyCard
                            } else {
                                heroCard
                                distributionCard
                                if snapshot.trendPoints.count >= 2 {
                                    trendCard
                                }
                                if !snapshot.tips.isEmpty {
                                    tipsCard
                                }

                                Text("Предметы и прогноз")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)

                                ForEach(snapshot.rows) { row in
                                    subjectCard(row)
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
                    recomputeSnapshot()
                }
            }
            .navigationTitle("Оценки")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if store.isSignedIn {
                        Button {
                            Task {
                                await store.syncNow()
                                recomputeSnapshot()
                            }
                        } label: {
                            if store.isSyncing {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .disabled(store.isSyncing)
                    }
                    Button {
                        showAddGrade = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $selectedSubject) { sg in
                let marks = snapshot.rows.first(where: { $0.id == sg.id })?.marks
                    ?? store.gradeScale.convertedEntries(sg.marks, from: store.sourceGradeScale)
                GradeCalculatorSheet(subject: sg, initialMarks: marks)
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
                    }
                }
                recomputeSnapshot()
                if selectedPeriodIndex > 0 && snapshot.rows.isEmpty {
                    selectedPeriodIndex = 0
                    recomputeSnapshot()
                }
            }
            .onChange(of: selectedPeriodIndex) { _, _ in recomputeSnapshot() }
            .onChange(of: store.grades) { _, _ in recomputeSnapshot() }
            .onChange(of: store.manualGrades) { _, _ in recomputeSnapshot() }
            .onChange(of: store.gradeScale) { _, _ in recomputeSnapshot() }
            .onChange(of: store.sourceGradeScale) { _, _ in recomputeSnapshot() }
            .onChange(of: store.strictRounding) { _, _ in recomputeSnapshot() }
            .onChange(of: store.schoolYearSystem) { _, _ in recomputeSnapshot() }
            .onChange(of: store.customHolidays) { _, _ in recomputeSnapshot() }
        }
    }

    private func recomputeSnapshot() {
        let schoolYear = DateUtils.schoolYearStart()
        let periods = store.schoolYearSystem.periods(schoolYear: schoolYear, customHolidays: store.customHolidays)
        let titles = ["Весь год"] + periods.map(\.name)
        let scale = store.gradeScale
        let sourceScale = store.sourceGradeScale
        let strict = store.strictRounding

        let activeRange: (from: Date, to: Date)? = {
            guard selectedPeriodIndex > 0, let p = periods[safe: selectedPeriodIndex - 1] else { return nil }
            let end = selectedPeriodIndex >= periods.count
                ? DateUtils.makeDate(year: schoolYear + 1, month: 8, day: 31)
                : p.to
            return (p.from, end)
        }()

        var rows: [GradesSnapshot.SubjectRow] = []
        var allMarks: [GradeEntry] = []

        for sg in store.mergedGrades {
            let filtered: [GradeEntry]
            if let range = activeRange {
                filtered = sg.marks.filter { entry in
                    guard let d = entry.date else { return false }
                    return d >= range.from && d <= range.to
                }
            } else {
                filtered = sg.marks
            }
            guard !filtered.isEmpty else { continue }
            let converted = scale.convertedEntries(filtered, from: sourceScale)
            var originals: [String: String] = [:]
            if sourceScale != scale {
                for (orig, conv) in zip(filtered, converted) where orig.value != conv.value {
                    originals[conv.id] = orig.value
                }
            }
            let avg = scale.weightedAverage(of: converted)
            guard avg > 0 else { continue }
            let f = scale.forecast(average: avg, strictRounding: strict)
            rows.append(.init(subject: sg, marks: converted, originalValues: originals, avg: avg, forecast: f))
            allMarks.append(contentsOf: converted)
        }

        let overallMean = rows.isEmpty ? 0 : rows.map(\.avg).reduce(0, +) / Double(rows.count)

        var totalNumericCount = 0
        var counts: [Int: Int] = [2: 0, 3: 0, 4: 0, 5: 0]
        var flat: [(Date, Int, Int)] = []
        let cut = DateUtils.addingDays(-30, to: Date())
        var rSum = 0.0, rW = 0.0, bSum = 0.0, bW = 0.0

        for entry in allMarks {
            let d = entry.date
            let w = max(1, entry.weight)
            let isRecent = (d ?? .distantPast) > cut
            for part in entry.splitValues {
                guard let v = scale.numericValue(of: part) else { continue }
                totalNumericCount += 1
                let t = scale.tier(of: Double(v))
                if t >= 2 { counts[t, default: 0] += 1 }
                let dv = Double(v)
                let dw = Double(w)
                if isRecent {
                    rSum += dv * dw; rW += dw
                } else {
                    bSum += dv * dw; bW += dw
                }
                if let d {
                    flat.append((d, v, w))
                }
            }
        }

        let trendText: String = {
            guard rW > 0, bW > 0 else { return "" }
            let diff = (rSum / rW) - (bSum / bW)
            let better = scale.isInverted ? -diff : diff
            let threshold = 0.05 * max(1, Double(scale.maxValue - scale.minValue) / 4.0)
            if abs(diff) >= threshold {
                let arrow = better > 0 ? "↗" : "↘"
                let sign = diff > 0 ? "+" : "−"
                let formatted = String(format: "%.2f", abs(diff)).replacingOccurrences(of: ".", with: ",")
                return "\(arrow) \(sign)\(formatted) за месяц"
            }
            return "→ стабильно"
        }()

        let distribution = [5, 4, 3, 2].map { t in (t, scale.tierLabel(t), counts[t] ?? 0) }

        flat.sort { $0.0 < $1.0 }
        var sum = 0.0, wSum = 0.0
        var points: [(Date, Double)] = []
        points.reserveCapacity(flat.count)
        for (d, v, w) in flat {
            sum += Double(v * w)
            wSum += Double(w)
            points.append((d, sum / wSum))
        }

        var tips: [String] = []
        if scale.maxValue <= 20 {
            for row in rows {
                if row.forecast > 0 && row.forecast != scale.bestValue {
                    let next = scale.isInverted ? row.forecast - 1 : row.forecast + 1
                    if let n = scale.countNeeded(base: row.marks, target: next, value: scale.bestValue, weight: 1, strictRounding: strict),
                       n > 0 && n <= 2 {
                        let word: String
                        if scale == .five {
                            word = n == 1 ? "одна пятёрка" : "две пятёрки"
                        } else {
                            word = (n == 1 ? "одна " : "две ") + "«\(scale.label(for: scale.bestValue))»"
                        }
                        tips.append("\(row.subject.name): \(word) — и будет \(scale.label(for: next))")
                        if tips.count >= 5 { break }
                    }
                }
            }
        }

        snapshot = GradesSnapshot(
            periodTitles: titles,
            rows: rows,
            overallMean: overallMean,
            totalNumericCount: totalNumericCount,
            trendText: trendText,
            distribution: distribution,
            trendPoints: points,
            tips: tips
        )
    }

    private func syncErrorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(4)
            Spacer()
            Button {
                store.syncError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .liquidGlassCard(cornerRadius: 18, tint: .orange.opacity(0.18))
    }

    private var periodChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(snapshot.periodTitles.enumerated()), id: \.offset) { idx, title in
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
                            .liquidGlass(in: Capsule(), tint: selected ? store.accent.color : nil, interactive: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var heroCard: some View {
        let tierColor = GradeTheme.color(forTier: store.gradeScale.tier(of: snapshot.overallMean))
        return VStack(alignment: .leading, spacing: 6) {
            Text("СРЕДНИЙ БАЛЛ")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            HStack(alignment: .lastTextBaseline, spacing: 14) {
                Text(store.gradeScale.formatAverage(snapshot.overallMean))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .foregroundStyle(tierColor)

                if !snapshot.trendText.isEmpty {
                    Text(snapshot.trendText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                }
            }

            HStack {
                Text("\(snapshot.totalNumericCount) \(DateUtils.plural(snapshot.totalNumericCount, "оценка", "оценки", "оценок")) · \(snapshot.rows.count) \(DateUtils.plural(snapshot.rows.count, "предмет", "предмета", "предметов"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(store.strictRounding ? "Строгое (0,6)" : "Обычное (0,5)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .liquidGlassCard(cornerRadius: 28, tint: tierColor.opacity(0.12))
    }

    private var distributionCard: some View {
        let maxCount = max(1, snapshot.distribution.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Из чего складывается")
                .font(.subheadline.weight(.bold))
            ForEach(snapshot.distribution, id: \.tier) { row in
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
            Chart(Array(snapshot.trendPoints.enumerated()), id: \.offset) { _, pt in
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
            ForEach(snapshot.tips, id: \.self) { tip in
                Text("• \(tip)")
                    .font(.subheadline)
                    .foregroundStyle(.primary.opacity(0.9))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .liquidGlassCard(cornerRadius: 24, tint: .orange.opacity(0.10))
    }

    private func subjectCard(_ row: GradesSnapshot.SubjectRow) -> some View {
        let color = GradeTheme.color(forTier: store.gradeScale.tier(of: row.avg))

        return Button {
            selectedSubject = row.subject
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.subject.name)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("\(row.marks.count) \(DateUtils.plural(row.marks.count, "запись", "записи", "записей"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.gradeScale.formatAverage(row.avg))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(color)
                        if row.forecast > 0 {
                            Text("→ \(store.gradeScale.label(for: row.forecast))")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(color.opacity(0.9))
                        }
                    }
                }

                // Lightweight chips inside Liquid Glass card (avoids 15+ nested GlassEffectContainers -> 120 FPS!)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(row.marks) { entry in
                            FastGradeChip(value: entry.value, weight: entry.weight, scale: store.gradeScale)
                                .contextMenu {
                                    if entry.isManual {
                                        Button(role: .destructive) {
                                            store.removeManualGrade(subject: row.subject.name, entryId: entry.id)
                                        } label: {
                                            Label("Удалить оценку", systemImage: "trash")
                                        }
                                    }
                                    Button {
                                        UIPasteboard.general.string = "\(row.subject.name): \(entry.value) (\(entry.dateISO))"
                                    } label: {
                                        Label("Скопировать", systemImage: "doc.on.doc")
                                    }
                                } preview: {
                                    GradePreviewCard(
                                        subject: row.subject.name,
                                        value: entry.value,
                                        weight: entry.weight,
                                        dateText: entry.date.map { DateUtils.dayTitle($0) } ?? entry.dateISO,
                                        workKind: entry.workKind,
                                        comment: entry.comment,
                                        scale: store.gradeScale,
                                        originalValue: row.originalValues[entry.id]
                                    )
                                }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            .padding(16)
            .liquidGlassCard(cornerRadius: 24)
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

/// Ultra-lightweight tinted capsule for high-density grade rows (no extra Liquid Glass pass per mark).
private struct FastGradeChip: View {
    let value: String
    let weight: Int
    let scale: GradeScale

    private var tierColor: Color {
        let firstPart = value.replacingOccurrences(of: "\\", with: "/").split(separator: "/").first.map(String.init) ?? value
        return GradeTheme.color(forValue: firstPart, scale: scale)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Text(value)
                .font(value.count >= 3 ? .caption.weight(.bold) : .subheadline.weight(.bold))
                .foregroundStyle(tierColor)
                .frame(minWidth: 32, minHeight: 32)
                .padding(.horizontal, value.count >= 3 ? 6 : 0)
                .background(tierColor.opacity(0.18), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(tierColor.opacity(0.32), lineWidth: 0.7)
                }

            if weight > 1 {
                Text("×\(weight)")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(tierColor, in: Capsule())
                    .offset(x: 4, y: -4)
            }
        }
    }
}

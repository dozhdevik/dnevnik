import SwiftUI

struct FinalGradesView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var inspectedCell: InspectedFinalMark?

    private struct InspectedFinalMark: Identifiable {
        let id = UUID()
        let subject: String
        let columnCode: String
        let entry: FinalMarkEntry
    }

    private struct PeriodColumn: Identifiable {
        let id: String
        let header: String
        let subHeader: String? // e.g. "1П" under "2Ч", "2П" under "4Ч"
        let kind: FinalMarkKind
        let number: Int?
        let pairedHalfNumber: Int? // 1 under 2Ч, 2 under 4Ч
        let extraKey: String? // matches extra group key for ДОПn
    }

    private var subjects: [SubjectGrades] {
        store.mergedGrades
    }

    private var allFinalMarks: [FinalMarkEntry] {
        subjects.flatMap(\.finalMarks)
    }

    private var hasFirstHalf: Bool {
        allFinalMarks.contains { $0.kind == .half && ($0.number == 1 || $0.title.contains("1")) }
    }

    private var hasSecondHalf: Bool {
        allFinalMarks.contains { $0.kind == .half && ($0.number == 2 || $0.title.contains("2")) }
    }

    private var hasAnyYearMark: Bool {
        subjects.contains { sg in
            !sg.yearMark.isEmpty || sg.finalMarks.contains { $0.kind == .year }
        }
    }

    private var extraKeys: [String] {
        var order: [String] = []
        var seen = Set<String>()
        for m in allFinalMarks where m.kind == .extra {
            let key = m.periodId.isEmpty ? m.title.lowercased() : m.periodId
            if seen.insert(key).inserted {
                order.append(key)
            }
        }
        return order
    }

    private var scrollableColumns: [PeriodColumn] {
        var cols: [PeriodColumn] = []
        switch store.schoolYearSystem {
        case .quarters:
            for n in 1...4 {
                let half: Int? = (n == 2 && hasFirstHalf) ? 1 : ((n == 4 && hasSecondHalf) ? 2 : nil)
                cols.append(PeriodColumn(
                    id: "q_\(n)",
                    header: "\(n)Ч",
                    subHeader: half.map { "\($0)П" },
                    kind: .quarter,
                    number: n,
                    pairedHalfNumber: half,
                    extraKey: nil
                ))
            }
        case .trimesters:
            for n in 1...3 {
                cols.append(PeriodColumn(
                    id: "t_\(n)",
                    header: "\(n)Т",
                    subHeader: nil,
                    kind: .trimester,
                    number: n,
                    pairedHalfNumber: nil,
                    extraKey: nil
                ))
            }
        case .modules:
            let autoCount = store.schoolYearSystem.periods(
                schoolYear: DateUtils.schoolYearStart(),
                customHolidays: store.customHolidays
            ).count
            let maxSeen = allFinalMarks.filter { $0.kind == .module }.compactMap(\.number).max() ?? 0
            let total = max(5, max(autoCount, maxSeen))
            for n in 1...total {
                cols.append(PeriodColumn(
                    id: "m_\(n)",
                    header: "\(n)М",
                    subHeader: nil,
                    kind: .module,
                    number: n,
                    pairedHalfNumber: nil,
                    extraKey: nil
                ))
            }
        case .halves:
            for n in 1...2 {
                cols.append(PeriodColumn(
                    id: "h_\(n)",
                    header: "\(n)П",
                    subHeader: nil,
                    kind: .half,
                    number: n,
                    pairedHalfNumber: nil,
                    extraKey: nil
                ))
            }
        case .custom:
            let count = max(2, store.schoolYearSystem.periods(
                schoolYear: DateUtils.schoolYearStart(),
                customHolidays: store.customHolidays
            ).count)
            for n in 1...count {
                cols.append(PeriodColumn(
                    id: "c_\(n)",
                    header: "\(n)П",
                    subHeader: nil,
                    kind: .quarter,
                    number: n,
                    pairedHalfNumber: nil,
                    extraKey: nil
                ))
            }
        }

        // Exam & extra columns (only shown when at least one mark exists)
        if allFinalMarks.contains(where: { $0.kind == .oge }) {
            cols.append(PeriodColumn(id: "oge", header: "ОГЭ", subHeader: nil, kind: .oge, number: nil, pairedHalfNumber: nil, extraKey: nil))
        }
        if allFinalMarks.contains(where: { $0.kind == .ege }) {
            cols.append(PeriodColumn(id: "ege", header: "ЕГЭ", subHeader: nil, kind: .ege, number: nil, pairedHalfNumber: nil, extraKey: nil))
        }
        for (i, key) in extraKeys.enumerated() {
            cols.append(PeriodColumn(id: "extra_\(i)", header: "ДОП\(i + 1)", subHeader: nil, kind: .extra, number: i + 1, pairedHalfNumber: nil, extraKey: key))
        }

        // If no year marks exist yet, ГОД scrolls along with the other columns
        if !hasAnyYearMark {
            cols.append(yearColumn)
        }
        return cols
    }

    private var yearColumn: PeriodColumn {
        PeriodColumn(id: "year", header: "ГОД", subHeader: nil, kind: .year, number: nil, pairedHalfNumber: nil, extraKey: nil)
    }

    private let subjectColWidth: CGFloat = 128
    private let colWidth: CGFloat = 56
    private let rowHeight: CGFloat = 58
    private let headerHeight: CGFloat = 46

    var body: some View {
        if subjects.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "tablecells")
                    .font(.system(size: 36))
                    .foregroundStyle(store.accent.color.opacity(0.75))
                Text("Итоговых оценок пока нет")
                    .font(.headline)
                Text("Когда учитель выставит оценки за период, экзамен или год — они появятся здесь.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(32)
            .liquidGlassCard(cornerRadius: 24)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                tableCard
                    .sheet(item: $inspectedCell) { item in
                        finalMarkDetailSheet(item)
                    }

                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.caption2)
                    Text("Нажми на любую оценку, чтобы увидеть расшифровку периода или экзамена.")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
        }
    }

    private var tableCard: some View {
        HStack(alignment: .top, spacing: 0) {
            // Fixed Left Column: Subject names
            VStack(spacing: 0) {
                Text("ПРЕДМЕТ")
                    .font(.caption2.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                    .frame(width: subjectColWidth, height: headerHeight, alignment: .leading)
                    .padding(.leading, 14)

                Divider()

                ForEach(Array(subjects.enumerated()), id: \.element.id) { idx, sg in
                    Text(SubjectAliases.oneWord(sg.name))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: subjectColWidth, height: rowHeight, alignment: .leading)
                        .padding(.leading, 14)
                        .padding(.trailing, 6)

                    if idx < subjects.count - 1 {
                        Divider().opacity(0.5)
                    }
                }
            }
            .background(Color.primary.opacity(0.02))

            Divider().opacity(0.6)

            // Horizontally scrollable period / exam / extra columns
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(scrollableColumns) { col in
                            columnHeader(col)
                        }
                    }

                    Divider()

                    ForEach(Array(subjects.enumerated()), id: \.element.id) { idx, sg in
                        HStack(spacing: 0) {
                            ForEach(scrollableColumns) { col in
                                cellView(subject: sg, column: col)
                            }
                        }

                        if idx < subjects.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }

            // Pinned Right Column: ГОД (only pinned when at least one year mark is set!)
            if hasAnyYearMark {
                Divider().opacity(0.75)

                VStack(spacing: 0) {
                    columnHeader(yearColumn)
                        .background(store.accent.color.opacity(0.08))

                    Divider()

                    ForEach(Array(subjects.enumerated()), id: \.element.id) { idx, sg in
                        cellView(subject: sg, column: yearColumn)
                            .background(store.accent.color.opacity(0.05))

                        if idx < subjects.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
        }
        .liquidGlassCard(cornerRadius: 24)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func columnHeader(_ col: PeriodColumn) -> some View {
        VStack(spacing: 1) {
            Text(col.header)
                .font(.caption.weight(.bold))
                .foregroundStyle(col.kind == .year ? store.accent.color : (col.kind == .oge || col.kind == .ege ? .orange : .secondary))
            if let sub = col.subHeader {
                Text(sub)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(store.accent.color.opacity(0.85))
            }
        }
        .frame(width: colWidth, height: headerHeight)
    }

    private func cellView(subject sg: SubjectGrades, column col: PeriodColumn) -> some View {
        let primary = findMark(in: sg, for: col)
        let pairedHalf = col.pairedHalfNumber.flatMap { hNum in
            sg.finalMarks.first { $0.kind == .half && ($0.number == hNum || $0.title.contains("\(hNum)")) }
        }

        return VStack(spacing: 3) {
            if let entry = primary {
                gradePill(entry.value, compact: pairedHalf != nil) {
                    inspectedCell = InspectedFinalMark(subject: sg.name, columnCode: col.header, entry: entry)
                }
            } else if pairedHalf == nil {
                Text("—")
                    .font(.subheadline)
                    .foregroundStyle(.quaternary)
            }

            if let half = pairedHalf, let hNum = col.pairedHalfNumber {
                gradePill(half.value, compact: true, isHalfBadge: true) {
                    inspectedCell = InspectedFinalMark(subject: sg.name, columnCode: "\(hNum)П", entry: half)
                }
            }
        }
        .frame(width: colWidth, height: rowHeight)
    }

    private func gradePill(_ rawValue: String, compact: Bool, isHalfBadge: Bool = false, action: @escaping () -> Void) -> some View {
        let value = store.displayGrade(rawValue)
        let firstPart = value.replacingOccurrences(of: "\\", with: "/").split(separator: "/").first.map(String.init) ?? value
        let color = GradeTheme.color(forValue: firstPart, scale: store.gradeScale)

        return Button(action: action) {
            Text(value)
                .font((compact ? Font.caption : Font.subheadline).weight(.bold))
                .foregroundStyle(color)
                .frame(minWidth: compact ? 28 : 34, minHeight: compact ? 20 : 30)
                .padding(.horizontal, value.count >= 2 ? 4 : 0)
                .background(
                    color.opacity(isHalfBadge ? 0.14 : 0.20),
                    in: RoundedRectangle(cornerRadius: isHalfBadge ? 7 : 10, style: .continuous)
                )
                .overlay {
                    if isHalfBadge {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(color.opacity(0.45), lineWidth: 0.8)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func findMark(in sg: SubjectGrades, for col: PeriodColumn) -> FinalMarkEntry? {
        switch col.kind {
        case .year:
            if let explicit = sg.finalMarks.first(where: { $0.kind == .year }) {
                return explicit
            }
            if !sg.yearMark.isEmpty {
                return FinalMarkEntry(
                    id: "legacy_yr_\(sg.id)",
                    value: sg.yearMark,
                    kind: .year,
                    title: "Годовая оценка"
                )
            }
            return nil
        case .oge:
            return sg.finalMarks.first { $0.kind == .oge }
        case .ege:
            return sg.finalMarks.first { $0.kind == .ege }
        case .extra:
            guard let key = col.extraKey else { return nil }
            return sg.finalMarks.first {
                $0.kind == .extra && (($0.periodId.isEmpty ? $0.title.lowercased() : $0.periodId) == key)
            }
        case .quarter, .trimester, .module, .half:
            guard let n = col.number else { return nil }
            if let exact = sg.finalMarks.first(where: { $0.kind == col.kind && $0.number == n }) {
                return exact
            }
            // Fallback match when custom/quarter marks come back without exact kind tag
            if col.kind == .quarter {
                return sg.finalMarks.first {
                    ($0.kind == .quarter || $0.kind == .trimester || $0.kind == .module) && $0.number == n
                }
            }
            return nil
        }
    }

    private func finalMarkDetailSheet(_ item: InspectedFinalMark) -> some View {
        let displayVal = store.displayGrade(item.entry.value)
        let origVal = store.originalGradeIfConverted(item.entry.value)
        let color = GradeTheme.color(forValue: displayVal, scale: store.gradeScale)
        return NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                VStack(spacing: 16) {
                    Text(displayVal)
                        .font(.system(size: displayVal.count >= 3 ? 40 : 64, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                        .frame(width: 110, height: 110)
                        .liquidGlass(in: Circle(), tint: color.opacity(0.24))

                    VStack(spacing: 6) {
                        Text(item.subject)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("\(item.columnCode) · \(item.entry.title)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if let origVal {
                            Text("В оригинале: \(origVal) (\(store.sourceGradeScale.title))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !item.entry.comment.isEmpty || !item.entry.dateISO.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            if !item.entry.dateISO.isEmpty {
                                Label(item.entry.dateISO, systemImage: "calendar")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if !item.entry.comment.isEmpty {
                                Text(item.entry.comment)
                                    .font(.body)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .liquidGlassCard(cornerRadius: 20)
                        .padding(.horizontal, 16)
                    }

                    Spacer()
                }
                .padding(.top, 28)
            }
            .navigationTitle("Итоговая оценка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { inspectedCell = nil }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

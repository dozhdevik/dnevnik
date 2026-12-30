import Foundation

/// Exact port of `Scale.java` — all 7 grading systems, tier mapping, rounding forecast, and calculator helpers.
enum GradeScale: Int, CaseIterable, Identifiable, Codable {
    case five = 0
    case ten = 1
    case twelve = 2
    case hundred = 3
    case twenty = 4
    case sixInverted = 5
    case letters = 6

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .five: return "5-балльная"
        case .ten: return "10-балльная"
        case .twelve: return "12-балльная"
        case .hundred: return "100-балльная"
        case .twenty: return "20-балльная"
        case .sixInverted: return "1–6, где 1 лучшая"
        case .letters: return "Буквы A–F"
        }
    }

    var hint: String {
        switch self {
        case .five: return "Россия и большинство школ СНГ"
        case .ten: return "Беларусь, Молдова, Грузия, Армения, Латвия, Литва"
        case .twelve: return "Украина"
        case .hundred: return "Рейтинг, проценты, колледжи и вузы"
        case .twenty: return "Франция, Бельгия, Португалия"
        case .sixInverted: return "Германия, Швейцария (1 — «отлично»)"
        case .letters: return "США, Великобритания и международные школы"
        }
    }

    var minValue: Int { 1 }

    var maxValue: Int {
        switch self {
        case .five, .letters: return 5
        case .ten: return 10
        case .twelve: return 12
        case .hundred: return 100
        case .twenty: return 20
        case .sixInverted: return 6
        }
    }

    var isInverted: Bool { self == .sixInverted }

    var bestValue: Int { isInverted ? minValue : maxValue }

    /// Numeric value in this scale, or `nil` for non-numeric marks like "н", "зач", empty.
    func numericValue(of raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return nil }
        if self == .letters {
            if trimmed.hasPrefix("FF") || trimmed.hasPrefix("ЕЕ") {
                return 1
            }
            guard let first = trimmed.first else { return nil }
            switch first {
            case "A", "А": return 5
            case "B", "В": return 4
            case "C", "С": return 3
            case "D": return 3
            case "E", "F", "Е": return 2
            case "1"..."5": return Int(String(first))
            default: return nil
            }
        }
        var digits = ""
        for ch in trimmed {
            if ch.isNumber && digits.count < 3 {
                digits.append(ch)
            } else {
                break
            }
        }
        guard let v = Int(digits), v >= minValue && v <= maxValue else { return nil }
        return v
    }

    /// Fraction from worst (0) to best (1).
    func fraction(of value: Double) -> Double {
        let span = Double(maxValue - minValue)
        guard span > 0 else { return 0 }
        let clamped = max(0, min(1, (value - Double(minValue)) / span))
        return isInverted ? (1 - clamped) : clamped
    }

    /// Color tier: 5 excellent, 4 good, 3 fair, 2 bad, 0 non-grade.
    func tier(of value: Double) -> Int {
        guard value > 0 else { return 0 }
        switch self {
        case .five, .letters:
            return max(2, min(5, Int(value.rounded())))
        case .sixInverted:
            let r = Int(value.rounded())
            return r <= 1 ? 5 : r == 2 ? 4 : r <= 4 ? 3 : 2
        case .twelve:
            return value >= 10 ? 5 : value >= 7 ? 4 : value >= 4 ? 3 : 2
        case .ten:
            return value >= 9 ? 5 : value >= 7 ? 4 : value >= 5 ? 3 : 2
        case .hundred:
            return value >= 85 ? 5 : value >= 70 ? 4 : value >= 50 ? 3 : 2
        case .twenty:
            let f = fraction(of: value)
            return f >= 0.8 ? 5 : f >= 0.6 ? 4 : f >= 0.5 ? 3 : 2
        }
    }

    func tierLabel(_ tier: Int) -> String {
        switch self {
        case .ten: return ["", "", "1–4", "5–6", "7–8", "9–10"][safe: tier] ?? ""
        case .twelve: return ["", "", "1–3", "4–6", "7–9", "10–12"][safe: tier] ?? ""
        case .hundred: return ["", "", "<50", "50–69", "70–84", "85+"][safe: tier] ?? ""
        case .twenty: return ["", "", "<10", "10–11", "12–15", "16+"][safe: tier] ?? ""
        case .sixInverted: return ["", "", "5–6", "3–4", "2", "1"][safe: tier] ?? ""
        case .letters: return ["", "", "F–FF", "D", "B", "A"][safe: tier] ?? ""
        case .five: return String(tier)
        }
    }

    func label(for value: Int) -> String {
        if self == .letters {
            return value >= 5 ? "A" : value == 4 ? "B" : value == 3 ? "D" : value == 2 ? "F" : "FF"
        }
        return String(value)
    }

    // MARK: - Local Conversion Between Grading Systems

    /// Maps a numeric mark in this scale to the canonical 5-point scale (1–5).
    private func toFivePoint(_ value: Int) -> Int {
        switch self {
        case .five, .letters:
            return max(1, min(5, value))
        case .ten:
            if value >= 9 { return 5 }
            if value >= 7 { return 4 }
            if value >= 5 { return 3 }
            if value >= 3 { return 2 }
            return 1
        case .twelve:
            if value >= 10 { return 5 }
            if value >= 7 { return 4 }
            if value >= 4 { return 3 }
            if value >= 2 { return 2 }
            return 1
        case .hundred:
            if value >= 85 { return 5 }
            if value >= 70 { return 4 }
            if value >= 50 { return 3 }
            if value >= 30 { return 2 }
            return 1
        case .twenty:
            if value >= 17 { return 5 }
            if value >= 13 { return 4 }
            if value >= 9 { return 3 }
            if value >= 5 { return 2 }
            return 1
        case .sixInverted:
            if value <= 1 { return 5 }
            if value == 2 { return 4 }
            if value <= 4 { return 3 }
            if value == 5 { return 2 }
            return 1
        }
    }

    /// Maps a canonical 5-point mark (1–5) into this scale's numeric representation.
    private func fromFivePoint(_ five: Int) -> Int {
        let clamped = max(1, min(5, five))
        switch self {
        case .five, .letters:
            return clamped
        case .ten:
            switch clamped {
            case 5: return 10
            case 4: return 8
            case 3: return 6
            case 2: return 4
            default: return 2
            }
        case .twelve:
            switch clamped {
            case 5: return 12
            case 4: return 9
            case 3: return 6
            case 2: return 3
            default: return 1
            }
        case .hundred:
            switch clamped {
            case 5: return 100
            case 4: return 80
            case 3: return 60
            case 2: return 40
            default: return 20
            }
        case .twenty:
            switch clamped {
            case 5: return 20
            case 4: return 16
            case 3: return 12
            case 2: return 8
            default: return 4
            }
        case .sixInverted:
            switch clamped {
            case 5: return 1
            case 4: return 2
            case 3: return 3
            case 2: return 5
            default: return 6
            }
        }
    }

    /// Converts a numeric mark from `source` scale into this scale.
    func convertNumeric(_ value: Int, from source: GradeScale) -> Int {
        guard self != source else { return value }
        return fromFivePoint(source.toFivePoint(value))
    }

    /// Converts a raw mark string (including split marks like "3/2" and +/- modifiers) from `source` into this scale.
    /// Non-grade marks such as "н", "б", "зач" are returned unchanged.
    func convertValue(_ raw: String, from source: GradeScale) -> String {
        guard self != source else { return raw }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return raw }
        let normalized = trimmed.replacingOccurrences(of: "\\", with: "/")
        if normalized.contains("/") {
            let parts = normalized.split(separator: "/", omittingEmptySubsequences: false)
            return parts.map { part in
                convertSingleValue(part.trimmingCharacters(in: .whitespacesAndNewlines), from: source)
            }.joined(separator: "/")
        }
        return convertSingleValue(trimmed, from: source)
    }

    private func convertSingleValue(_ raw: String, from source: GradeScale) -> String {
        guard !raw.isEmpty else { return raw }
        var body = raw
        var suffix = ""
        if let last = raw.last, last == "+" || last == "-" {
            suffix = String(last)
            body = String(raw.dropLast())
        }
        guard !body.isEmpty else { return raw }
        let upper = body.uppercased()

        let srcNum: Int
        if source == .letters {
            switch upper {
            case "A", "А": srcNum = 5
            case "B", "В": srcNum = 4
            case "C", "С", "D": srcNum = 3
            case "E", "F", "Е": srcNum = 2
            case "FF", "ЕЕ": srcNum = 1
            case "1", "2", "3", "4", "5":
                guard let v = Int(upper) else { return raw }
                srcNum = v
            default:
                return raw
            }
        } else {
            guard body.count <= 3, body.allSatisfy(\.isNumber),
                  let v = Int(body), v >= source.minValue && v <= source.maxValue else {
                return raw
            }
            srcNum = v
        }

        let targetNum = convertNumeric(srcNum, from: source)
        return label(for: targetNum) + suffix
    }

    /// Returns a copy of entries with values converted from `source` scale into this scale.
    func convertedEntries(_ entries: [GradeEntry], from source: GradeScale) -> [GradeEntry] {
        guard self != source else { return entries }
        return entries.map { entry in
            GradeEntry(
                id: entry.id,
                value: convertValue(entry.value, from: source),
                weight: entry.weight,
                dateISO: entry.dateISO,
                workKind: entry.workKind,
                comment: entry.comment,
                periodId: entry.periodId,
                periodName: entry.periodName,
                isManual: entry.isManual,
                isHypothetical: entry.isHypothetical
            )
        }
    }

    /// Short human-readable mapping preview, e.g. "5 → A · 4 → B · 3 → D · 2 → F · 1 → FF".
    func conversionPreview(from source: GradeScale) -> String {
        guard self != source else { return "" }
        let samples = [5, 4, 3, 2, 1].map { source.fromFivePoint($0) }
        return samples.map { v in
            let fromLbl = source.label(for: v)
            let toLbl = label(for: convertNumeric(v, from: source))
            return "\(fromLbl) → \(toLbl)"
        }.joined(separator: " · ")
    }

    /// Forecast final mark using 0.5 rounding (or 0.6 when strict mode is enabled).
    func forecast(average: Double, strictRounding: Bool) -> Int {
        guard average > 0 else { return 0 }
        let threshold = strictRounding ? 0.6 : 0.5
        let f: Int
        if isInverted {
            let ceilVal = Int(ceil(average - 1e-9))
            f = (Double(ceilVal) - average >= threshold - 1e-9) ? ceilVal - 1 : ceilVal
        } else {
            let floorVal = Int(floor(average + 1e-9))
            f = (average - Double(floorVal) >= threshold - 1e-9) ? floorVal + 1 : floorVal
        }
        let lo = (self == .five) ? 2 : minValue
        return max(lo, min(maxValue, f))
    }

    func atLeast(_ a: Int, _ b: Int) -> Bool {
        isInverted ? a <= b : a >= b
    }

    /// Quick calculator buttons ordered from best to worst.
    var steps: [Int] {
        switch self {
        case .ten: return [10, 9, 8, 7, 6, 5]
        case .twelve: return [12, 11, 10, 9, 8, 7]
        case .hundred: return [100, 90, 80, 70, 60]
        case .twenty: return [20, 18, 16, 14, 12, 10]
        case .sixInverted: return [1, 2, 3, 4]
        case .five, .letters: return [5, 4, 3, 2]
        }
    }

    /// Targets shown in "Сколько нужно до цели", omitting the guaranteed minimum forecast (e.g. "2" on a 5-point scale).
    var goalTargets: [Int] {
        let lo = (self == .five || self == .letters) ? 2 : minValue
        return steps.prefix(4).filter { isInverted ? $0 < maxValue : $0 > lo }
    }

    func formatAverage(_ average: Double) -> String {
        guard average > 0 else { return "—" }
        let fmt = self == .hundred ? "%.1f" : "%.2f"
        return String(format: fmt, average).replacingOccurrences(of: ".", with: ",")
    }

    func weightedAverage(of entries: [GradeEntry]) -> Double {
        var sum = 0.0
        var totalWeight = 0.0
        for entry in entries {
            for part in entry.splitValues {
                if let v = numericValue(of: part) {
                    let w = Double(max(1, entry.weight))
                    sum += Double(v) * w
                    totalWeight += w
                }
            }
        }
        return totalWeight > 0 ? sum / totalWeight : 0
    }

    /// Returns how many `value` marks with `weight` are needed to reach `target` forecast, or `nil` if > 40.
    func countNeeded(base: [GradeEntry], target: Int, value: Int, weight: Int, strictRounding: Bool) -> Int? {
        var sum = 0.0
        var totalWeight = 0.0
        var count = 0
        for entry in base {
            for part in entry.splitValues {
                if let v = numericValue(of: part) {
                    let w = Double(max(1, entry.weight))
                    sum += Double(v) * w
                    totalWeight += w
                    count += 1
                }
            }
        }
        let addW = Double(max(1, weight))
        let addV = Double(value)
        for n in 0...40 {
            if (count > 0 || n > 0) && totalWeight > 0 {
                let avg = sum / totalWeight
                if atLeast(forecast(average: avg, strictRounding: strictRounding), target) {
                    return n
                }
            }
            sum += addV * addW
            totalWeight += addW
        }
        return nil
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

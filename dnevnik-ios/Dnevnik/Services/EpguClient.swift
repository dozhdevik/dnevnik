import Foundation

/// Exact port of `Epgu.java` API & datamart client (including 3.1/3.2 bug fixes).
actor EpguClient {
    private var session: EpguSession
    private let onSessionUpdated: @Sendable (EpguSession) -> Void

    init(session: EpguSession, onSessionUpdated: @escaping @Sendable (EpguSession) -> Void) {
        self.session = session
        self.onSessionUpdated = onSessionUpdated
    }

    private func cookieHeader() -> String {
        "u=\(session.userId); sp_session=\(session.sessionId); acc_t=\(session.accessToken)"
    }

    private func raw(method: String, path: String, body: String? = nil) async throws -> EpguHTTPResponse {
        let resp = try await EpguAuth.http(
            method: method,
            urlString: EpguAuth.baseURL + path,
            body: body,
            contentType: "application/json",
            cookie: cookieHeader()
        )
        var changed = false
        if let sp = resp.cookies["sp_session"], !sp.isEmpty, sp != session.sessionId {
            session.sessionId = sp
            changed = true
        }
        if let acc = resp.cookies["acc_t"], !acc.isEmpty, acc != session.accessToken {
            session.accessToken = acc
            changed = true
        }
        if changed {
            onSessionUpdated(session)
        }
        return resp
    }

    private func rawAuthed(method: String, path: String, body: String? = nil) async throws -> EpguHTTPResponse {
        let first = try await raw(method: method, path: path, body: body)
        // 3.1 fix: refresh on 401, 403, 419, and 440
        if [401, 403, 419, 440].contains(first.statusCode) {
            var updatedSession = session
            if await EpguAuth.refreshSession(&updatedSession) {
                session = updatedSession
                onSessionUpdated(updatedSession)
                return try await raw(method: method, path: path, body: body)
            }
        }
        return first
    }

    private func callJSON(method: String, path: String, body: String? = nil) async throws -> Any {
        let resp = try await rawAuthed(method: method, path: path, body: body)
        guard (200..<300).contains(resp.statusCode) else {
            throw EpguError.httpError(resp.statusCode, resp.body)
        }
        guard let data = resp.body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            throw EpguError.badAnswer("Сервер вернул некорректный JSON")
        }
        return json
    }

    private func welcome(studentId: String, region: String) async {
        guard !region.isEmpty else { return }
        let payload: [String: Any] = [
            "student_id": studentId,
            "region": region,
            "student_type": "school",
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let body = String(data: data, encoding: .utf8) else { return }
        for _ in 0..<8 {
            if let resp = try? await raw(method: "POST", path: "api/myschool/v1/datamart/welcome", body: body) {
                if resp.statusCode == 202 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
            }
            break
        }
    }

    private func datamart(studentId: String, requests: [(type: String, interval: String)]) async throws -> [String: [[String: Any]]] {
        guard !studentId.isEmpty else { throw EpguError.missingStudentId }

        var buckets: [String: [String: [String: Any]]] = [:]
        var bucketOrder: [String: [String]] = [:]
        var totalEntries = 0
        var errorEntries = 0

        let chunkSize = 25
        var idx = 0
        while idx < requests.count {
            let end = min(requests.count, idx + chunkSize)
            let batch = requests[idx..<end]
            let bodyArray: [[String: Any]] = batch.map { item in
                [
                    "obj_type": item.type,
                    "student_id": studentId,
                    "interval_id": item.interval,
                    "hash": NSNull(),
                ]
            }
            let bodyData = try JSONSerialization.data(withJSONObject: bodyArray)
            let bodyStr = String(data: bodyData, encoding: .utf8) ?? "[]"

            var response: EpguHTTPResponse?
            for attempt in 0..<12 {
                let r = try await rawAuthed(method: "POST", path: "api/myschool/v1/datamart", body: bodyStr)
                response = r
                if r.statusCode == 202 {
                    let delay = UInt64(min(2_500_000_000, 900_000_000 + attempt * 200_000_000))
                    try? await Task.sleep(nanoseconds: delay)
                    continue
                }
                break
            }

            guard let resp = response else {
                throw EpguError.badAnswer("Пустой ответ от витрины «Моей школы»")
            }
            if resp.statusCode == 202 {
                throw EpguError.badAnswer("«Моя школа» долго готовит данные (HTTP 202) — обнови через минуту")
            }
            guard (200..<300).contains(resp.statusCode) else {
                throw EpguError.httpError(resp.statusCode, resp.body)
            }

            let parsed = (try? JSONSerialization.jsonObject(with: Data(resp.body.utf8)))
            let list = Self.extractArray(from: parsed, keys: ["data"])
            for (entryIndex, entry) in list.enumerated() {
                totalEntries += 1
                let objType = Self.str(entry, "obj_type")
                let status = Self.str(entry, "data_status")
                if status.lowercased() == "error" {
                    errorEntries += 1
                    EpguLog.shared.appendNote("datamart error for \(objType)")
                    continue // 3.1 fix: don't abort whole sync on partial region errors
                }
                let items = (entry["data"] as? [[String: Any]]) ?? []
                if buckets[objType] == nil {
                    buckets[objType] = [:]
                    bucketOrder[objType] = []
                }
                for (itemIndex, item) in items.enumerated() {
                    let key = Self.dedupeKey(
                        objType: objType,
                        item: item,
                        fallback: "#\(buckets[objType]?.count ?? 0)_\(entryIndex)_\(itemIndex)"
                    )
                    let action = Self.str(item, "obj_action").lowercased()
                    if action == "delete" {
                        buckets[objType]?.removeValue(forKey: key)
                    } else {
                        if buckets[objType]?[key] == nil {
                            bucketOrder[objType]?.append(key)
                        }
                        buckets[objType]?[key] = item
                    }
                }
            }
            idx = end
        }

        if totalEntries > 0 && errorEntries == totalEntries && buckets.values.allSatisfy(\.isEmpty) {
            throw EpguError.badAnswer("«Моя школа» ответила data_status=error на все запросы — данные региона ещё не готовы или школа не подключена")
        }

        var result: [String: [[String: Any]]] = [:]
        for (objType, map) in buckets {
            let order = bucketOrder[objType] ?? Array(map.keys)
            result[objType] = order.compactMap { map[$0] }
        }
        return result
    }

    private static func dedupeKey(objType: String, item: [String: Any], fallback: String) -> String {
        let lower = objType.lowercased()
        let isMarks = lower.contains("mark")
        // 3.1 fix: marks without marks_id must NOT collapse by object_id (keeps 3/2 marks separate)
        let mid = str(item, "marks_id")
        if !mid.isEmpty { return mid }
        if !isMarks {
            let oid = str(item, "object_id")
            if !oid.isEmpty { return oid }
        }
        if lower.contains("lessons") {
            let lid = str(item, "lesson_id")
            if !lid.isEmpty { return lid }
        }
        let hwid = str(item, "homeworks_id")
        if !hwid.isEmpty { return hwid }
        return fallback
    }

    // MARK: - Public Sync Methods

    func fetchProfile() async throws -> SchoolProfile {
        var found: [String: Any]?
        var foundRole = "STUDENT"
        for role in ["STUDENT", "PARENT"] {
            do {
                let json = try await callJSON(method: "GET", path: "api/myschool/v2/auth/student?role=\(role)")
                let students = Self.extractArray(from: json, keys: ["students"])
                if let first = students.first {
                    found = first
                    foundRole = role
                    break
                }
            } catch EpguError.httpError(let code, _) where code == 401 || code == 403 {
                continue
            }
        }
        guard let student = found else {
            throw EpguError.badAnswer("На Госуслугах не найден профиль ученика (role=STUDENT/PARENT). Проверь, что школа подключена к «Моей школе»")
        }

        let studentId = Self.str(student, "student_id")
        guard !studentId.isEmpty else {
            throw EpguError.missingStudentId
        }

        // Request permission_mark if missing
        let hasPerm = (student["permission_mark"] as? Bool) ?? true
        if !hasPerm {
            let prnBody = String(data: (try? JSONSerialization.data(withJSONObject: [
                "student_id": studentId,
                "prn_mark": true,
            ])) ?? Data(), encoding: .utf8)
            _ = try? await callJSON(method: "POST", path: "api/myschool/v1/auth/prn", body: prnBody)
        }

        let regionCode = Self.str(student, "student_region")
        if !regionCode.isEmpty {
            await welcome(studentId: studentId, region: regionCode)
        }

        let firstName = Self.str(student, "student_first_name")
        let lastName = Self.str(student, "student_last_name")
        let fullName = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)

        var schoolYear = DateUtils.schoolYearStart()
        if let yrObj = (try? await callJSON(method: "GET", path: "api/myschool/v1/current_year")) as? [String: Any],
           let yr = (yrObj["current_year"] as? Int) ?? (yrObj["current_year"] as? String).flatMap(Int.init),
           yr >= 2000 {
            schoolYear = yr
        }

        var className = ""
        var periods: [ServerPeriod] = []
        if let classesData = try? await datamart(studentId: studentId, requests: [("student_classes", String(schoolYear))]),
           let firstClass = classesData["student_classes"]?.first {
            let num = Self.str(firstClass, "class_num")
            let letter = Self.str(firstClass, "class_letter")
            let combined = "\(num)\(letter)".trimmingCharacters(in: .whitespaces)
            if !combined.isEmpty {
                className = "\(combined) класс"
            }
            if let rawPeriods = firstClass["periods"] as? [[String: Any]] {
                for p in rawPeriods {
                    let pid = Self.str(p, "period_id").isEmpty ? Self.str(p, "id") : Self.str(p, "period_id")
                    let pStart = String(Self.str(p, "period_start_date").prefix(10))
                    let pEnd = String(Self.str(p, "period_end_date").prefix(10))
                    let numStr = Self.str(p, "period_num")
                    let rawType = [
                        Self.str(p, "period_type_code"),
                        Self.str(p, "period_type_descrioption"),
                        Self.str(p, "period_type_description"),
                        Self.str(p, "period_type_value"),
                    ].first { !$0.isEmpty } ?? ""
                    let lower = rawType.lowercased()
                    let title: String
                    if lower.contains("trimester") || lower.contains("триместр") {
                        title = numStr.isEmpty ? "Триместр" : "\(numStr) триместр"
                    } else if lower.contains("quarter") || lower.contains("четв") {
                        title = numStr.isEmpty ? "Четверть" : "\(numStr) четверть"
                    } else if lower.contains("half") || lower.contains("semester") || lower.contains("полуг") || lower.contains("семестр") {
                        title = numStr.isEmpty ? "Полугодие" : "\(numStr) полугодие"
                    } else if lower.contains("modul") || lower.contains("модул") {
                        title = numStr.isEmpty ? "Модуль" : "\(numStr) модуль"
                    } else if !rawType.isEmpty {
                        title = numStr.isEmpty ? rawType : "\(numStr) \(rawType.lowercased())"
                    } else {
                        title = !numStr.isEmpty ? "\(numStr) период" : "Период"
                    }
                    if !pid.isEmpty {
                        periods.append(ServerPeriod(id: pid, title: title, startISO: pStart, endISO: pEnd))
                    }
                }
            }
        }

        return SchoolProfile(
            studentId: studentId,
            fullName: fullName.isEmpty ? "Ученик" : fullName,
            className: className,
            role: foundRole,
            regionCode: regionCode,
            schoolYear: schoolYear,
            periods: periods
        )
    }

    func fetchSchedule(profile: SchoolProfile, from: Date, to: Date) async throws -> [LessonItem] {
        let weeks = DateUtils.epguWeekCodes(from: from, to: to)
        var reqs: [(String, String)] = []
        for w in weeks {
            reqs.append(("student_lessons", w))
            reqs.append(("student_homeworks_materials", w))
            reqs.append(("student_marks", w))
        }
        let data = try await datamart(studentId: profile.studentId, requests: reqs)
        return Self.parseSchedule(data: data, studentId: profile.studentId, from: from, to: to)
    }

    func fetchHomework(profile: SchoolProfile, from: Date, to: Date) async throws -> [HomeworkItem] {
        // 3.1 fix: expand window -30...+60 days around requested range
        let winFrom = DateUtils.addingDays(-30, to: from)
        let winTo = DateUtils.addingDays(60, to: to)
        let weeks = DateUtils.epguWeekCodes(from: winFrom, to: winTo)
        let reqs = weeks.map { ("student_homeworks_materials", $0) }
        let data = try await datamart(studentId: profile.studentId, requests: reqs)
        let raw = data["student_homeworks_materials"] ?? []
        var items: [HomeworkItem] = []
        for obj in raw {
            let item = Self.parseHomework(obj)
            if let due = item.dueDate {
                if due < winFrom || due > winTo { continue }
            }
            if !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !item.attachments.isEmpty {
                items.append(item)
            }
        }
        items.sort { ($0.dueDateISO, $0.subject) < ($1.dueDateISO, $1.subject) }
        return items
    }

    func fetchMarks(profile: SchoolProfile) async throws -> [SubjectGrades] {
        let start = DateUtils.makeDate(year: profile.schoolYear, month: 9, day: 1)
        let today = DateUtils.startOfDay(Date())
        let end = max(start, today)
        let weeks = DateUtils.epguWeekCodes(from: start, to: end)
        var reqs = weeks.map { ("student_marks", $0) }
        reqs.append(("student_pmarks", String(profile.schoolYear)))
        reqs.append(("student_ymarks", String(profile.schoolYear)))
        let data = try await datamart(studentId: profile.studentId, requests: reqs)
        return Self.parseMarks(data: data, profile: profile)
    }

    // MARK: - Parsers

    private static func parseSchedule(data: [String: [[String: Any]]], studentId: String, from: Date, to: Date) -> [LessonItem] {
        // Map homework by ready_lesson_id
        var hwByLesson: [String: (text: String, id: String?, attachments: [AttachmentItem])] = [:]
        for hw in data["student_homeworks_materials"] ?? [] {
            let lid = str(hw, "ready_lesson_id")
            guard !lid.isEmpty else { continue }
            let text = str(hw, "description").trimmingCharacters(in: .whitespacesAndNewlines)
            let hid = str(hw, "homeworks_id")
            let atts = parseAttachments(hw)
            if let existing = hwByLesson[lid] {
                let mergedText = [existing.text, text].filter { !$0.isEmpty }.joined(separator: "\n")
                hwByLesson[lid] = (mergedText, existing.id ?? (hid.isEmpty ? nil : hid), existing.attachments + atts)
            } else {
                hwByLesson[lid] = (text, hid.isEmpty ? nil : hid, atts)
            }
        }

        // Map marks by lesson_id
        var marksByLesson: [String: [LessonMark]] = [:]
        for m in data["student_marks"] ?? [] {
            let lid = str(m, "lesson_id")
            guard !lid.isEmpty else { continue }
            let val = markValue(m, studentId: studentId)
            guard !val.isEmpty else { continue }
            let lm = LessonMark(
                id: str(m, "marks_id").isEmpty ? UUID().uuidString : str(m, "marks_id"),
                value: val,
                weight: parseWeight(str(m, "weight")),
                comment: str(m, "comment"),
                workKind: str(m, "work_kind").isEmpty ? str(m, "work_name") : str(m, "work_kind")
            )
            marksByLesson[lid, default: []].append(lm)
        }

        var lessons: [LessonItem] = []
        for l in data["student_lessons"] ?? [] {
            let startRaw = str(l, "start_datetime")
            let endRaw = str(l, "end_datetime")
            guard let date = DateUtils.parseDate(startRaw) else { continue }
            if date < DateUtils.startOfDay(from) || date > DateUtils.startOfDay(to) { continue }
            let lid = str(l, "lesson_id").isEmpty ? UUID().uuidString : str(l, "lesson_id")
            let subj = str(l, "subject_name").isEmpty ? "Урок" : str(l, "subject_name")
            let isDistant = (l["is_distant"] as? Bool) ?? false
            let roomRaw = str(l, "room")
            let room = isDistant ? (roomRaw.isEmpty ? "дистанционно" : "\(roomRaw) · дистанционно") : roomRaw
            let teacher = [str(l, "lastname"), str(l, "firstname"), str(l, "patronymic")]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let cancelled = (l["cancelled"] as? Bool) ?? false
            let replaced = (l["replaced"] as? Bool) ?? false
            let hw = hwByLesson[lid]
            lessons.append(LessonItem(
                id: lid,
                dateISO: DateUtils.isoString(date),
                startTime: DateUtils.parseTime(startRaw),
                endTime: DateUtils.parseTime(endRaw),
                subject: subj,
                room: room,
                teacher: teacher,
                isDistant: isDistant,
                isCancelled: cancelled,
                isReplaced: replaced,
                homeworkText: hw?.text ?? "",
                homeworkId: hw?.id,
                attachments: hw?.attachments ?? [],
                marks: marksByLesson[lid] ?? [],
                number: 0
            ))
        }

        // Sort & number per day
        lessons.sort { ($0.dateISO, $0.startTime, $0.subject) < ($1.dateISO, $1.startTime, $1.subject) }
        var dayCounts: [String: Int] = [:]
        for i in lessons.indices {
            let d = lessons[i].dateISO
            let next = (dayCounts[d] ?? 0) + 1
            dayCounts[d] = next
            lessons[i].number = next
        }
        return lessons
    }

    private static func parseHomework(_ hw: [String: Any]) -> HomeworkItem {
        let subject = str(hw, "subject_name").isEmpty ? "Предмет" : str(hw, "subject_name")
        let text = str(hw, "description").trimmingCharacters(in: .whitespacesAndNewlines)
        let due = String(str(hw, "plan_ready_date").prefix(10))
        let assigned = String(str(hw, "create_datetime").prefix(10))
        let rawId = str(hw, "homeworks_id")
        let lessonId = str(hw, "ready_lesson_id")
        let stableId = rawId.isEmpty ? "epgu_\(lessonId)_\(due)_\(subject)_\(text.hashValue)" : "epgu_\(rawId)"
        return HomeworkItem(
            id: stableId,
            subject: subject,
            text: text,
            dueDateISO: due,
            assignedDateISO: assigned,
            isDone: false,
            isDeleted: false,
            isManual: false,
            lessonId: lessonId,
            attachments: parseAttachments(hw)
        )
    }

    private static func parseAttachments(_ hw: [String: Any]) -> [AttachmentItem] {
        var out: [AttachmentItem] = []
        if let materials = hw["materials"] as? [[String: Any]] {
            for m in materials {
                let link = str(m, "link")
                guard !link.isEmpty else { continue }
                let title = str(m, "name").isEmpty ? "Файл" : str(m, "name")
                out.append(AttachmentItem(title: title, url: link))
            }
        }
        if let extra = hw["additional_content"] as? [[String: Any]] {
            for m in extra {
                let url = str(m, "material_url")
                guard !url.isEmpty else { continue }
                let title = str(m, "material_name").isEmpty ? "Материал" : str(m, "material_name")
                out.append(AttachmentItem(title: title, url: url))
            }
        }
        return out
    }

    private static func parseMarks(data: [String: [[String: Any]]], profile: SchoolProfile) -> [SubjectGrades] {
        var periodNames: [String: String] = [:]
        for p in profile.periods {
            periodNames[p.id] = p.title
        }
        var bySubject: [String: SubjectGrades] = [:]

        func ensureSubject(_ name: String) -> String {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.isEmpty ? "Предмет" : trimmed
            let mapKey = key.lowercased()
            if bySubject[mapKey] == nil {
                bySubject[mapKey] = SubjectGrades(name: key, marks: [], periodMark: "", yearMark: "", serverAverage: "")
            }
            return mapKey
        }

        for (index, m) in (data["student_marks"] ?? []).enumerated() {
            let subj = str(m, "subject_name")
            let val = markValue(m, studentId: profile.studentId)
            guard !subj.isEmpty, !val.isEmpty else { continue }
            let key = ensureSubject(subj)
            let pid = str(m, "period_id")
            let mid = str(m, "marks_id")
            let entry = GradeEntry(
                id: mid.isEmpty ? "mk_\(index)_\(str(m, "mark_date"))_\(val)" : "mk_\(mid)",
                value: val,
                weight: parseWeight(str(m, "weight")),
                dateISO: String(str(m, "mark_date").prefix(10)),
                workKind: str(m, "work_kind").isEmpty ? str(m, "work_name") : str(m, "work_kind"),
                comment: str(m, "comment"),
                periodId: pid,
                periodName: periodNames[pid] ?? "",
                isManual: false
            )
            bySubject[key]?.marks.append(entry)
        }

        // Build lookup for period titles & dates from profile
        var periodOrder: [String: Int] = [:]
        let sortedPeriods = profile.periods.sorted { $0.startISO < $1.startISO }
        for (i, sp) in sortedPeriods.enumerated() {
            periodOrder[sp.id] = i + 1
        }

        let pmarksWrappers = data["student_pmarks"] ?? []
        let ymarksRows = data["student_ymarks"] ?? []
        var pmarksParsedCount = 0
        var firstPeriodObjKeys = "none"
        var firstInnerMarkKeys = "none"

        // In Госуслуги «Моя школа», `student_pmarks` wraps `periods: [...]` (and each period wraps `marks` or is itself a mark entry!).
        // Also support `pmWrapper["marks"]` and flat objects for regional compatibility.
        for (wIdx, pmWrapper) in pmarksWrappers.enumerated() {
            let wrapperPid = str(pmWrapper, "period_id")
            let wrapperNum = Int(str(pmWrapper, "period_num"))
            let wrapperDesc = [
                str(pmWrapper, "period_type_description"),
                str(pmWrapper, "period_type_descrioption"),
                str(pmWrapper, "period_type_code"),
                str(pmWrapper, "period_type_value"),
            ].filter { !$0.isEmpty }.joined(separator: " ")

            let periodContainers: [[String: Any]]
            if let periodsArr = pmWrapper["periods"] as? [[String: Any]], !periodsArr.isEmpty {
                periodContainers = periodsArr
                if firstPeriodObjKeys == "none", let f = periodsArr.first {
                    firstPeriodObjKeys = f.keys.sorted().joined(separator: ",")
                }
            } else {
                periodContainers = [pmWrapper]
            }

            for (pIdx, container) in periodContainers.enumerated() {
                let containerPid = str(container, "period_id").isEmpty ? wrapperPid : str(container, "period_id")
                let containerNum = Int(str(container, "period_num")) ?? wrapperNum
                let containerDesc = [
                    str(container, "period_type_description"),
                    str(container, "period_type_descrioption"),
                    str(container, "period_type_code"),
                    str(container, "period_type_value"),
                    str(container, "name"),
                    str(container, "title"),
                    wrapperDesc,
                ].filter { !$0.isEmpty }.joined(separator: " ")

                let innerMarks: [[String: Any]]
                if let mArr = container["marks"] as? [[String: Any]] {
                    innerMarks = mArr
                    if firstInnerMarkKeys == "none", let f = mArr.first {
                        firstInnerMarkKeys = f.keys.sorted().joined(separator: ",")
                    }
                } else if let sArr = container["subjects"] as? [[String: Any]] {
                    innerMarks = sArr
                    if firstInnerMarkKeys == "none", let f = sArr.first {
                        firstInnerMarkKeys = f.keys.sorted().joined(separator: ",")
                    }
                } else {
                    innerMarks = [container]
                }

                for (idx, pm) in innerMarks.enumerated() {
                    let subj = !str(pm, "subject_name").isEmpty ? str(pm, "subject_name") : str(pm, "subject")
                    let fact = [
                        str(pm, "fact"),
                        markValue(pm, studentId: profile.studentId),
                        str(pm, "final_fact"),
                        str(pm, "period_mark"),
                        str(pm, "value"),
                    ].first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
                    guard !subj.isEmpty, !fact.isEmpty else { continue }
                    let key = ensureSubject(subj)
                    bySubject[key]?.periodMark = fact

                    let pid = str(pm, "period_id").isEmpty ? containerPid : str(pm, "period_id")
                    let pTitle = periodNames[pid] ?? ""
                    let desc = [
                        str(pm, "period_type_description"),
                        str(pm, "period_type_descrioption"),
                        str(pm, "period_type_code"),
                        str(pm, "period_type_value"),
                        str(pm, "work_kind"),
                        str(pm, "work_name"),
                        pTitle,
                        containerDesc,
                    ].filter { !$0.isEmpty }.joined(separator: " ")
                    let lower = desc.lowercased()
                    let numFromField = Int(str(pm, "period_num")) ?? containerNum
                    let numFromText = Self.firstNumber(in: lower)
                    let num = numFromField ?? numFromText ?? periodOrder[pid]

                    let kind: FinalMarkKind
                    let prettyTitle: String
                    if lower.contains("огэ") || lower.contains("oge") {
                        kind = .oge
                        prettyTitle = pTitle.isEmpty ? "ОГЭ" : pTitle
                    } else if lower.contains("егэ") || lower.contains("ege") {
                        kind = .ege
                        prettyTitle = pTitle.isEmpty ? "ЕГЭ" : pTitle
                    } else if lower.contains("полугод") || lower.contains("семестр") || lower.contains("half") || lower.contains("semester") {
                        kind = .half
                        prettyTitle = num.map { "\($0) полугодие" } ?? (pTitle.isEmpty ? "Полугодие" : pTitle)
                    } else if lower.contains("триместр") || lower.contains("trimester") {
                        kind = .trimester
                        prettyTitle = num.map { "\($0) триместр" } ?? (pTitle.isEmpty ? "Триместр" : pTitle)
                    } else if lower.contains("модул") || lower.contains("module") {
                        kind = .module
                        prettyTitle = num.map { "\($0) модуль" } ?? (pTitle.isEmpty ? "Модуль" : pTitle)
                    } else if lower.contains("четв") || lower.contains("quarter") {
                        kind = .quarter
                        prettyTitle = num.map { "\($0) четверть" } ?? (pTitle.isEmpty ? "Четверть" : pTitle)
                    } else if lower.contains("год") || lower.contains("year") {
                        kind = .year
                        prettyTitle = "Годовая оценка"
                    } else if lower.contains("экзам") || lower.contains("exam") || lower.contains("итог") || lower.contains("аттест") {
                        kind = .extra
                        prettyTitle = !pTitle.isEmpty ? pTitle : (!str(pm, "work_name").isEmpty ? str(pm, "work_name") : "Доп. оценка")
                    } else if let n = num {
                        kind = .quarter
                        prettyTitle = !pTitle.isEmpty ? pTitle : "\(n) период"
                    } else {
                        kind = .extra
                        prettyTitle = !pTitle.isEmpty ? pTitle : "Итоговая"
                    }

                    let entryId = "pm_\(key)_\(pid)_\(wIdx)_\(pIdx)_\(idx)_\(fact)"
                    let entry = FinalMarkEntry(
                        id: entryId,
                        value: fact,
                        kind: kind,
                        number: num,
                        periodId: pid,
                        title: prettyTitle,
                        comment: str(pm, "comment"),
                        dateISO: String(str(pm, "mark_date").prefix(10))
                    )
                    bySubject[key]?.finalMarks.append(entry)
                    pmarksParsedCount += 1
                }
            }
        }

        let wrapperKeys = pmarksWrappers.first.map { $0.keys.sorted().joined(separator: ",") } ?? "none"
        let ymarkKeys = ymarksRows.first.map { $0.keys.sorted().joined(separator: ",") } ?? "none"
        EpguLog.shared.appendNote(
            "parseMarks: marks=\((data["student_marks"] ?? []).count), pmarks_wrappers=\(pmarksWrappers.count), pmarks_parsed=\(pmarksParsedCount), ymarks=\(ymarksRows.count), periods=\(profile.periods.count), wrapper_keys=[\(wrapperKeys)], period_keys=[\(firstPeriodObjKeys)], inner_keys=[\(firstInnerMarkKeys)], ymark_keys=[\(ymarkKeys)]"
        )

        for (idx, ym) in ymarksRows.enumerated() {
            let subj = str(ym, "subject_name")
            let finalFact = str(ym, "final_fact")
            let fallbackFact = str(ym, "fact")
            let examFact = str(ym, "exam")
            let yearFact = str(ym, "year_fact")
            guard !subj.isEmpty else { continue }
            let key = ensureSubject(subj)

            let resolvedYear = !finalFact.isEmpty ? finalFact : (!fallbackFact.isEmpty ? fallbackFact : yearFact)
            if !resolvedYear.isEmpty {
                bySubject[key]?.yearMark = resolvedYear
                bySubject[key]?.finalMarks.append(FinalMarkEntry(
                    id: "ym_\(key)_\(idx)_year",
                    value: resolvedYear,
                    kind: .year,
                    number: nil,
                    periodId: "year",
                    title: "Годовая оценка",
                    comment: str(ym, "comment"),
                    dateISO: String(str(ym, "mark_date").prefix(10))
                ))
            }

            if !examFact.isEmpty {
                let examLabel = [str(ym, "exam_type"), str(ym, "work_name"), str(ym, "comment")].joined(separator: " ").lowercased()
                let kind: FinalMarkKind = examLabel.contains("егэ") || examLabel.contains("ege")
                    ? .ege
                    : (examLabel.contains("огэ") || examLabel.contains("oge") ? .oge : .extra)
                let title = kind == .ege ? "ЕГЭ" : (kind == .oge ? "ОГЭ" : "Экзамен")
                bySubject[key]?.finalMarks.append(FinalMarkEntry(
                    id: "ym_\(key)_\(idx)_exam",
                    value: examFact,
                    kind: kind,
                    number: nil,
                    periodId: "exam_\(idx)",
                    title: title,
                    comment: str(ym, "comment"),
                    dateISO: String(str(ym, "mark_date").prefix(10))
                ))
            }
        }

        return bySubject.values.map { sg in
            var copy = sg
            copy.marks.sort { $0.dateISO < $1.dateISO }
            return copy
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func markValue(_ obj: [String: Any], studentId: String) -> String {
        let v1 = str(obj, "mark_value1").trimmingCharacters(in: .whitespacesAndNewlines)
        if !v1.isEmpty { return v1 }
        if let tests = obj["students_test"] as? [[String: Any]] {
            for t in tests where str(t, "student_id") == studentId {
                let tv = str(t, "mark_value1").trimmingCharacters(in: .whitespacesAndNewlines)
                if !tv.isEmpty { return tv }
            }
        }
        let v2 = str(obj, "mark_value2").trimmingCharacters(in: .whitespacesAndNewlines)
        return v2
    }

    private static func firstNumber(in text: String) -> Int? {
        var digits = ""
        for ch in text {
            if ch.isNumber {
                digits.append(ch)
            } else if !digits.isEmpty {
                break
            }
        }
        return Int(digits)
    }

    private static func parseWeight(_ raw: String) -> Int {
        let normalized = raw.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let d = Double(normalized), d > 0 else { return 1 }
        return max(1, Int(d.rounded()))
    }

    private static func extractArray(from root: Any?, keys: [String]) -> [[String: Any]] {
        if let arr = root as? [[String: Any]] { return arr }
        if let dict = root as? [String: Any] {
            for k in keys {
                if let arr = dict[k] as? [[String: Any]] { return arr }
            }
            if let nested = dict["payload"] {
                return extractArray(from: nested, keys: keys)
            }
        }
        return []
    }

    private static func str(_ obj: [String: Any], _ key: String) -> String {
        guard let val = obj[key] else { return "" }
        if let s = val as? String { return s }
        if let n = val as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                return n.boolValue ? "true" : "false"
            }
            return n.stringValue
        }
        return ""
    }
}

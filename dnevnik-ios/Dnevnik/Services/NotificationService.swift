import Foundation
import UserNotifications

enum NotificationService {
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func scheduleHomeworkReminder(enabled: Bool, hour: Int, minute: Int, homework: [HomeworkItem]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily_hw_reminder"])
        guard enabled else { return }

        let tomorrow = DateUtils.addingDays(1, to: Date())
        let pendingCount = homework.filter { item in
            !item.isDeleted && !item.isDone && (item.dueDate.map { DateUtils.isSameDay($0, tomorrow) } ?? false)
        }.count

        let content = UNMutableNotificationContent()
        content.title = "Дневник · Напоминание о ДЗ"
        content.body = pendingCount > 0
            ? "На завтра осталось \(pendingCount) \(DateUtils.plural(pendingCount, "задание", "задания", "заданий"))."
            : "Проверь расписание и домашние задания на завтра."
        content.sound = .default

        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let req = UNNotificationRequest(identifier: "daily_hw_reminder", content: content, trigger: trigger)
        center.add(req)
    }
}

import SwiftUI
import IkeruCore

/// Settings > Learning: reminders, reading aids, audio and the memory goal.
struct SettingsLearningView: View {

    @Environment(\.profileViewModel) private var profileViewModel
    @Environment(\.displayMode) private var displayMode
    @Environment(\.locale) private var locale

    @AppStorage("ikeru.reviewReminder.enabled") private var reviewReminderEnabled = false
    @AppStorage("ikeru.reviewReminder.hour") private var reviewReminderHour = 9
    @AppStorage("ikeru.weeklyCheckIn.enabled") private var weeklyCheckInEnabled = false
    @AppStorage("ikeru.weeklyCheckIn.day") private var weeklyCheckInDay = 1
    @AppStorage("ikeru.weeklyCheckIn.hour") private var weeklyCheckInHour = 10
    @AppStorage(DailyTermSettings.enabledKey) private var dailyTermEnabled = false
    @AppStorage(DailyTermSettings.hourKey) private var dailyTermHour = DailyTermSettings.defaultHour
    @AppStorage(DailyTermSettings.minuteKey) private var dailyTermMinute = DailyTermSettings.defaultMinute
    @AppStorage("ikeru.furigana.enabled") private var furiganaEnabled = true
    @AppStorage("ikeru.furigana.userTouched") private var furiganaUserTouched = false
    @AppStorage("ikeru.audio.autoplay") private var isAudioAutoplayEnabled = true

    private static let retentionOptions: [Double] = [0.80, 0.85, 0.90, 0.95]

    var body: some View {
        SettingsPage(title: "Settings.Learning.Title") {
            remindersGroup
            readingGroup
            memoryGroup
        }
    }

    // MARK: Reminders

    private var remindersGroup: some View {
        SettingsGroup(title: "Settings.Learning.Reminders", japanese: "通知") {
            SettingsToggleRow(
                title: "Settings.Reminder.Review", japanese: "復習",
                isOn: $reviewReminderEnabled,
                onChange: { updateReviewReminder(enabled: $0) }
            ) {
                SettingsMenuLine(title: "Settings.Hour", value: hourText(reviewReminderHour)) {
                    hourButtons(selected: $reviewReminderHour) { hour in
                        Task { await NotificationManager.shared.scheduleReviewReminder(hour: hour) }
                    }
                }
            }
            SettingsToggleRow(
                title: "Settings.Reminder.Weekly", japanese: "週次振り返り",
                isOn: $weeklyCheckInEnabled,
                onChange: { updateWeeklyCheckIn(enabled: $0) }
            ) {
                SettingsMenuLine(title: "Settings.Day", value: weekdayName(weeklyCheckInDay, short: false)) {
                    ForEach(1...7, id: \.self) { day in
                        Button(weekdayName(day, short: false)) {
                            weeklyCheckInDay = day
                            Task {
                                await NotificationManager.shared.scheduleWeeklyCheckIn(
                                    weekday: day, hour: weeklyCheckInHour
                                )
                            }
                        }
                    }
                }
                SettingsMenuLine(title: "Settings.Hour", value: hourText(weeklyCheckInHour)) {
                    hourButtons(selected: $weeklyCheckInHour) { hour in
                        Task {
                            await NotificationManager.shared.scheduleWeeklyCheckIn(
                                weekday: weeklyCheckInDay, hour: hour
                            )
                        }
                    }
                }
            }
            SettingsToggleRow(
                title: "Term of the day", japanese: "今日の言葉",
                isOn: $dailyTermEnabled,
                onChange: { updateDailyTermReminder(enabled: $0) }
            ) {
                SettingsActionRow(
                    title: "Settings.Hour",
                    value: String(format: "%02d:%02d", dailyTermHour, dailyTermMinute)
                )
            }
        }
    }

    // MARK: Reading and audio

    private var effectiveFuriganaEnabled: Bool {
        ReadingAidResolver(
            mode: displayMode, userTouched: furiganaUserTouched, storedValue: furiganaEnabled
        ).effective
    }

    /// Settings must show what the learner actually sees, which is not the
    /// stored value until they have touched the switch.
    private var furiganaBinding: Binding<Bool> {
        Binding(
            get: { effectiveFuriganaEnabled },
            set: { furiganaEnabled = $0; furiganaUserTouched = true }
        )
    }

    private var readingGroup: some View {
        SettingsGroup(
            title: "Settings.Learning.Reading", japanese: "読み",
            footer: furiganaUserTouched ? "Settings.Furigana.Note" : "Settings.Furigana.NoteAuto"
        ) {
            SettingsToggleRow(title: "Furigana", japanese: "振り仮名", isOn: furiganaBinding)
            SettingsToggleRow(title: "Audio autoplay", japanese: "自動再生", isOn: $isAudioAutoplayEnabled)
        }
    }

    // MARK: Memory goal

    private var desiredRetention: Double {
        profileViewModel?.currentProfile?.settings.desiredRetention ?? 0.9
    }

    private func percentText(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    private var memoryGroup: some View {
        SettingsGroup(title: "Settings.Learning.Memory", japanese: "定着率", footer: "Settings.Retention.Note") {
            SettingsMenuLine(title: "Settings.Retention.Title", value: percentText(desiredRetention), isSubordinate: false) {
                ForEach(Self.retentionOptions, id: \.self) { option in
                    Button(percentText(option)) { profileViewModel?.updateDesiredRetention(option) }
                }
            }
        }
    }

    // MARK: Helpers

    private func hourText(_ hour: Int) -> String { String(format: "%02d:00", hour) }

    @ViewBuilder
    private func hourButtons(selected: Binding<Int>, onChange: @escaping (Int) -> Void) -> some View {
        ForEach(0..<24, id: \.self) { hour in
            Button(hourText(hour)) {
                selected.wrappedValue = hour
                onChange(hour)
            }
        }
    }

    private func weekdayName(_ weekday: Int, short: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        let symbols = (short ? formatter.shortWeekdaySymbols : formatter.weekdaySymbols) ?? []
        guard !symbols.isEmpty else { return "" }
        return symbols[max(1, min(7, weekday)) - 1].capitalized
    }

    // MARK: Notification scheduling

    private func updateReviewReminder(enabled: Bool) {
        guard enabled else { NotificationManager.shared.cancelReviewReminders(); return }
        Task {
            if await NotificationManager.shared.requestAuthorization() {
                await NotificationManager.shared.scheduleReviewReminder(hour: reviewReminderHour)
            } else {
                reviewReminderEnabled = false
            }
        }
    }

    private func updateWeeklyCheckIn(enabled: Bool) {
        guard enabled else { NotificationManager.shared.cancelWeeklyCheckIn(); return }
        Task {
            if await NotificationManager.shared.requestAuthorization() {
                await NotificationManager.shared.scheduleWeeklyCheckIn(
                    weekday: weeklyCheckInDay, hour: weeklyCheckInHour
                )
            } else {
                weeklyCheckInEnabled = false
            }
        }
    }

    private func updateDailyTermReminder(enabled: Bool) {
        guard enabled else { NotificationManager.shared.cancelDailyTermReminder(); return }
        Task {
            if await NotificationManager.shared.requestAuthorization() {
                await NotificationManager.shared.scheduleDailyTermReminder(
                    hour: dailyTermHour, minute: dailyTermMinute
                )
            } else {
                dailyTermEnabled = false
            }
        }
    }
}

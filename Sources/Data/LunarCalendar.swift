import Foundation

struct AnniversaryCountdown {
    let daysUntil: Int
    let passedDays: Int
    let badgeText: String
    let dateLabel: String
    let nextSolarDate: Date
    let nextSolarLabel: String
}

enum LunarCalendarHelper {
    static let monthNames = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    static let dayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    static func formatLunarLabel(month: Int, day: Int, isLeap: Bool) -> String {
        let mIdx = min(max(month - 1, 0), 11)
        let dIdx = min(max(day - 1, 0), 29)
        return "农历\(isLeap ? "闰" : "")\(monthNames[mIdx])\(dayNames[dIdx])"
    }

    /// Returns the Gregorian-equivalent lunar year number for a given Gregorian date
    /// (e.g. on 2027-01-02 it returns 2026 because Chinese New Year 2027 hasn't arrived yet).
    static func currentLunarYear(for date: Date = Date()) -> Int {
        let greg = Calendar(identifier: .gregorian)
        let y = greg.component(.year, from: date)
        let dayStart = greg.startOfDay(for: date)
        let cnyThisYear = solarDate(lunarYear: y, lunarMonth: 1, lunarDay: 1, isLeap: false)
        return dayStart < cnyThisYear ? (y - 1) : y
    }

    /// Converts Chinese lunar (lunarYear e.g. 2026, month 1..12, day 1..30, isLeapMonth) to Gregorian start-of-day Date.
    static func solarDate(lunarYear: Int, lunarMonth: Int, lunarDay: Int, isLeap: Bool) -> Date {
        let chinese = Calendar(identifier: .chinese)
        let greg = Calendar(identifier: .gregorian)
        // June 15 of lunarYear is always strictly inside that Chinese lunar year
        let midComp = DateComponents(year: lunarYear, month: 6, day: 15)
        let midDate = greg.date(from: midComp) ?? Date()
        let chineseYearComp = chinese.dateComponents([.era, .year], from: midDate)

        let clampedM = min(max(lunarMonth, 1), 12)
        let clampedD = min(max(lunarDay, 1), 30)

        func resolve(day d: Int, leap: Bool) -> Date? {
            var comps = DateComponents()
            comps.era = chineseYearComp.era
            comps.year = chineseYearComp.year
            comps.month = clampedM
            comps.day = d
            comps.isLeapMonth = leap
            guard let resolved = chinese.date(from: comps) else { return nil }
            let check: DateComponents
            if #available(iOS 17.0, *) {
                check = chinese.dateComponents([.era, .year, .month, .day, .isLeapMonth], from: resolved)
            } else {
                check = chinese.dateComponents([.era, .year, .month, .day], from: resolved)
            }
            let resolvedLeap = check.isLeapMonth ?? false
            if check.era == chineseYearComp.era
                && check.year == chineseYearComp.year
                && check.month == clampedM
                && check.day == d
                && resolvedLeap == leap {
                return greg.startOfDay(for: resolved)
            }
            return nil
        }

        if isLeap, let d = resolve(day: clampedD, leap: true) { return d }
        if isLeap && clampedD == 30, let d = resolve(day: 29, leap: true) { return d }
        if let d = resolve(day: clampedD, leap: false) { return d }
        if clampedD == 30, let d = resolve(day: 29, leap: false) { return d }
        return greg.startOfDay(for: Date())
    }

    /// Backwards-compatible alias
    static func solarDate(gregorianYear: Int, lunarMonth: Int, lunarDay: Int, isLeap: Bool) -> Date {
        solarDate(lunarYear: gregorianYear, lunarMonth: lunarMonth, lunarDay: lunarDay, isLeap: isLeap)
    }

    static func safeSolarDate(year: Int, month: Int, day: Int) -> Date {
        let greg = Calendar(identifier: .gregorian)
        let safeY = min(max(year, 1900), 2100)
        let safeM = min(max(month, 1), 12)
        let maxD = LuminaFormat.daysInMonth(year: safeY, month: safeM)
        let safeD = min(max(day, 1), maxD)
        let d = greg.date(from: DateComponents(year: safeY, month: safeM, day: safeD)) ?? Date()
        return greg.startOfDay(for: d)
    }

    static func computeCountdown(for item: AnniversaryItem, referenceDate: Date = Date()) -> AnniversaryCountdown {
        let greg = Calendar(identifier: .gregorian)
        let today = greg.startOfDay(for: referenceDate)
        let curYear = greg.component(.year, from: today)
        let isLunar = item.isLunar == 1
        let isLeap = item.isLeapMonth == 1
        let repeatYearly = item.repeatYearly == 1

        let dateLabel: String
        if isLunar {
            dateLabel = formatLunarLabel(month: item.month, day: item.day, isLeap: isLeap)
        } else if repeatYearly {
            dateLabel = "\(item.month)月\(item.day)日"
        } else {
            dateLabel = String(format: "%d.%02d.%02d", item.year, item.month, item.day)
        }

        let origin: Date = isLunar
            ? solarDate(lunarYear: item.year, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
            : safeSolarDate(year: item.year, month: item.month, day: item.day)

        let target: Date
        if repeatYearly {
            if isLunar {
                // Critical cross-year fix: in Jan/Feb of Gregorian year Y, Lunar year is still Y-1!
                let candidates = [curYear - 1, curYear, curYear + 1, curYear + 2].map { ly in
                    solarDate(lunarYear: ly, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
                }
                target = candidates.first(where: { $0 >= today }) ?? candidates.last ?? today
            } else {
                let thisYear = safeSolarDate(year: curYear, month: item.month, day: item.day)
                target = thisYear >= today ? thisYear : safeSolarDate(year: curYear + 1, month: item.month, day: item.day)
            }
        } else {
            target = origin
        }

        let diff = greg.dateComponents([.day], from: today, to: target).day ?? 0
        let passed = max(0, greg.dateComponents([.day], from: origin, to: today).day ?? 0)
        let badge: String
        if diff == 0 { badge = "就是今天" }
        else if diff > 0 { badge = "还有 \(diff) 天" }
        else { badge = "已过去 \(-diff) 天" }

        let nextSolarLabel = LuminaFormat.ymd(from: target).replacingOccurrences(of: "-", with: ".")
        return AnniversaryCountdown(
            daysUntil: diff,
            passedDays: passed,
            badgeText: badge,
            dateLabel: dateLabel,
            nextSolarDate: target,
            nextSolarLabel: nextSolarLabel
        )
    }

    /// Computes exact trigger timestamp (ms) for an anniversary based on target solar date at baseHour:baseMinute
    /// minus (remindDaysBefore days + remindHoursBefore hours). Automatically rolls forward a year for yearly
    /// anniversaries if this year's reminder window has already passed.
    static func computeReminderTriggerMs(
        isLunar: Bool,
        year: Int,
        month: Int,
        day: Int,
        isLeap: Bool,
        repeatYearly: Bool,
        daysBefore: Int,
        hoursBefore: Int,
        baseHour: Int = 9,
        baseMinute: Int = 0,
        now: Date = Date()
    ) -> Int64 {
        let greg = Calendar(identifier: .gregorian)
        let curYear = greg.component(.year, from: now)
        let leadSeconds = TimeInterval(max(0, daysBefore) * 86400 + max(0, hoursBefore) * 3600)

        func targetDateTime(solarDay: Date) -> Date {
            var comps = greg.dateComponents([.year, .month, .day], from: solarDay)
            comps.hour = min(max(baseHour, 0), 23)
            comps.minute = min(max(baseMinute, 0), 59)
            comps.second = 0
            return greg.date(from: comps) ?? solarDay
        }

        if repeatYearly {
            let years = [curYear - 1, curYear, curYear + 1, curYear + 2]
            for y in years {
                let solar = isLunar
                    ? solarDate(lunarYear: y, lunarMonth: month, lunarDay: day, isLeap: isLeap)
                    : safeSolarDate(year: y, month: month, day: day)
                let trigger = targetDateTime(solarDay: solar).addingTimeInterval(-leadSeconds)
                if trigger > now {
                    return trigger.ms
                }
            }
        }
        let singleSolar = isLunar
            ? solarDate(lunarYear: year, lunarMonth: month, lunarDay: day, isLeap: isLeap)
            : safeSolarDate(year: year, month: month, day: day)
        return targetDateTime(solarDay: singleSolar).addingTimeInterval(-leadSeconds).ms
    }

    static func formatAdvanceLabel(days: Int, hours: Int) -> String {
        if days <= 0 && hours <= 0 { return "当天准时提醒" }
        if days > 0 && hours > 0 { return "提前 \(days) 天 \(hours) 小时" }
        if days > 0 { return "提前 \(days) 天" }
        return "提前 \(hours) 小时"
    }
}

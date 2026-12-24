import Foundation

struct AnniversaryCountdown {
    let daysUntil: Int
    let passedDays: Int
    let badgeText: String
    let dateLabel: String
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

    /// Converts Chinese lunar (gregorianYear, month 1..12, day 1..30, isLeapMonth) to Gregorian Date using Apple's native Chinese Calendar.
    static func solarDate(gregorianYear: Int, lunarMonth: Int, lunarDay: Int, isLeap: Bool) -> Date {
        let chinese = Calendar(identifier: .chinese)
        let greg = Calendar(identifier: .gregorian)
        // Find the Chinese era & year corresponding to mid-year of gregorianYear
        let midComp = DateComponents(year: gregorianYear, month: 6, day: 15)
        let midDate = greg.date(from: midComp) ?? Date()
        let chineseYearComp = chinese.dateComponents([.era, .year], from: midDate)

        var target = DateComponents()
        target.era = chineseYearComp.era
        target.year = chineseYearComp.year
        target.month = min(max(lunarMonth, 1), 12)
        target.day = min(max(lunarDay, 1), 30)
        target.isLeapMonth = isLeap

        if let date = chinese.date(from: target) {
            return greg.startOfDay(for: date)
        }
        // Fallback if day 30 doesn't exist in a 29-day lunar month or non-leap year
        target.isLeapMonth = false
        target.day = min(max(lunarDay, 1), 29)
        if let fallback = chinese.date(from: target) {
            return greg.startOfDay(for: fallback)
        }
        return greg.startOfDay(for: Date())
    }

    static func computeCountdown(for item: AnniversaryItem) -> AnniversaryCountdown {
        let greg = Calendar(identifier: .gregorian)
        let today = greg.startOfDay(for: Date())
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

        if repeatYearly {
            var target: Date
            if isLunar {
                target = solarDate(gregorianYear: curYear, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
                if target < today {
                    target = solarDate(gregorianYear: curYear + 1, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
                }
            } else {
                var c = DateComponents(year: curYear, month: item.month, day: item.day)
                target = greg.startOfDay(for: greg.date(from: c) ?? today)
                if target < today {
                    c.year = curYear + 1
                    target = greg.startOfDay(for: greg.date(from: c) ?? today)
                }
            }
            let daysUntil = greg.dateComponents([.day], from: today, to: target).day ?? 0
            let origin: Date
            if isLunar {
                origin = solarDate(gregorianYear: item.year, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
            } else {
                origin = greg.startOfDay(for: greg.date(from: DateComponents(year: item.year, month: item.month, day: item.day)) ?? today)
            }
            let passed = max(0, greg.dateComponents([.day], from: origin, to: today).day ?? 0)
            let badge = daysUntil == 0 ? "就是今天" : "还有 \(daysUntil) 天"
            return AnniversaryCountdown(daysUntil: daysUntil, passedDays: passed, badgeText: badge, dateLabel: dateLabel)
        } else {
            let target: Date
            if isLunar {
                target = solarDate(gregorianYear: item.year, lunarMonth: item.month, lunarDay: item.day, isLeap: isLeap)
            } else {
                target = greg.startOfDay(for: greg.date(from: DateComponents(year: item.year, month: item.month, day: item.day)) ?? today)
            }
            let diff = greg.dateComponents([.day], from: today, to: target).day ?? 0
            let badge: String
            if diff == 0 { badge = "就是今天" }
            else if diff > 0 { badge = "还有 \(diff) 天" }
            else { badge = "已过去 \(-diff) 天" }
            return AnniversaryCountdown(daysUntil: diff, passedDays: diff < 0 ? -diff : 0, badgeText: badge, dateLabel: dateLabel)
        }
    }
}

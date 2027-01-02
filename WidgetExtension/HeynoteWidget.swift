import WidgetKit
import SwiftUI

// MARK: - Standalone Theme & Format Helpers for Widget Extension

private struct WidgetThemePalette {
    let background: Color
    let surface: Color
    let primary: Color
    let primarySoft: Color
    let textPrimary: Color
    let textMuted: Color
    let expense: Color
    let income: Color

    static func forRaw(_ raw: String) -> WidgetThemePalette {
        switch raw {
        case "PINK_WHITE":
            return WidgetThemePalette(
                background: Color(red: 1.0, green: 0.965, blue: 0.976),
                surface: Color.white,
                primary: Color(red: 0.902, green: 0.424, blue: 0.580),
                primarySoft: Color(red: 0.992, green: 0.922, blue: 0.945),
                textPrimary: Color(red: 0.16, green: 0.13, blue: 0.16),
                textMuted: Color(red: 0.54, green: 0.47, blue: 0.51),
                expense: Color(red: 0.90, green: 0.40, blue: 0.49),
                income: Color(red: 0.15, green: 0.65, blue: 0.49)
            )
        case "SKY_BLUE_WHITE":
            return WidgetThemePalette(
                background: Color(red: 0.953, green: 0.976, blue: 1.0),
                surface: Color.white,
                primary: Color(red: 0.286, green: 0.569, blue: 0.925),
                primarySoft: Color(red: 0.906, green: 0.949, blue: 1.0),
                textPrimary: Color(red: 0.12, green: 0.16, blue: 0.22),
                textMuted: Color(red: 0.46, green: 0.52, blue: 0.61),
                expense: Color(red: 0.89, green: 0.41, blue: 0.48),
                income: Color(red: 0.15, green: 0.65, blue: 0.49)
            )
        case "MINT_WHITE":
            return WidgetThemePalette(
                background: Color(red: 0.949, green: 0.988, blue: 0.969),
                surface: Color.white,
                primary: Color(red: 0.184, green: 0.639, blue: 0.494),
                primarySoft: Color(red: 0.894, green: 0.965, blue: 0.933),
                textPrimary: Color(red: 0.12, green: 0.18, blue: 0.16),
                textMuted: Color(red: 0.44, green: 0.54, blue: 0.50),
                expense: Color(red: 0.89, green: 0.41, blue: 0.48),
                income: Color(red: 0.15, green: 0.65, blue: 0.49)
            )
        default: // LAVENDER_WHITE
            return WidgetThemePalette(
                background: Color(red: 0.969, green: 0.961, blue: 1.0),
                surface: Color.white,
                primary: Color(red: 0.482, green: 0.478, blue: 0.969),
                primarySoft: Color(red: 0.937, green: 0.933, blue: 1.0),
                textPrimary: Color(red: 0.14, green: 0.14, blue: 0.20),
                textMuted: Color(red: 0.50, green: 0.50, blue: 0.59),
                expense: Color(red: 0.90, green: 0.41, blue: 0.49),
                income: Color(red: 0.15, green: 0.65, blue: 0.49)
            )
        }
    }
}

private enum WidgetMoneyFmt {
    static func yuan(_ cents: Int64) -> String {
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        if val >= 10000.0 {
            return String(format: "%@¥%.2f万", sign, val / 10000.0)
        }
        return String(format: "%@¥%.2f", sign, val)
    }

    static func compact(_ cents: Int64) -> String {
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        if val >= 10000.0 {
            return String(format: "%@%.1f万", sign, val / 10000.0)
        }
        if val.truncatingRemainder(dividingBy: 1.0) == 0 {
            return String(format: "%@%.0f", sign, val)
        }
        return String(format: "%@%.1f", sign, val)
    }
}

private extension View {
    @ViewBuilder
    func heynoteWidgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(color, for: .widget)
        } else {
            self.background(color)
        }
    }
}

// MARK: - Timeline Entry & Provider

struct HeynoteWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSharedSnapshot
}

struct HeynoteWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeynoteWidgetEntry {
        HeynoteWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeynoteWidgetEntry) -> Void) {
        completion(HeynoteWidgetEntry(date: Date(), snapshot: WidgetSharedBridge.readSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeynoteWidgetEntry>) -> Void) {
        let now = Date()
        let entry = HeynoteWidgetEntry(date: now, snapshot: WidgetSharedBridge.readSnapshot())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

// MARK: - Widget View (Desktop Small/Medium + Lock Screen Circular/Rectangular/Inline)

struct HeynoteWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HeynoteWidgetEntry

    var body: some View {
        let palette = WidgetThemePalette.forRaw(entry.snapshot.themeStyleRaw)
        Group {
            switch family {
            case .systemSmall:
                smallDesktopView(p: palette)
            case .systemMedium:
                mediumDesktopView(p: palette)
            case .accessoryCircular:
                lockCircularView
            case .accessoryRectangular:
                lockRectangularView
            case .accessoryInline:
                lockInlineView
            default:
                smallDesktopView(p: palette)
            }
        }
        .widgetURL(URL(string: "heynote://quickadd"))
    }

    private func smallDesktopView(p: WidgetThemePalette) -> some View {
        let s = entry.snapshot
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(s.ledgerName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(p.primary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(p.primary)
            }

            Spacer(minLength: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(s.monthLabel == "全部汇总" ? "累计支出" : "本月支出")
                    .font(.system(size: 11))
                    .foregroundColor(p.textMuted)
                Text(WidgetMoneyFmt.yuan(s.monthExpenseCents))
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundColor(p.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            if s.monthBudgetLimitCents > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: min(max(s.budgetRatio, 0.0), 1.0))
                        .tint(s.budgetRemainingCents < 0 ? p.expense : p.primary)
                    Text(s.budgetRemainingCents >= 0
                         ? "预算剩 \(WidgetMoneyFmt.compact(s.budgetRemainingCents))"
                         : "已超支 \(WidgetMoneyFmt.compact(-s.budgetRemainingCents))")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(s.budgetRemainingCents < 0 ? p.expense : p.textMuted)
                        .lineLimit(1)
                }
            } else if let annTitle = s.nearestAnniversaryTitle, let annDays = s.nearestAnniversaryDays {
                Text("\(annTitle) · \(annDays == 0 ? "今天" : "剩\(annDays)天")")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(p.primary)
                    .lineLimit(1)
            } else {
                Text("轻点快速记一笔")
                    .font(.system(size: 10.5))
                    .foregroundColor(p.textMuted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .heynoteWidgetBackground(p.background)
    }

    private func mediumDesktopView(p: WidgetThemePalette) -> some View {
        let s = entry.snapshot
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Text("Heynote")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(p.primary)
                    Text("· \(s.ledgerName)")
                        .font(.system(size: 11.5))
                        .foregroundColor(p.textMuted)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(s.monthLabel == "全部汇总" ? "累计支出" : "本月支出")
                        .font(.system(size: 11))
                        .foregroundColor(p.textMuted)
                    Text(WidgetMoneyFmt.yuan(s.monthExpenseCents))
                        .font(.system(size: 22, weight: .bold).monospacedDigit())
                        .foregroundColor(p.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                if s.monthBudgetLimitCents > 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        ProgressView(value: min(max(s.budgetRatio, 0.0), 1.0))
                            .tint(s.budgetRemainingCents < 0 ? p.expense : p.primary)
                        Text(s.budgetRemainingCents >= 0
                             ? "预算剩余 \(WidgetMoneyFmt.yuan(s.budgetRemainingCents))"
                             : "已超支 \(WidgetMoneyFmt.yuan(-s.budgetRemainingCents))")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundColor(s.budgetRemainingCents < 0 ? p.expense : p.textMuted)
                    }
                } else {
                    Text("\(s.monthLabel == "全部汇总" ? "累计收入" : "本月收入") \(WidgetMoneyFmt.yuan(s.monthIncomeCents))")
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundColor(p.income)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                if let annTitle = s.nearestAnniversaryTitle, let annDays = s.nearestAnniversaryDays {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("纪念日")
                            .font(.system(size: 10))
                            .foregroundColor(p.textMuted)
                        Text(annTitle)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(p.textPrimary)
                            .lineLimit(1)
                        Text(annDays == 0 ? "就是今天" : "还有 \(annDays) 天")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundColor(p.primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(p.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("待报销")
                            .font(.system(size: 10))
                            .foregroundColor(p.textMuted)
                        Text("\(s.pendingReimburseCount) 笔")
                            .font(.system(size: 14, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(p.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 6) {
                    if let addUrl = URL(string: "heynote://quickadd") {
                        Link(destination: addUrl) {
                            HStack(spacing: 3) {
                                Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                                Text("记账").font(.system(size: 11.5, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(p.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    if let smartUrl = URL(string: "heynote://smart-text") {
                        Link(destination: smartUrl) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(p.primary)
                                .frame(width: 32, height: 28)
                                .background(p.primarySoft)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            .frame(width: 126)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .heynoteWidgetBackground(p.background)
    }

    private var lockCircularView: some View {
        let s = entry.snapshot
        let ratio = s.monthBudgetLimitCents > 0 ? min(max(s.budgetRatio, 0.0), 1.0) : 1.0
        return Gauge(value: ratio) {
            Text("支")
        } currentValueLabel: {
            Text(WidgetMoneyFmt.compact(s.monthExpenseCents))
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircular)
        .heynoteWidgetBackground(.clear)
    }

    private var lockRectangularView: some View {
        let s = entry.snapshot
        return VStack(alignment: .leading, spacing: 2) {
            Text("Heynote · \(s.monthLabel == "全部汇总" ? "累计支出" : "本月支出")")
                .font(.system(size: 11, weight: .semibold))
                .widgetAccentable()
            Text(WidgetMoneyFmt.yuan(s.monthExpenseCents))
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .lineLimit(1)
            if s.monthBudgetLimitCents > 0 {
                Text(s.budgetRemainingCents >= 0
                     ? "预算剩 ¥\(WidgetMoneyFmt.compact(s.budgetRemainingCents))"
                     : "已超支 ¥\(WidgetMoneyFmt.compact(-s.budgetRemainingCents))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else if let annTitle = s.nearestAnniversaryTitle, let annDays = s.nearestAnniversaryDays {
                Text("\(annTitle) 剩\(annDays)天")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .heynoteWidgetBackground(.clear)
    }

    private var lockInlineView: some View {
        let s = entry.snapshot
        return Text("Heynote 支 \(WidgetMoneyFmt.yuan(s.monthExpenseCents))")
            .heynoteWidgetBackground(.clear)
    }
}

// MARK: - Widget & Bundle Declaration

struct HeynoteOverviewWidget: Widget {
    let kind: String = "HeynoteOverviewWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HeynoteWidgetProvider()) { entry in
            HeynoteWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Heynote 收支与预算")
        .description("实时查看本月支出、预算剩余与置顶纪念日，点击快速记账。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

@main
struct HeynoteWidgetBundle: WidgetBundle {
    var body: some Widget {
        HeynoteOverviewWidget()
    }
}

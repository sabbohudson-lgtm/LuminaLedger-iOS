import SwiftUI

private enum HomeChartTab: String, CaseIterable {
    case expense = "支出"
    case income = "收入"
    case balance = "结余"
}

private struct RecentDayGroup: Identifiable {
    let dateKey: String
    let label: String
    let subtotal: String
    let items: [LedgerTransaction]
    var id: String { dateKey }
}

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    let onEditTransaction: (LedgerTransaction) -> Void
    let onNavigateToStats: () -> Void
    let onOpenLedgersManager: () -> Void

    @State private var chartTab: HomeChartTab = .expense
    @State private var showAllRecent = false
    @State private var showLedgerPicker = false
    @State private var showMonthPicker = false
    @State private var showSearch = false
    @State private var searchQuery = ""
    @State private var viewingTx: LedgerTransaction? = nil
    @State private var pendingDeleteTx: LedgerTransaction? = nil
    @State private var pendingReimburseTx: LedgerTransaction? = nil

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var accMap: [String: Account] {
        Dictionary(uniqueKeysWithValues: store.snapshot.accounts.map { ($0.id, $0) })
    }

    private var isAllTime: Bool {
        store.activeLedger?.isAllTimeDisplay == true
    }

    private var monthTxs: [LedgerTransaction] {
        let base = isAllTime
            ? store.snapshot.transactions
            : store.snapshot.transactions.filter { LuminaFormat.ym(fromMs: $0.occurredAt) == store.selectedMonth }
        return base.sorted { $0.occurredAt > $1.occurredAt }
    }

    private var statTxs: [LedgerTransaction] {
        monthTxs.filter { !$0.excluded }
    }

    private var monthExpense: Int64 {
        statTxs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
    }

    private var monthIncome: Int64 {
        statTxs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
    }

    private var trendPoints: [TrendDataPoint] {
        if isAllTime {
            let grouped = Dictionary(grouping: statTxs, by: { LuminaFormat.ym(fromMs: $0.occurredAt) })
            let yms = grouped.keys.sorted()
            guard !yms.isEmpty else { return [] }
            let vals: [(String, Double)] = yms.map { ym in
                let list = grouped[ym] ?? []
                let val: Double
                switch chartTab {
                case .expense:
                    val = Double(list.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }) / 100.0
                case .income:
                    val = Double(list.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }) / 100.0
                case .balance:
                    let inc = list.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
                    let exp = list.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
                    val = max(0, Double(inc - exp) / 100.0)
                }
                return (LuminaFormat.monthBadge(ym), val)
            }
            if vals.count == 1 {
                return [
                    TrendDataPoint(xFraction: 0.0, value: 0.0, label: "起"),
                    TrendDataPoint(xFraction: 0.5, value: vals[0].1, label: vals[0].0),
                    TrendDataPoint(xFraction: 1.0, value: 0.0, label: "今")
                ]
            }
            return vals.enumerated().map { idx, pair in
                TrendDataPoint(xFraction: Double(idx) / Double(vals.count - 1), value: pair.1, label: pair.0)
            }
        }
        let days = LuminaFormat.daysInMonth(store.selectedMonth)
        var daily = Array(repeating: 0.0, count: days)
        let cal = Calendar.current
        for tx in statTxs {
            let d = max(0, min(days - 1, cal.component(.day, from: Date(ms: tx.occurredAt)) - 1))
            switch chartTab {
            case .expense:
                if tx.txType == .expense { daily[d] += Double(tx.amountCents + tx.feeCents) / 100.0 }
            case .income:
                if tx.txType == .income { daily[d] += Double(tx.amountCents) / 100.0 }
            case .balance:
                if tx.txType == .income { daily[d] += Double(tx.amountCents) / 100.0 }
                else if tx.txType == .expense { daily[d] -= Double(tx.amountCents + tx.feeCents) / 100.0 }
            }
        }
        if chartTab == .balance {
            var running = 0.0
            var pts: [TrendDataPoint] = []
            for i in stride(from: 0, to: days, by: 2) {
                running += daily[i]
                if i + 1 < days { running += daily[i + 1] }
                pts.append(TrendDataPoint(xFraction: Double(i) / Double(max(1, days - 1)), value: max(0, running), label: "\(i + 1)日"))
            }
            return pts
        }
        // Fix single-day / sparse-day curve: anchor start & end smoothly so even 1 day renders a full curve!
        let active: [TrendDataPoint] = (0..<days).compactMap { i in
            daily[i] > 0 ? TrendDataPoint(xFraction: Double(i) / Double(max(1, days - 1)), value: daily[i], label: "\(i + 1)日") : nil
        }
        if active.isEmpty { return [] }
        if active.count == 1 {
            let only = active[0]
            var out: [TrendDataPoint] = []
            if only.xFraction > 0.04 { out.append(TrendDataPoint(xFraction: 0.0, value: 0.0, label: "1日")) }
            out.append(only)
            if only.xFraction < 0.96 { out.append(TrendDataPoint(xFraction: 1.0, value: 0.0, label: "\(days)日")) }
            if out.count == 1 {
                out.insert(TrendDataPoint(xFraction: 0.0, value: 0.0, label: "1日"), at: 0)
            }
            return out
        }
        var out = active
        if let first = out.first, first.xFraction > 0.04 {
            out.insert(TrendDataPoint(xFraction: 0.0, value: first.value * 0.35, label: "1日"), at: 0)
        }
        if let last = out.last, last.xFraction < 0.96 {
            out.append(TrendDataPoint(xFraction: 1.0, value: last.value * 0.35, label: "\(days)日"))
        }
        return out
    }

    private struct ProjectedPendingItem: Identifiable {
        let id: String
        let bill: RecurringBill
        let dueYmd: String
        let tagLabel: String
    }

    private var projectedPendingBills: [ProjectedPendingItem] {
        guard !isAllTime else { return [] }
        let todayYmd = LuminaFormat.todayYmd()
        let parts = store.selectedMonth.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return [] }
        let selY = parts[0], selM = parts[1]
        let recordedRuleIds = Set(monthTxs.compactMap { $0.recurringRuleId })

        return store.snapshot.recurringBills.compactMap { bill in
            guard bill.isActive == 1 && !bill.isCompletedInstallment && !bill.isExpiredByEndDate else { return nil }
            if recordedRuleIds.contains(bill.id) { return nil }
            let nextYm = LuminaFormat.ym(fromMs: bill.nextRunAt)
            if store.selectedMonth < nextYm { return nil }
            let dueDay = LuminaFormat.resolveRecurringDayInMonth(
                year: selY,
                month: selM,
                desiredDay: bill.dayOfPeriod,
                shortMonthAdvanceDays: bill.shortMonthAdvanceDays
            )
            let dueYmd = String(format: "%04d-%02d-%02d", selY, selM, dueDay)
            if dueYmd <= todayYmd { return nil }
            if let end = bill.endDate?.nilIfBlank, dueYmd > end { return nil }

            if bill.frequency == "INSTALLMENT" && bill.totalInstallments > 0 {
                let nParts = nextYm.split(separator: "-").compactMap { Int($0) }
                guard nParts.count == 2 else { return nil }
                let diff = (selY - nParts[0]) * 12 + (selM - nParts[1])
                let periodNum = bill.completedInstallments + 1 + max(0, diff)
                if periodNum > bill.totalInstallments { return nil }
                return ProjectedPendingItem(id: "\(bill.id)_\(dueYmd)", bill: bill, dueYmd: dueYmd, tagLabel: "分期第 \(periodNum)/\(bill.totalInstallments) 期")
            } else if bill.frequency == "MONTHLY" || bill.frequency == "YEARLY" {
                let customM = LuminaFormat.parseIntCsv(bill.customMonths, min: 1, max: 12)
                if !customM.isEmpty && !customM.contains(selM) { return nil }
                let nextM = Calendar.current.component(.month, from: Date(ms: bill.nextRunAt))
                if bill.frequency == "YEARLY" && customM.isEmpty && selM != nextM { return nil }
                return ProjectedPendingItem(id: "\(bill.id)_\(dueYmd)", bill: bill, dueYmd: dueYmd, tagLabel: "固定周期")
            }
            return nil
        }.sorted { $0.dueYmd < $1.dueYmd }
    }

    private var breakdownRows: [(name: String, cents: Int64, pct: Double, color: Color)] {
        let p = store.themeStyle.palette
        var sums: [String: Int64] = [:]
        for tx in statTxs where tx.txType == .expense {
            let cid = tx.categoryId ?? "__other"
            sums[cid, default: 0] += tx.amountCents + tx.feeCents
        }
        let sorted = sums.sorted { $0.value > $1.value }
        let total = max(1.0, Double(monthExpense))
        var rows: [(String, Int64, Double, Color)] = []
        for (idx, pair) in sorted.prefix(3).enumerated() {
            let cat = catMap[pair.key]
            let color = cat.map { Color(hex: $0.colorHex) } ?? p.donutColors[idx % p.donutColors.count]
            rows.append((cat?.name ?? "其他", pair.value, Double(pair.value) / total * 100.0, color))
        }
        if sorted.count > 3 {
            let rest = sorted.dropFirst(3).reduce(Int64(0)) { $0 + $1.value }
            rows.append(("其他", rest, Double(rest) / total * 100.0, p.donutColors[3]))
        }
        return rows
    }

    private var groupedRecent: [RecentDayGroup] {
        let displayed = showAllRecent ? monthTxs : Array(monthTxs.prefix(15))
        var dict: [String: [LedgerTransaction]] = [:]
        var order: [String] = []
        for tx in displayed {
            let dk = LuminaFormat.ymd(fromMs: tx.occurredAt)
            if dict[dk] == nil { order.append(dk) }
            dict[dk, default: []].append(tx)
        }
        return order.map { dk in
            let dayAll = statTxs.filter { LuminaFormat.ymd(fromMs: $0.occurredAt) == dk }
            let exp = dayAll.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
            let inc = dayAll.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
            var parts: [String] = []
            if exp > 0 { parts.append("支 \(LuminaFormat.yuanCompact(exp, hidden: store.hideAmounts))") }
            if inc > 0 { parts.append("收 \(LuminaFormat.yuanCompact(inc, hidden: store.hideAmounts))") }
            return RecentDayGroup(dateKey: dk, label: LuminaFormat.dayGroupLabel(dk), subtotal: parts.joined(separator: " · "), items: dict[dk] ?? [])
        }
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. 顶部栏：账本名 + 右侧日历与搜索图标
                    HStack {
                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            showLedgerPicker = true
                        } label: {
                            HStack(spacing: 6) {
                                Text(store.activeLedger?.name ?? "个人日常账本")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(p.textPrimary)
                                    .lineLimit(1)
                                if store.activeLedger?.isShared == true {
                                    Text("共享")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(p.primary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(p.primarySoft)
                                        .clipShape(Capsule())
                                }
                                if isAllTime {
                                    Text("全部汇总")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(Color(hex: "#D97706"))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color(hex: "#FEF3C7"))
                                        .clipShape(Capsule())
                                }
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(p.textMuted)
                            }
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            if !isAllTime {
                                Button { showMonthPicker = true } label: {
                                    Image(systemName: "calendar")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(p.textPrimary)
                                        .frame(width: 36, height: 36)
                                        .background(p.surface.opacity(0.85))
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                            Button { showSearch = true } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(p.textPrimary)
                                    .frame(width: 36, height: 36)
                                    .background(p.surface.opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                    .padding(.top, 6)

                    // 2. 柔波英雄总览卡（首页无水球）
                    heroWaveCard

                    // 3. 月度趋势面积折线图
                    LuminaCard(cornerRadius: 22, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                HStack(spacing: 18) {
                                    ForEach(HomeChartTab.allCases, id: \.self) { t in
                                        Button {
                                            HapticManager.keyTap(enabled: store.hapticEnabled)
                                            chartTab = t
                                        } label: {
                                            VStack(spacing: 4) {
                                                Text(t.rawValue)
                                                    .font(.system(size: 14.5, weight: chartTab == t ? .bold : .regular))
                                                    .foregroundColor(chartTab == t ? p.textPrimary : p.textMuted)
                                                Capsule()
                                                    .fill(chartTab == t ? p.primary : .clear)
                                                    .frame(width: 22, height: 3)
                                            }
                                        }
                                    }
                                }
                                Spacer()
                                if isAllTime {
                                    Text("全部汇总")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(p.primary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(p.primarySoft)
                                        .clipShape(Capsule())
                                } else {
                                    Button { showMonthPicker = true } label: {
                                        Text("\(LuminaFormat.monthBadge(store.selectedMonth)) ▾")
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundColor(p.textPrimary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 5)
                                            .background(p.surfaceElevated)
                                            .clipShape(Capsule())
                                    }
                                }
                            }

                            LavenderAreaTrendChart(
                                points: trendPoints,
                                accent: chartTab == .income ? p.income : (chartTab == .balance ? p.transfer : p.primary),
                                hideAmounts: store.hideAmounts
                            )
                                .frame(height: 122)

                            if !isAllTime {
                                HStack {
                                    let d = LuminaFormat.daysInMonth(store.selectedMonth)
                                    ForEach(["1日", "7日", "14日", "21日", "\(d)日"], id: \.self) { lbl in
                                        Text(lbl).font(.system(size: 10.5).monospacedDigit()).foregroundColor(p.textMuted)
                                        if lbl != "\(d)日" { Spacer() }
                                    }
                                }
                            } else {
                                Text("按月份汇总展示全部历史走势")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(p.textMuted)
                            }
                        }
                    }

                    // 4. 支出分类磨砂环图卡
                    Button(action: onNavigateToStats) {
                        LuminaCard(cornerRadius: 22, padding: 16) {
                            VStack(spacing: 12) {
                                HStack {
                                    Text("支出分类")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(p.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13))
                                        .foregroundColor(p.textMuted)
                                }

                                HStack(spacing: 16) {
                                    LuminousDonutChart(
                                        segments: breakdownRows.map { DonutSegment(name: $0.name, value: Double($0.cents), color: $0.color) },
                                        centerLabel: "总支出",
                                        centerValue: LuminaFormat.yuanCompact(monthExpense, hidden: store.hideAmounts),
                                        size: 118,
                                        primaryColor: p.primary
                                    )
                                    VStack(spacing: 10) {
                                        if breakdownRows.isEmpty {
                                            Text(isAllTime ? "暂无支出分类数据" : "本月暂无支出分类数据")
                                                .font(.system(size: 12.5))
                                                .foregroundColor(p.textMuted)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        } else {
                                            ForEach(Array(breakdownRows.enumerated()), id: \.offset) { _, row in
                                                HStack {
                                                    Circle().fill(row.color).frame(width: 8, height: 8)
                                                    Text(row.name).font(.system(size: 13)).foregroundColor(p.textPrimary).lineLimit(1)
                                                    Spacer()
                                                    Text(String(format: "%.0f%%", row.pct))
                                                        .font(.system(size: 11.5).monospacedDigit())
                                                        .foregroundColor(p.textMuted)
                                                    Text(LuminaFormat.yuanCompact(row.cents, hidden: store.hideAmounts))
                                                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                                        .foregroundColor(p.textPrimary)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    // 4.5 本月待入账计划（未来分期/周期自动预告）
                    if !projectedPendingBills.isEmpty {
                        pendingBillsCard
                    }

                    // 5. 近期记录（按日期轻分组 + 当日小计，默认显示 15 条可折叠展开）
                    HStack {
                        Text("近期记录")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(p.textPrimary)
                        Spacer()
                        if monthTxs.count > 15 {
                            Button(showAllRecent ? "收起 ▴" : "全部 (\(monthTxs.count)) ▾") {
                                withAnimation { showAllRecent.toggle() }
                            }
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(p.primary)
                        }
                    }
                    .padding(.horizontal, 4)

                    if groupedRecent.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            VStack(spacing: 6) {
                                Text(isAllTime ? "该账本暂无收支记录" : "本月暂无收支记录").font(.system(size: 14, weight: .medium)).foregroundColor(p.textSecondary)
                                Text("点击底部「+」按钮开始随手一记").font(.system(size: 12)).foregroundColor(p.textMuted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(groupedRecent) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(group.label)
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundColor(p.textSecondary)
                                    if group.dateKey > LuminaFormat.todayYmd() {
                                        Text("待入账")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundColor(Color(hex: "#4F46E5"))
                                            .padding(.horizontal, 6).padding(.vertical, 1.5)
                                            .background(Color(hex: "#EEF2FF"))
                                            .clipShape(Capsule())
                                    }
                                    if !group.subtotal.isEmpty {
                                        Text("· \(group.subtotal)")
                                            .font(.system(size: 12).monospacedDigit())
                                            .foregroundColor(p.textMuted)
                                    }
                                    Spacer()
                                    Text("\(group.items.count) 笔")
                                        .font(.system(size: 11).monospacedDigit())
                                        .foregroundColor(p.textMuted)
                                }
                                .padding(.horizontal, 6)

                                LuminaCard(cornerRadius: 18, padding: 12) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, tx in
                                            transactionRow(tx)
                                            if idx < group.items.count - 1 {
                                                Divider().overlay(p.cardBorder)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 108)
            }
            .refreshable {
                await store.syncNow(forceFullPull: true, silent: false)
            }
        }
        .sheet(isPresented: $showLedgerPicker) { ledgerPickerSheet }
        .sheet(isPresented: $showMonthPicker) { monthPickerSheet }
        .sheet(isPresented: $showSearch) { searchSheet }
        .sheet(item: $viewingTx) { tx in txDetailSheet(tx) }
        .alert("确认删除这笔账单？", isPresented: Binding(
            get: { pendingDeleteTx != nil },
            set: { if !$0 { pendingDeleteTx = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteTx = nil }
            Button("确认删除", role: .destructive) {
                if let tx = pendingDeleteTx { store.deleteTransaction(tx.id) }
                pendingDeleteTx = nil
            }
        } message: {
            Text("删除后将同步回滚对应账户余额。")
        }
        .confirmationDialog("确认已完成报销？", isPresented: Binding(
            get: { pendingReimburseTx != nil },
            set: { if !$0 { pendingReimburseTx = nil } }
        ), titleVisibility: .visible) {
            Button("仅改状态，不改账单统计") {
                if let tx = pendingReimburseTx { store.markTransactionReimbursed(tx.id, excludeFromStats: false) }
                pendingReimburseTx = nil
            }
            Button("标记已报销并设为「不入账」") {
                if let tx = pendingReimburseTx { store.markTransactionReimbursed(tx.id, excludeFromStats: true) }
                pendingReimburseTx = nil
            }
            Button("取消", role: .cancel) { pendingReimburseTx = nil }
        } message: {
            Text("对应备忘录也会自动归入「已报销」分类。「不入账」将不计入收支统计并回滚账户余额。")
        }
    }

    private var pendingBillsCard: some View {
        let p = store.themeStyle.palette
        let sumCents = projectedPendingBills.reduce(Int64(0)) { $0 + $1.bill.amountCents }
        return LuminaCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("待入账")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(Color(hex: "#4F46E5"))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color(hex: "#EEF2FF"))
                        .clipShape(Capsule())
                    Text("本月计划待入账（\(projectedPendingBills.count) 笔）")
                        .font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                    Spacer()
                    Text(LuminaFormat.yuan(sumCents, hidden: store.hideAmounts))
                        .font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundColor(Color(hex: "#4F46E5"))
                }
                ForEach(Array(projectedPendingBills.enumerated()), id: \.element.id) { idx, item in
                    Button(action: onNavigateToStats) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.bill.title).font(.system(size: 13.5, weight: .medium)).foregroundColor(p.textPrimary).lineLimit(1)
                                Text("\(item.dueYmd.replacingOccurrences(of: "-", with: ".")) · \(item.tagLabel) · 待入账")
                                    .font(.system(size: 11).monospacedDigit()).foregroundColor(p.textMuted)
                            }
                            Spacer()
                            Text("\(item.bill.type == "INCOME" ? "+" : "-")\(LuminaFormat.yuan(item.bill.amountCents, hidden: store.hideAmounts))")
                                .font(.system(size: 14, weight: .bold).monospacedDigit())
                                .foregroundColor(item.bill.type == "INCOME" ? p.income : Color(hex: "#4F46E5"))
                        }
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                    if idx < projectedPendingBills.count - 1 {
                        Divider().overlay(p.cardBorder)
                    }
                }
            }
        }
    }

    private var heroWaveCard: some View {
        let p = store.themeStyle.palette
        let balance = monthIncome - monthExpense
        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(store.customBgPath != nil ? 0.90 : 1.0), p.background.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .fill(p.wavePrimary.opacity(0.28))
                .frame(width: 170, height: 150)
                .offset(x: 42, y: 50)
            Circle()
                .fill(p.waveSecondary.opacity(0.22))
                .frame(width: 120, height: 110)
                .offset(x: 10, y: 60)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(isAllTime ? "累计支出" : "本月支出").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                    Button { store.toggleHideAmounts() } label: {
                        Image(systemName: store.hideAmounts ? "eye.slash" : "eye")
                            .font(.system(size: 13.5))
                            .foregroundColor(p.textMuted)
                    }
                    Spacer()
                    Text(isAllTime ? "全部汇总" : LuminaFormat.ymDisplay(store.selectedMonth))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(p.textMuted)
                }

                Text(LuminaFormat.yuanSpaced(monthExpense, hidden: store.hideAmounts))
                    .font(.system(size: 31, weight: .bold).monospacedDigit())
                    .foregroundColor(p.textPrimary)

                HStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isAllTime ? "累计收入" : "本月收入").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                        Text(LuminaFormat.yuanSpaced(monthIncome, hidden: store.hideAmounts))
                            .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isAllTime ? "累计结余" : "结余").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                        Text(LuminaFormat.yuanSpaced(balance, hidden: store.hideAmounts))
                            .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textPrimary)
                    }
                }
                .padding(.top, 8)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
        .shadow(color: p.cardShadow.opacity(0.10), radius: 14, y: 7)
    }

    @ViewBuilder
    private func transactionRow(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        let acc = accMap[tx.accountId]
        let targetAcc = tx.targetAccountId.flatMap { accMap[$0] }
        let color = tx.txType == .transfer ? p.transfer : (cat.map { Color(hex: $0.colorHex) } ?? p.primary)
        let iconKey = tx.txType == .transfer ? "swap_horiz" : (cat?.iconKey ?? "settings")
        let title = tx.txType == .transfer ? "\(acc?.name ?? "账户") → \(targetAcc?.name ?? "目标")" : (cat?.name ?? "其他")
        let author = (store.activeLedger?.isShared == true && tx.createdBy != nil) ? (store.memberDisplayNameMap[tx.createdBy!] ?? "") : ""
        let subParts = [LuminaFormat.dotDateHour(fromMs: tx.occurredAt), tx.note, author].filter { !$0.isEmpty }
        let amtColor = tx.excluded ? p.textMuted : (tx.txType == .income ? p.income : (tx.txType == .transfer ? p.textSecondary : p.expense))
        let prefix = tx.excluded ? "" : (tx.txType == .income ? "+" : (tx.txType == .expense ? "-" : ""))

        let rowActions: [SwipeRowAction] = {
            var arr: [SwipeRowAction] = []
            if tx.reimbursable {
                arr.append(SwipeRowAction(label: "已报销", symbol: "checkmark.seal", bgColor: Color(hex: "#E4F6EE"), fgColor: Color(hex: "#16A37A")) {
                    pendingReimburseTx = tx
                })
            }
            arr.append(SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                onEditTransaction(tx)
            })
            arr.append(SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteTx = tx
            })
            return arr
        }()

        SwipeActionCard(actions: rowActions, onTap: { viewingTx = tx }) {
            HStack(spacing: 12) {
                CategoryIconBadge(iconKey: iconKey, color: color, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
                        if tx.isPendingFutureEntry {
                            Text("待入账")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(hex: "#4F46E5"))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Color(hex: "#EEF2FF"))
                                .clipShape(Capsule())
                        }
                        if tx.excluded {
                            Text("不入账")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(hex: "#64748B"))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Color(hex: "#F1F5F9"))
                                .clipShape(Capsule())
                        }
                        if tx.reimbursable {
                            Text("待报销")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(hex: "#D97706"))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Color(hex: "#FEF3C7"))
                                .clipShape(Capsule())
                        }
                        if tx.isReimbursed {
                            Text("已报销")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(hex: "#16A37A"))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Color(hex: "#E4F6EE"))
                                .clipShape(Capsule())
                        }
                    }
                    Text(subParts.joined(separator: " · "))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundColor(p.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(prefix)\(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))")
                    .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                    .foregroundColor(amtColor)
            }
            .padding(.vertical, 8)
            .background(store.customBgPath != nil ? Color.white.opacity(0.001) : p.surface)
        }
        .contextMenu {
            if tx.reimbursable {
                Button { pendingReimburseTx = tx } label: { Label("标记已报销", systemImage: "checkmark.seal") }
            }
            Button { onEditTransaction(tx) } label: { Label("编辑账单", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteTx = tx } label: { Label("删除账单", systemImage: "trash") }
        }
    }

    private func txDetailSheet(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        let acc = accMap[tx.accountId]
        let targetAcc = tx.targetAccountId.flatMap { accMap[$0] }
        let color = tx.txType == .transfer ? p.transfer : (cat.map { Color(hex: $0.colorHex) } ?? p.primary)
        let iconKey = tx.txType == .transfer ? "swap_horiz" : (cat?.iconKey ?? "settings")
        let flags = [
            tx.isPendingFutureEntry ? "待入账" : nil,
            tx.excluded ? "不入账（不计入统计）" : nil,
            tx.reimbursable ? "待报销" : nil,
            tx.isReimbursed ? "已完成报销" : nil
        ].compactMap { $0 }.joined(separator: " · ")

        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                CategoryIconBadge(iconKey: iconKey, color: color, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tx.txType == .transfer ? "账户转账" : (cat?.name ?? "其他"))
                        .font(.system(size: 17, weight: .bold)).foregroundColor(p.textPrimary)
                    Text(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))
                        .font(.system(size: 22, weight: .bold).monospacedDigit())
                        .foregroundColor(tx.txType == .income ? p.income : p.expense)
                }
                Spacer()
            }
            Divider()
            detailRow("记账账户", tx.txType == .transfer ? "\(acc?.name ?? "") → \(targetAcc?.name ?? "")" : (acc?.name ?? ""))
            detailRow("记录时间", LuminaFormat.dotDateHour(fromMs: tx.occurredAt))
            if tx.isPendingFutureEntry {
                detailRow("入账状态", "待入账（将于 \(LuminaFormat.ymd(fromMs: tx.occurredAt)) 入账）")
            }
            detailRow("备注说明", tx.note.isEmpty ? "无备注" : tx.note)
            if !flags.isEmpty {
                detailRow("账单标记", flags)
            }
            Spacer()
            DetailActionFooter(
                deleteTitle: "确认删除这笔账单？",
                deleteMessage: "删除后将同步回滚对应账户余额。",
                reimburseLabel: tx.reimbursable ? "已报销" : nil,
                onReimburse: tx.reimbursable ? { excludeFromStats in
                    viewingTx = nil
                    store.markTransactionReimbursed(tx.id, excludeFromStats: excludeFromStats)
                } : nil,
                onDelete: {
                    viewingTx = nil
                    store.deleteTransaction(tx.id)
                },
                onEdit: {
                    viewingTx = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        onEditTransaction(tx)
                    }
                }
            )
        }
        .padding(22)
        .presentationDetents([.height(360)])
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        let p = store.themeStyle.palette
        return HStack {
            Text(k).font(.system(size: 13.5)).foregroundColor(p.textMuted)
            Spacer()
            Text(v).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundColor(p.textPrimary)
        }
    }

    private var ledgerPickerSheet: some View {
        let p = store.themeStyle.palette
        return NavigationStack {
            List {
                ForEach(store.ledgers) { l in
                    HStack(spacing: 10) {
                        Button {
                            store.selectLedger(l.id)
                            showLedgerPicker = false
                        } label: {
                            HStack(spacing: 10) {
                                Circle().fill(Color(hex: l.colorHex)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 5) {
                                        Text(l.name).font(.system(size: 15.5, weight: .semibold)).foregroundColor(p.textPrimary)
                                        Text(l.ledgerTypeEnum.shortLabel)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(Color(hex: l.colorHex))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color(hex: l.colorHex).opacity(0.14))
                                            .clipShape(Capsule())
                                        Text(l.displayModeEnum.shortLabel)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(l.isAllTimeDisplay ? Color(hex: "#D97706") : p.primary)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(l.isAllTimeDisplay ? Color(hex: "#FEF3C7") : p.primarySoft)
                                            .clipShape(Capsule())
                                    }
                                    Text(l.isShared ? "好友共享 · \(l.members.count)人" : (l.description.isEmpty ? "个人账本" : l.description))
                                        .font(.system(size: 12)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if l.ownerId == store.currentUser?.id {
                            Button(l.isAllTimeDisplay ? "切按月" : "切汇总") {
                                Task { await store.toggleLedgerDisplayMode(l) }
                            }
                            .buttonStyle(.borderless)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(p.primary)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(p.primarySoft)
                            .clipShape(Capsule())
                        }
                        if l.id == store.activeLedgerId {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(p.primary)
                        }
                    }
                }
            }
            .navigationTitle("切换账本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("管理多账本") {
                        showLedgerPicker = false
                        onOpenLedgersManager()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var monthPickerSheet: some View {
        let curYear = Calendar.current.component(.year, from: Date())
        let parts = store.selectedMonth.split(separator: "-").compactMap { Int($0) }
        let selY = Binding<Int>(
            get: { parts.count == 2 ? parts[0] : curYear },
            set: { y in
                let m = parts.count == 2 ? parts[1] : Calendar.current.component(.month, from: Date())
                HapticManager.wheelTick(enabled: store.hapticEnabled)
                store.selectMonth(String(format: "%04d-%02d", y, m))
            }
        )
        let selM = Binding<Int>(
            get: { parts.count == 2 ? parts[1] : Calendar.current.component(.month, from: Date()) },
            set: { m in
                let y = parts.count == 2 ? parts[0] : curYear
                HapticManager.wheelTick(enabled: store.hapticEnabled)
                store.selectMonth(String(format: "%04d-%02d", y, m))
            }
        )
        return VStack(spacing: 12) {
            HStack {
                Text("选择月份").font(.system(size: 17, weight: .bold))
                Spacer()
                Button("本月") {
                    store.selectMonth(LuminaFormat.currentYm())
                    showMonthPicker = false
                }
                Button("完成") { showMonthPicker = false }.fontWeight(.bold)
            }
            .padding(.horizontal, 20).padding(.top, 18)

            HStack {
                Picker("年", selection: selY) {
                    ForEach((curYear - 10)...(curYear + 2), id: \.self) { y in Text("\(y)年").tag(y) }
                }.pickerStyle(.wheel)
                Picker("月", selection: selM) {
                    ForEach(1...12, id: \.self) { m in Text("\(m)月").tag(m) }
                }.pickerStyle(.wheel)
            }
            .frame(height: 180)
        }
        .presentationDetents([.height(260)])
    }

    private var searchSheet: some View {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        let results = q.isEmpty ? [] : store.snapshot.transactions.filter { tx in
            let catName = (tx.categoryId.flatMap { catMap[$0]?.name } ?? "").lowercased()
            let note = tx.note.lowercased()
            let amt = LuminaFormat.centsToInput(tx.amountCents)
            return catName.contains(q) || note.contains(q) || amt.contains(q)
        }
        let statRes = results.filter { !$0.excluded }
        let resExp = statRes.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let resInc = statRes.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        return NavigationStack {
            VStack(spacing: 10) {
                TextField("搜索金额、分类名称或备注...", text: $searchQuery)
                    .padding(.horizontal, 14).frame(height: 42)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)

                if !results.isEmpty {
                    HStack {
                        Text("共 \(results.count) 笔").font(.system(size: 12, weight: .semibold)).foregroundColor(.secondary)
                        Spacer()
                        if resExp > 0 {
                            Text("支 \(LuminaFormat.yuan(resExp, hidden: store.hideAmounts))")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundColor(store.themeStyle.palette.expense)
                        }
                        if resInc > 0 {
                            Text("收 \(LuminaFormat.yuan(resInc, hidden: store.hideAmounts))")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundColor(store.themeStyle.palette.income)
                        }
                    }
                    .padding(.horizontal, 18)
                }

                List(results) { tx in
                    transactionRow(tx)
                }
                .listStyle(.plain)
            }
            .navigationTitle("搜索账单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { showSearch = false } }
            }
        }
        .presentationDetents([.large])
    }
}

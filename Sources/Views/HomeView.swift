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

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var accMap: [String: Account] {
        Dictionary(uniqueKeysWithValues: store.snapshot.accounts.map { ($0.id, $0) })
    }

    private var monthTxs: [LedgerTransaction] {
        store.snapshot.transactions
            .filter { LuminaFormat.ym(fromMs: $0.occurredAt) == store.selectedMonth }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    private var monthExpense: Int64 {
        monthTxs.filter { $0.txType == .expense }.reduce(0) { $0 + $1.amountCents + $1.feeCents }
    }

    private var monthIncome: Int64 {
        monthTxs.filter { $0.txType == .income }.reduce(0) { $0 + $1.amountCents }
    }

    private var trendPoints: [TrendDataPoint] {
        let days = LuminaFormat.daysInMonth(store.selectedMonth)
        var daily = Array(repeating: 0.0, count: days)
        let cal = Calendar.current
        for tx in monthTxs {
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
                pts.append(TrendDataPoint(xFraction: Double(i) / Double(max(1, days - 1)), value: max(0, running)))
            }
            return pts
        }
        return (0..<days).compactMap { i in
            daily[i] > 0 ? TrendDataPoint(xFraction: Double(i) / Double(max(1, days - 1)), value: daily[i]) : nil
        }
    }

    private var breakdownRows: [(name: String, cents: Int64, pct: Double, color: Color)] {
        let p = store.themeStyle.palette
        var sums: [String: Int64] = [:]
        for tx in monthTxs where tx.txType == .expense {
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
            let dayAll = monthTxs.filter { LuminaFormat.ymd(fromMs: $0.occurredAt) == dk }
            let exp = dayAll.filter { $0.txType == .expense }.reduce(0) { $0 + $1.amountCents + $1.feeCents }
            let inc = dayAll.filter { $0.txType == .income }.reduce(0) { $0 + $1.amountCents }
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
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(p.textMuted)
                            }
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button { showMonthPicker = true } label: {
                                Image(systemName: "calendar")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(p.textPrimary)
                                    .frame(width: 36, height: 36)
                                    .background(p.surface.opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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

                            LavenderAreaTrendChart(points: trendPoints, accent: chartTab == .income ? p.income : p.primary)
                                .frame(height: 112)

                            HStack {
                                let d = LuminaFormat.daysInMonth(store.selectedMonth)
                                ForEach(["1日", "7日", "14日", "21日", "\(d)日"], id: \.self) { lbl in
                                    Text(lbl).font(.system(size: 10.5).monospacedDigit()).foregroundColor(p.textMuted)
                                    if lbl != "\(d)日" { Spacer() }
                                }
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
                                            Text("本月暂无支出分类数据")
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
                                Text("本月暂无收支记录").font(.system(size: 14, weight: .medium)).foregroundColor(p.textSecondary)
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
                await store.syncNow(forceFullPull: false, silent: false)
            }
        }
        .sheet(isPresented: $showLedgerPicker) { ledgerPickerSheet }
        .sheet(isPresented: $showMonthPicker) { monthPickerSheet }
        .sheet(isPresented: $showSearch) { searchSheet }
        .sheet(item: $viewingTx) { tx in txDetailSheet(tx) }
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
                    Text("本月支出").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                    Button { store.toggleHideAmounts() } label: {
                        Image(systemName: store.hideAmounts ? "eye.slash" : "eye")
                            .font(.system(size: 13.5))
                            .foregroundColor(p.textMuted)
                    }
                    Spacer()
                    Text(LuminaFormat.ymDisplay(store.selectedMonth))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(p.textMuted)
                }

                Text(LuminaFormat.yuanSpaced(monthExpense, hidden: store.hideAmounts))
                    .font(.system(size: 31, weight: .bold).monospacedDigit())
                    .foregroundColor(p.textPrimary)

                HStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("本月收入").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                        Text(LuminaFormat.yuanSpaced(monthIncome, hidden: store.hideAmounts))
                            .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("结余").font(.system(size: 11.5)).foregroundColor(p.textMuted)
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
        let amtColor = tx.txType == .income ? p.income : (tx.txType == .transfer ? p.textSecondary : p.expense)
        let prefix = tx.txType == .income ? "+" : (tx.txType == .expense ? "-" : "")

        Button {
            viewingTx = tx
        } label: {
            HStack(spacing: 12) {
                CategoryIconBadge(iconKey: iconKey, color: color, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { onEditTransaction(tx) } label: { Label("编辑账单", systemImage: "pencil") }
            Button(role: .destructive) { store.deleteTransaction(tx.id) } label: { Label("删除账单", systemImage: "trash") }
        }
    }

    private func txDetailSheet(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        let acc = accMap[tx.accountId]
        let targetAcc = tx.targetAccountId.flatMap { accMap[$0] }
        let color = tx.txType == .transfer ? p.transfer : (cat.map { Color(hex: $0.colorHex) } ?? p.primary)
        let iconKey = tx.txType == .transfer ? "swap_horiz" : (cat?.iconKey ?? "settings")
        return VStack(spacing: 16) {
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
            detailRow("备注说明", tx.note.isEmpty ? "无备注" : tx.note)
            Spacer()
            HStack(spacing: 12) {
                Button {
                    viewingTx = nil
                    store.deleteTransaction(tx.id)
                } label: {
                    Text("删除")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(p.expense)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(p.expenseSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                Button {
                    viewingTx = nil
                    onEditTransaction(tx)
                } label: {
                    Text("编辑账单")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(p.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .padding(22)
        .presentationDetents([.height(340)])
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
                    Button {
                        store.selectLedger(l.id)
                        showLedgerPicker = false
                    } label: {
                        HStack {
                            Circle().fill(Color(hex: l.colorHex)).frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.name).font(.system(size: 15.5, weight: .semibold)).foregroundColor(p.textPrimary)
                                Text(l.isShared ? "好友共享 · \(l.members.count)人" : "个人账本")
                                    .font(.system(size: 12)).foregroundColor(p.textMuted)
                            }
                            Spacer()
                            if l.id == store.activeLedgerId {
                                Text("当前").font(.system(size: 12, weight: .bold)).foregroundColor(p.primary)
                            }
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
        return NavigationStack {
            VStack(spacing: 10) {
                TextField("搜索金额、分类名称或备注...", text: $searchQuery)
                    .padding(.horizontal, 14).frame(height: 42)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)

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

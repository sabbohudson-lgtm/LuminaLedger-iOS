import SwiftUI

// MARK: - 1. 账单统计（按月/按年 + 环图 + 分类排行 + Top5 大额账单）

struct BillStatisticsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onEditTransaction: (LedgerTransaction) -> Void

    @State private var isYearMode = false
    @State private var targetYm = LuminaFormat.currentYm()
    @State private var targetYear = Calendar.current.component(.year, from: Date())
    @State private var focusType: TransactionType = .expense

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var periodTxs: [LedgerTransaction] {
        store.snapshot.transactions.filter { tx in
            guard !tx.excluded else { return false }
            let ym = LuminaFormat.ym(fromMs: tx.occurredAt)
            return isYearMode ? ym.hasPrefix("\(targetYear)-") : ym == targetYm
        }
    }

    private var focusedTxs: [LedgerTransaction] {
        periodTxs.filter { $0.txType == focusType }
    }

    private var focusedTotal: Int64 {
        focusedTxs.reduce(Int64(0)) { $0 + $1.amountCents + (focusType == .expense ? $1.feeCents : 0) }
    }

    private var rankings: [(name: String, iconKey: String, color: Color, cents: Int64, count: Int, pct: Double)] {
        let p = store.themeStyle.palette
        let grouped = Dictionary(grouping: focusedTxs, by: { $0.categoryId ?? "__other" })
        let total = max(1.0, Double(focusedTotal))
        return grouped.map { (cid, list) in
            let cat = catMap[cid]
            let sum = list.reduce(Int64(0)) { $0 + $1.amountCents + (focusType == .expense ? $1.feeCents : 0) }
            let col = cat.map { Color(hex: $0.colorHex) } ?? p.primary
            return (cat?.name ?? "其他", cat?.iconKey ?? "settings", col, sum, list.count, Double(sum) / total * 100.0)
        }.sorted { $0.cents > $1.cents }
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        HStack {
                            HStack(spacing: 8) {
                                Button { if isYearMode { targetYear -= 1 } else { targetYm = LuminaFormat.shiftYm(targetYm, byMonths: -1) } } label: { Image(systemName: "chevron.left") }
                                Text(isYearMode ? "\(targetYear)年" : LuminaFormat.ymDisplay(targetYm)).fontWeight(.bold).monospacedDigit()
                                Button { if isYearMode { targetYear += 1 } else { targetYm = LuminaFormat.shiftYm(targetYm, byMonths: 1) } } label: { Image(systemName: "chevron.right") }
                            }
                            Spacer()
                            Picker("", selection: $focusType) {
                                Text("支出").tag(TransactionType.expense)
                                Text("收入").tag(TransactionType.income)
                            }.pickerStyle(.segmented).frame(width: 130)
                        }

                        LuminaCard(cornerRadius: 22, padding: 18) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(focusType == .expense ? "本期总支出" : "本期总收入").font(.system(size: 12.5)).foregroundColor(p.textMuted)
                                Text(LuminaFormat.yuanSpaced(focusedTotal, hidden: store.hideAmounts))
                                    .font(.system(size: 28, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                                Text("共 \(focusedTxs.count) 笔").font(.system(size: 12.5)).foregroundColor(p.primary)
                            }
                        }

                        LuminaCard(cornerRadius: 22, padding: 16) {
                            VStack(spacing: 14) {
                                Text("\(focusType.label)分类排行").font(.system(size: 15.5, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
                                if rankings.isEmpty {
                                    Text("本期暂无数据").font(.system(size: 13)).foregroundColor(p.textMuted).padding(.vertical, 16)
                                } else {
                                    LuminousDonutChart(
                                        segments: rankings.prefix(6).map { DonutSegment(name: $0.name, value: Double($0.cents), color: $0.color) },
                                        centerLabel: "共 \(rankings.count) 类",
                                        centerValue: LuminaFormat.yuanCompact(focusedTotal, hidden: store.hideAmounts),
                                        size: 132,
                                        primaryColor: p.primary
                                    )
                                    ForEach(Array(rankings.enumerated()), id: \.offset) { _, r in
                                        VStack(spacing: 5) {
                                            HStack {
                                                CategoryIconBadge(iconKey: r.iconKey, color: r.color, size: 32)
                                                Text(r.name).font(.system(size: 14, weight: .medium))
                                                Text("\(r.count)笔").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                                Spacer()
                                                Text(String(format: "%.1f%%", r.pct)).font(.system(size: 12).monospacedDigit()).foregroundColor(p.textMuted)
                                                Text(LuminaFormat.yuan(r.cents, hidden: store.hideAmounts)).font(.system(size: 14, weight: .semibold).monospacedDigit())
                                            }
                                            GeometryReader { geo in
                                                ZStack(alignment: .leading) {
                                                    Capsule().fill(p.surfaceElevated)
                                                    Capsule().fill(r.color).frame(width: geo.size.width * CGFloat(r.pct / 100.0))
                                                }
                                            }.frame(height: 5)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("账单统计")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("返回") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isYearMode ? "切按月" : "切按年") { isYearMode.toggle() }
                }
            }
            .onAppear { targetYm = store.selectedMonth }
        }
    }
}

// MARK: - 2. 账单日历 + 奶茶日历（日历格子直接展示奶茶店与饮品备注！）

struct BillCalendarView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onEditTransaction: (LedgerTransaction) -> Void
    let onQuickAddForDate: (Date, Bool) -> Void

    @State private var ym = LuminaFormat.currentYm()
    @State private var selectedDay = LuminaFormat.todayYmd()
    @State private var calendarMode = 0 // 0 = 账单日历, 1 = 奶茶日历
    @State private var viewingTx: LedgerTransaction? = nil
    @State private var pendingDeleteTx: LedgerTransaction? = nil

    private var isMilkTea: Bool { calendarMode == 1 }
    private let milkTeaAccent = Color(hex: "#C67D3B")
    private let milkTeaSoft = Color(hex: "#FFF3E4")
    private let milkTeaBorder = Color(hex: "#F3DFC6")

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var monthTxs: [LedgerTransaction] {
        store.snapshot.transactions.filter { LuminaFormat.ym(fromMs: $0.occurredAt) == ym }
    }

    private var milkTeaMonthTxs: [LedgerTransaction] {
        monthTxs.filter { LuminaFormat.isMilkTeaTransaction($0, category: $0.categoryId.flatMap { catMap[$0] }) }
    }

    private var milkTeaByDate: [String: [LedgerTransaction]] {
        Dictionary(grouping: milkTeaMonthTxs, by: { LuminaFormat.ymd(fromMs: $0.occurredAt) })
    }

    private var selectedDayTxs: [LedgerTransaction] {
        if isMilkTea {
            return (milkTeaByDate[selectedDay] ?? []).sorted { $0.occurredAt > $1.occurredAt }
        }
        return monthTxs.filter { LuminaFormat.ymd(fromMs: $0.occurredAt) == selectedDay }.sorted { $0.occurredAt > $1.occurredAt }
    }

    private var gridCells: [Int?] {
        let firstDate = LuminaFormat.date(fromYmd: "\(ym)-01")
        let wd = Calendar.current.component(.weekday, from: firstDate) // 1=Sun, 2=Mon..7=Sat
        let monOffset = (wd + 5) % 7
        let days = LuminaFormat.daysInMonth(ym)
        var arr: [Int?] = Array(repeating: nil, count: monOffset)
        for d in 1...days { arr.append(d) }
        while arr.count % 7 != 0 { arr.append(nil) }
        return arr
    }

    var body: some View {
        let p = store.themeStyle.palette
        let mtSpend = milkTeaMonthTxs.filter { !$0.excluded }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }

        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        // 账单日历 / 奶茶日历 分段切换
                        HStack(spacing: 6) {
                            calModeBtn("账单日历", symbol: "calendar", mode: 0, accent: p.primary)
                            calModeBtn("奶茶日历", symbol: "cup.and.saucer", mode: 1, accent: milkTeaAccent)
                        }
                        .padding(4)
                        .background(p.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.cardBorder, lineWidth: 1))

                        if isMilkTea {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(milkTeaAccent.opacity(0.14))
                                    Image(systemName: "cup.and.saucer.fill").foregroundColor(milkTeaAccent).font(.system(size: 20))
                                }.frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("本月已喝 \(milkTeaMonthTxs.count) 杯 · \(milkTeaByDate.count) 天")
                                        .font(.system(size: 15, weight: .bold)).foregroundColor(p.textPrimary)
                                    Text("记账备注填奶茶店和饮品名，自动显示在日历中")
                                        .font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Text(LuminaFormat.yuan(mtSpend, hidden: store.hideAmounts))
                                    .font(.system(size: 15.5, weight: .bold).monospacedDigit()).foregroundColor(milkTeaAccent)
                            }
                            .padding(14)
                            .background(LinearGradient(colors: [.white, milkTeaSoft], startPoint: .leading, endPoint: .trailing))
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(milkTeaBorder, lineWidth: 1))
                        }

                        // Calendar Grid Card
                        LuminaCard(cornerRadius: 22, padding: 12) {
                            VStack(spacing: 8) {
                                HStack {
                                    ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { w in
                                        Text(w).font(.system(size: 12)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                                    }
                                }
                                let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
                                LazyVGrid(columns: cols, spacing: 4) {
                                    ForEach(Array(gridCells.enumerated()), id: \.offset) { _, dayNum in
                                        if let d = dayNum {
                                            let dateKey = String(format: "%@-%02d", ym, d)
                                            let isSel = dateKey == selectedDay
                                            dayCell(dayNum: d, dateKey: dateKey, selected: isSel)
                                        } else {
                                            Color.clear.frame(height: isMilkTea ? 62 : 48)
                                        }
                                    }
                                }
                            }
                        }

                        // Selected Day Details
                        LuminaCard(cornerRadius: 22, padding: 16) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(isMilkTea ? "\(selectedDay) 奶茶记录 (\(selectedDayTxs.count)杯)" : "\(selectedDay) 明细 (\(selectedDayTxs.count)笔)")
                                        .font(.system(size: 14.5, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                                    Spacer()
                                    Button(isMilkTea ? "+ 记一杯" : "+ 记一笔") {
                                        onQuickAddForDate(LuminaFormat.date(fromYmd: selectedDay), isMilkTea)
                                    }
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(isMilkTea ? milkTeaAccent : p.primary)
                                }
                                if selectedDayTxs.isEmpty {
                                    Text(isMilkTea ? "这一天没有喝奶茶，点右上角「+ 记一杯」记录吧" : "当日无收支记录")
                                        .font(.system(size: 13)).foregroundColor(p.textMuted).padding(.vertical, 8)
                                } else {
                                    ForEach(selectedDayTxs) { tx in
                                        calendarDayTxRow(tx)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(isMilkTea ? "奶茶日历" : "账单日历")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("返回") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 6) {
                        Button { ym = LuminaFormat.shiftYm(ym, byMonths: -1); selectedDay = "\(ym)-01" } label: { Image(systemName: "chevron.left") }
                        Text(LuminaFormat.ymDisplay(ym)).font(.system(size: 13.5, weight: .bold))
                        Button { ym = LuminaFormat.shiftYm(ym, byMonths: 1); selectedDay = "\(ym)-01" } label: { Image(systemName: "chevron.right") }
                    }
                }
            }
            .onAppear {
                ym = store.selectedMonth
                selectedDay = ym == LuminaFormat.currentYm() ? LuminaFormat.todayYmd() : "\(ym)-01"
            }
            .sheet(item: $viewingTx) { tx in calendarTxDetailSheet(tx) }
            .alert("确认删除这条账单？", isPresented: Binding(
                get: { pendingDeleteTx != nil },
                set: { if !$0 { pendingDeleteTx = nil } }
            )) {
                Button("取消", role: .cancel) { pendingDeleteTx = nil }
                Button("确认删除", role: .destructive) {
                    if let tx = pendingDeleteTx { store.deleteTransaction(tx.id) }
                    pendingDeleteTx = nil
                }
            } message: {
                Text("删除后无法恢复，确定要继续吗？")
            }
        }
    }

    private func calendarDayTxRow(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    onEditTransaction(tx)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteTx = tx
                }
            ],
            onTap: { viewingTx = tx }
        ) {
            HStack(spacing: 10) {
                CategoryIconBadge(iconKey: isMilkTea ? "local_cafe" : (cat?.iconKey ?? "settings"), color: isMilkTea ? milkTeaAccent : p.primary, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(isMilkTea ? (tx.note.isEmpty ? (cat?.name ?? "奶茶") : tx.note) : (tx.note.isEmpty ? (cat?.name ?? tx.txType.label) : "\(cat?.name ?? tx.txType.label) · \(tx.note)"))
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary).lineLimit(2)
                        if tx.isPendingFutureEntry {
                            Text("待入账").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#3B82F6"))
                                .padding(.horizontal, 5).padding(.vertical, 1).background(Color(hex: "#E8F1FF")).clipShape(Capsule())
                        }
                        if tx.excluded {
                            Text("不入账").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#64748B"))
                                .padding(.horizontal, 5).padding(.vertical, 1).background(Color(hex: "#F1F5F9")).clipShape(Capsule())
                        }
                        if tx.reimbursable {
                            Text("待报销").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#D97706"))
                                .padding(.horizontal, 5).padding(.vertical, 1).background(Color(hex: "#FEF3C7")).clipShape(Capsule())
                        } else if tx.isReimbursed {
                            Text("已报销").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#16A37A"))
                                .padding(.horizontal, 5).padding(.vertical, 1).background(Color(hex: "#E4F6EE")).clipShape(Capsule())
                        }
                    }
                    Text(LuminaFormat.dotDateHour(fromMs: tx.occurredAt))
                        .font(.system(size: 11).monospacedDigit()).foregroundColor(p.textMuted)
                }
                Spacer()
                Text(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))
                    .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                    .foregroundColor(tx.excluded ? p.textMuted : (tx.txType == .income ? p.income : p.textPrimary))
            }
            .padding(.vertical, 5)
            .background(p.surface)
        }
    }

    private func calendarTxDetailSheet(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                CategoryIconBadge(iconKey: cat?.iconKey ?? "settings", color: cat.map { Color(hex: $0.colorHex) } ?? p.primary, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cat?.name ?? tx.txType.label).font(.system(size: 16, weight: .bold)).foregroundColor(p.textPrimary)
                    Text(LuminaFormat.dotDateHour(fromMs: tx.occurredAt)).font(.system(size: 12).monospacedDigit()).foregroundColor(p.textMuted)
                }
                Spacer()
                Text(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundColor(tx.txType == .income ? p.income : p.expense)
            }
            Divider()
            if !tx.note.isEmpty {
                HStack { Text("备注").foregroundColor(p.textMuted); Spacer(); Text(tx.note).foregroundColor(p.textPrimary) }
            }
            HStack { Text("状态").foregroundColor(p.textMuted); Spacer(); Text(tx.isPendingFutureEntry ? "待入账" : (tx.excluded ? "不入账" : "已入账")) }
            if tx.reimbursable || tx.isReimbursed {
                HStack { Text("报销").foregroundColor(p.textMuted); Spacer(); Text(tx.isReimbursed ? "已报销" : "待报销").foregroundColor(tx.isReimbursed ? Color(hex: "#16A37A") : Color(hex: "#D97706")) }
            }
            Spacer(minLength: 6)
            DetailActionFooter(
                deleteTitle: "确认删除这条账单？",
                deleteMessage: "删除后无法恢复，确定要继续吗？",
                reimburseLabel: tx.reimbursable ? "已报销" : nil,
                onReimburse: tx.reimbursable ? { excludeFromStats in
                    store.markTransactionReimbursed(tx.id, excludeFromStats: excludeFromStats)
                    viewingTx = nil
                } : nil,
                onDelete: {
                    store.deleteTransaction(tx.id)
                    viewingTx = nil
                },
                onEdit: {
                    viewingTx = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        onEditTransaction(tx)
                    }
                }
            )
        }
        .padding(20)
        .presentationDetents([.height(320)])
    }

    private func calModeBtn(_ title: String, symbol: String, mode: Int, accent: Color) -> some View {
        let active = calendarMode == mode
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            calendarMode = mode
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 13))
                Text(title).font(.system(size: 13.5, weight: active ? .bold : .medium))
            }
            .foregroundColor(active ? .white : store.themeStyle.palette.textSecondary)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(active ? accent : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    @ViewBuilder
    private func dayCell(dayNum: Int, dateKey: String, selected: Bool) -> some View {
        let p = store.themeStyle.palette
        if isMilkTea {
            let cups = milkTeaByDate[dateKey] ?? []
            let hasCup = !cups.isEmpty
            let noteText: String = {
                guard let first = cups.first else { return "" }
                let base = first.note.trimmingCharacters(in: .whitespaces).isEmpty ? (first.categoryId.flatMap { catMap[$0]?.name } ?? "奶茶") : first.note
                return cups.count > 1 ? "\(base) ×\(cups.count)" : base
            }()
            Button { selectedDay = dateKey } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        Text("\(dayNum)").font(.system(size: 11.5, weight: selected || hasCup ? .bold : .medium).monospacedDigit())
                            .foregroundColor(selected ? .white : p.textPrimary)
                        if hasCup {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 8))
                                .foregroundColor(selected ? .white.opacity(0.9) : milkTeaAccent)
                        }
                    }
                    if hasCup {
                        Text(noteText)
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundColor(selected ? .white : Color(hex: "#7B4D22"))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(3)
                .frame(maxWidth: .infinity).frame(height: 62)
                .background(selected ? milkTeaAccent : (hasCup ? milkTeaSoft : Color.clear))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(hasCup && !selected ? milkTeaBorder : .clear, lineWidth: 0.8))
            }.buttonStyle(.plain)
        } else {
            let dayTxs = monthTxs.filter { !$0.excluded && LuminaFormat.ymd(fromMs: $0.occurredAt) == dateKey }
            let exp = dayTxs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
            let inc = dayTxs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
            Button { selectedDay = dateKey } label: {
                VStack(spacing: 2) {
                    Text("\(dayNum)").font(.system(size: 13, weight: selected ? .bold : .medium).monospacedDigit())
                        .foregroundColor(selected ? .white : p.textPrimary)
                    if exp > 0 {
                        Text("-\(exp / 100)").font(.system(size: 9).monospacedDigit())
                            .foregroundColor(selected ? .white.opacity(0.9) : p.expense).lineLimit(1)
                    } else if inc > 0 {
                        Text("+\(inc / 100)").font(.system(size: 9).monospacedDigit())
                            .foregroundColor(selected ? .white.opacity(0.9) : p.income).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(selected ? p.primary : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }.buttonStyle(.plain)
        }
    }
}

// MARK: - 3. 分类管理（76 图标库 + 开关启停 + 「其他」固定置底）

struct CategoryManagerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "EXPENSE"
    @State private var editorBox: EditorBox<Category>? = nil
    @State private var pendingDeleteCat: Category? = nil

    private var list: [Category] {
        store.snapshot.categories.filter { $0.kind == kind }.sortedWithOtherLast()
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            VStack(spacing: 10) {
                Picker("", selection: $kind) {
                    Text("支出分类").tag("EXPENSE")
                    Text("收入分类").tag("INCOME")
                }.pickerStyle(.segmented).padding(.horizontal, 16)

                List {
                    ForEach(list) { cat in
                        HStack(spacing: 12) {
                            Button {
                                editorBox = EditorBox(item: cat)
                            } label: {
                                HStack(spacing: 12) {
                                    CategoryIconBadge(iconKey: cat.iconKey, color: Color(hex: cat.colorHex), size: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(cat.name)
                                                .fontWeight(.semibold)
                                                .foregroundColor(.primary)
                                            if cat.isOtherCategory {
                                                Text("固定置底").font(.caption2).foregroundColor(.secondary)
                                            }
                                        }
                                        Text(cat.enabled ? "已启用" : "已隐藏").font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !cat.isOtherCategory {
                                Toggle("", isOn: Binding(
                                    get: { cat.enabled },
                                    set: { store.toggleCategoryEnabled(cat, enabled: $0) }
                                ))
                                .labelsHidden()
                                .fixedSize()
                                .tint(p.primary)
                            }
                        }
                        .swipeActions {
                            if !cat.isOtherCategory && list.count > 1 {
                                Button("删除", role: .destructive) { pendingDeleteCat = cat }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("分类管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("返回") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") } }
            }
            .sheet(item: $editorBox) { box in CategoryEditorSheet(editing: box.item, defaultKind: kind) }
            .alert("确认删除该分类？", isPresented: Binding(
                get: { pendingDeleteCat != nil },
                set: { if !$0 { pendingDeleteCat = nil } }
            )) {
                Button("取消", role: .cancel) { pendingDeleteCat = nil }
                Button("确认删除", role: .destructive) {
                    if let c = pendingDeleteCat { store.deleteCategory(c.id) }
                    pendingDeleteCat = nil
                }
            } message: {
                Text("删除后该分类将从分类列表中移除。")
            }
        }
    }
}

private struct CategoryEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: Category?
    let defaultKind: String

    @State private var name: String
    @State private var kind: String
    @State private var iconKey: String
    @State private var colorHex: String
    @State private var selectedGroup = "全部"

    init(editing: Category?, defaultKind: String) {
        self.editing = editing
        self.defaultKind = defaultKind
        if let e = editing {
            _name = State(initialValue: e.name)
            _kind = State(initialValue: e.kind)
            _iconKey = State(initialValue: e.iconKey)
            _colorHex = State(initialValue: e.colorHex)
        } else {
            _name = State(initialValue: "")
            _kind = State(initialValue: defaultKind)
            _iconKey = State(initialValue: "restaurant")
            _colorHex = State(initialValue: "#8B8AF8")
        }
    }

    private var filteredIcons: [CategoryIconOption] {
        selectedGroup == "全部" ? CategoryIconLibrary.options : CategoryIconLibrary.options.filter { $0.group == selectedGroup }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("分类信息") {
                    Picker("类型", selection: $kind) {
                        Text("支出").tag("EXPENSE")
                        Text("收入").tag("INCOME")
                    }.pickerStyle(.segmented)
                    TextField("分类名称", text: $name)
                }
                Section("配色") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(CategoryIconLibrary.colorHexOptions, id: \.self) { hex in
                                Circle().fill(Color(hex: hex)).frame(width: 28, height: 28)
                                    .overlay(Circle().stroke(colorHex == hex ? Color.primary : .clear, lineWidth: 2))
                                    .onTapGesture { colorHex = hex }
                            }
                        }.padding(.vertical, 4)
                    }
                }
                Section("精选线稿图标") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CategoryIconLibrary.groups, id: \.self) { grp in
                                Button(grp) { selectedGroup = grp }
                                    .font(.caption)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(selectedGroup == grp ? store.themeStyle.palette.primary : Color(.secondarySystemBackground))
                                    .foregroundColor(selectedGroup == grp ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(filteredIcons) { opt in
                            let sel = opt.key == iconKey
                            Button {
                                iconKey = opt.key
                                if name.isEmpty { name = opt.label }
                            } label: {
                                VStack(spacing: 4) {
                                    ZStack {
                                        Circle().fill(sel ? Color(hex: colorHex).opacity(0.18) : Color(hex: "#F3F4F6"))
                                        Image(systemName: opt.symbol).foregroundColor(sel ? Color(hex: colorHex) : Color(hex: "#4A4E57"))
                                    }.frame(width: 44, height: 44)
                                    Text(opt.label).font(.caption2).foregroundColor(sel ? Color(hex: colorHex) : .secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                    }.padding(.vertical, 6)
                }
            }
            .navigationTitle(editing != nil ? "编辑分类" : "新增分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        store.saveCategory(Category(
                            id: editing?.id ?? "",
                            ledgerId: store.activeLedgerId,
                            name: name,
                            kind: kind,
                            iconKey: iconKey,
                            colorHex: colorHex,
                            isSystem: editing?.isSystem ?? 0,
                            isEnabled: editing?.isEnabled ?? 1,
                            sortOrder: editing?.sortOrder ?? 0
                        ))
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
        }
    }
}

// MARK: - 4. 多账本与好友共享管理

struct LedgersAndFriendsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var initialTab: Int = 0

    @State private var tab = 0
    @State private var ledgerEditorBox: EditorBox<LedgerBook>? = nil
    @State private var pendingDeleteLedger: LedgerBook? = nil
    @State private var pendingRemoveFriend: FriendItem? = nil
    @State private var sharingLedger: LedgerBook? = nil
    @State private var friendUsername = ""

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            VStack(spacing: 10) {
                Picker("", selection: $tab) {
                    Text("多账本 (\(store.ledgers.count))").tag(0)
                    Text("我的好友 (\(store.friendsState.friends.count))").tag(1)
                }.pickerStyle(.segmented).padding(.horizontal, 16)

                if tab == 0 {
                    List {
                        ForEach(store.ledgers) { l in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Circle().fill(Color(hex: l.colorHex)).frame(width: 10, height: 10)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 5) {
                                            Text(l.name).font(.system(size: 16, weight: .bold))
                                            if l.id == store.activeLedgerId {
                                                Text("当前").font(.caption2).foregroundColor(p.primary)
                                                    .padding(.horizontal, 6).padding(.vertical, 2).background(p.primarySoft).clipShape(Capsule())
                                            }
                                            Text(l.ledgerTypeEnum.shortLabel)
                                                .font(.caption2).foregroundColor(Color(hex: l.colorHex))
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(Color(hex: l.colorHex).opacity(0.14)).clipShape(Capsule())
                                            Text(l.displayModeEnum.shortLabel)
                                                .font(.caption2).foregroundColor(l.isAllTimeDisplay ? Color(hex: "#D97706") : p.primary)
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(l.isAllTimeDisplay ? Color(hex: "#FEF3C7") : p.primarySoft).clipShape(Capsule())
                                            if l.isShared {
                                                Text("共享").font(.caption2).foregroundColor(p.income)
                                                    .padding(.horizontal, 6).padding(.vertical, 2).background(p.incomeSoft).clipShape(Capsule())
                                            }
                                        }
                                        Text("\(l.members.count) 位成员 · \(l.description.isEmpty ? "点击切换" : l.description)")
                                            .font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    store.selectLedger(l.id)
                                    store.showToast("已切换至 \(l.name)")
                                }

                                if l.ownerId == store.currentUser?.id {
                                    HStack(spacing: 14) {
                                        Button("共享给好友") { sharingLedger = l }
                                            .buttonStyle(.borderless)
                                            .font(.caption).foregroundColor(p.primary)
                                        Button(l.isAllTimeDisplay ? "切按月" : "切汇总") {
                                            Task { await store.toggleLedgerDisplayMode(l) }
                                        }
                                        .buttonStyle(.borderless)
                                        .font(.caption).foregroundColor(Color(hex: "#D97706"))
                                        Button("编辑") {
                                            ledgerEditorBox = EditorBox(item: l)
                                        }
                                        .buttonStyle(.borderless)
                                        .font(.caption).foregroundColor(.secondary)
                                        if store.ledgers.count > 1 {
                                            Button("删除", role: .destructive) {
                                                pendingDeleteLedger = l
                                            }
                                            .buttonStyle(.borderless)
                                            .font(.caption)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } else {
                    List {
                        Section("通过账号添加好友") {
                            HStack {
                                TextField("输入好友账号", text: $friendUsername)
                                    .textInputAutocapitalization(.characters)
                                Button("添加") {
                                    let u = friendUsername.trimmingCharacters(in: .whitespaces).uppercased()
                                    guard !u.isEmpty else { return }
                                    Task { await store.sendFriendRequest(u); friendUsername = "" }
                                }
                                .buttonStyle(.borderless)
                                .fontWeight(.bold)
                            }
                        }
                        if !store.friendsState.incoming.isEmpty {
                            Section("新的好友申请") {
                                ForEach(store.friendsState.incoming) { req in
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(req.displayName).fontWeight(.semibold)
                                            Text("@\(req.username)").font(.caption).foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        Button("拒绝", role: .destructive) { Task { await store.respondFriendRequest(friendshipId: req.friendshipId, accept: false) } }
                                            .buttonStyle(.borderless)
                                        Button("同意") { Task { await store.respondFriendRequest(friendshipId: req.friendshipId, accept: true) } }
                                            .buttonStyle(.borderless)
                                            .fontWeight(.bold)
                                    }
                                }
                            }
                        }
                        Section("已添加好友 (\(store.friendsState.friends.count))") {
                            if store.friendsState.friends.isEmpty {
                                Text("还没有好友，添加好友即可共享账本共同记账").font(.caption).foregroundColor(.secondary)
                            }
                            ForEach(store.friendsState.friends) { f in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(f.displayName).fontWeight(.semibold)
                                        Text("@\(f.username)").font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Button("移除", role: .destructive) { pendingRemoveFriend = f }
                                        .buttonStyle(.borderless)
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(tab == 0 ? "多账本管理" : "我的好友")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("返回") { dismiss() } }
                if tab == 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("+ 新建") {
                            ledgerEditorBox = EditorBox(item: nil)
                        }
                    }
                }
            }
            .onAppear {
                tab = initialTab
                Task { await store.refreshFriends() }
            }
            .sheet(item: $ledgerEditorBox) { box in
                LedgerBookEditorSheet(editing: box.item)
            }
            .alert("确认删除账本？", isPresented: Binding(
                get: { pendingDeleteLedger != nil },
                set: { if !$0 { pendingDeleteLedger = nil } }
            )) {
                Button("取消", role: .cancel) { pendingDeleteLedger = nil }
                Button("确认删除", role: .destructive) {
                    if let l = pendingDeleteLedger { Task { await store.deleteLedger(l.id) } }
                    pendingDeleteLedger = nil
                }
            } message: {
                Text("删除后该账本将不可恢复，确定继续吗？")
            }
            .alert("确认移除该好友？", isPresented: Binding(
                get: { pendingRemoveFriend != nil },
                set: { if !$0 { pendingRemoveFriend = nil } }
            )) {
                Button("取消", role: .cancel) { pendingRemoveFriend = nil }
                Button("确认移除", role: .destructive) {
                    if let f = pendingRemoveFriend { Task { await store.removeFriend(f.friendshipId) } }
                    pendingRemoveFriend = nil
                }
            } message: {
                Text("移除后将解除好友关系。")
            }
            .sheet(item: $sharingLedger) { ldg in
                NavigationStack {
                    List(store.friendsState.friends) { f in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(f.displayName).fontWeight(.semibold)
                                Text("@\(f.username)").font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("邀请共记") {
                                Task { await store.shareLedger(ledgerId: ldg.id, friendUserId: f.userId); sharingLedger = nil }
                            }
                            .buttonStyle(.borderless)
                            .fontWeight(.bold)
                        }
                    }
                    .navigationTitle("共享「\(ldg.name)」给好友")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("关闭") { sharingLedger = nil } } }
                }
                .presentationDetents([.medium])
            }
        }
    }
}

private struct LedgerBookEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: LedgerBook?

    @State private var ledgerName: String
    @State private var ledgerDesc: String
    @State private var ledgerType: LedgerType
    @State private var ledgerDisplayMode: LedgerDisplayMode
    @State private var ledgerColorHex: String

    init(editing: LedgerBook?) {
        self.editing = editing
        if let e = editing {
            _ledgerName = State(initialValue: e.name)
            _ledgerDesc = State(initialValue: e.description)
            _ledgerType = State(initialValue: e.ledgerTypeEnum)
            _ledgerDisplayMode = State(initialValue: e.displayModeEnum)
            _ledgerColorHex = State(initialValue: e.colorHex)
        } else {
            _ledgerName = State(initialValue: "")
            _ledgerDesc = State(initialValue: "")
            _ledgerType = State(initialValue: .daily)
            _ledgerDisplayMode = State(initialValue: .monthly)
            _ledgerColorHex = State(initialValue: LedgerType.daily.defaultColorHex)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("账本名称（如 欠款记录、日本旅行）", text: $ledgerName)
                    TextField("描述（选填）", text: $ledgerDesc)
                }
                Section("账本类型") {
                    Picker("类型", selection: $ledgerType) {
                        ForEach(LedgerType.allCases, id: \.self) { t in
                            Text(t.label).tag(t)
                        }
                    }
                    .onChange(of: ledgerType) { newType in
                        if editing == nil {
                            ledgerDisplayMode = newType.defaultDisplayMode
                            ledgerColorHex = newType.defaultColorHex
                        }
                    }
                }
                Section("统计显示方式") {
                    Picker("展示模式", selection: $ledgerDisplayMode) {
                        ForEach(LedgerDisplayMode.allCases, id: \.self) { m in
                            Text(m.label).tag(m)
                        }
                    }.pickerStyle(.segmented)
                    Text(ledgerDisplayMode == .allTime
                         ? "全部汇总显示：不按月份拆开，所有记录统一汇总展示（适合欠款往来、旅行或项目账本）。"
                         : "按月分别显示：按自然月统计收支与预算（适合日常开销账本）。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            .navigationTitle(editing != nil ? "编辑账本" : "新建账本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cleanName = ledgerName.trimmingCharacters(in: .whitespaces)
                        guard !cleanName.isEmpty else { return }
                        dismiss()
                        Task {
                            if let e = editing {
                                await store.renameLedger(
                                    ledgerId: e.id,
                                    name: cleanName,
                                    description: ledgerDesc,
                                    ledgerType: ledgerType.rawValue,
                                    displayMode: ledgerDisplayMode.rawValue,
                                    colorHex: ledgerColorHex
                                )
                            } else {
                                await store.createLedger(
                                    name: cleanName,
                                    description: ledgerDesc,
                                    isShared: false,
                                    colorHex: ledgerColorHex,
                                    ledgerType: ledgerType.rawValue,
                                    displayMode: ledgerDisplayMode.rawValue
                                )
                            }
                        }
                    }.fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

import SwiftUI

struct PlanningView: View {
    @EnvironmentObject var store: AppStore
    let onEditTransaction: (LedgerTransaction) -> Void

    @State private var subTab: Int = 0 // 0 = 智能预算, 1 = 周期账单
    @State private var rangeActive = false
    @State private var showRangeSheet = false
    @State private var rangeStart = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
    @State private var rangeEnd = Date()

    @State private var showBudgetEditor = false
    @State private var budgetIsTotal = true
    @State private var budgetCatId = ""
    @State private var budgetLimitText = ""
    @State private var viewingBudget: Budget? = nil
    @State private var pendingDeleteBudget: Budget? = nil

    @State private var recEditorBox: EditorBox<RecurringBill>? = nil
    @State private var viewingRec: RecurringBill? = nil
    @State private var pendingDeleteRec: RecurringBill? = nil

    @State private var viewingRangeTx: LedgerTransaction? = nil
    @State private var pendingDeleteRangeTx: LedgerTransaction? = nil

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var monthTxs: [LedgerTransaction] {
        store.snapshot.transactions.filter { LuminaFormat.ym(fromMs: $0.occurredAt) == store.selectedMonth }
    }

    private var monthExpense: Int64 {
        monthTxs.filter { !$0.excluded && $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
    }

    private var monthBudgets: [Budget] {
        store.snapshot.budgets.filter { $0.yearMonth == store.selectedMonth }
    }

    private var totalBudget: Budget? {
        monthBudgets.first { $0.categoryId == nil }
    }

    private var categoryBudgets: [Budget] {
        monthBudgets.filter { $0.categoryId != nil }
    }

    private var rangeFilteredTxs: [LedgerTransaction] {
        let s = LuminaFormat.ymd(from: rangeStart)
        let e = LuminaFormat.ymd(from: rangeEnd)
        return store.snapshot.transactions.filter { tx in
            let d = LuminaFormat.ymd(fromMs: tx.occurredAt)
            return d >= s && d <= e
        }
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Header with Month Switcher & Date-Range Filter Icon
                    HStack {
                        Text(rangeActive ? "区间账单" : "统计与规划")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(p.textPrimary)
                        Spacer()
                        if !rangeActive {
                            HStack(spacing: 6) {
                                Button { store.shiftMonth(-1) } label: { Image(systemName: "chevron.left").foregroundColor(p.textPrimary) }
                                Text(LuminaFormat.ymDisplay(store.selectedMonth))
                                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                    .foregroundColor(p.textPrimary)
                                Button { store.shiftMonth(1) } label: { Image(systemName: "chevron.right").foregroundColor(p.textPrimary) }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(p.surface.opacity(0.9))
                            .clipShape(Capsule())
                        }
                        Button { showRangeSheet = true } label: {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 20))
                                .foregroundColor(rangeActive ? .white : p.primary)
                                .frame(width: 36, height: 36)
                                .background(rangeActive ? p.primary : p.primarySoft)
                                .clipShape(Circle())
                        }
                    }
                    .padding(.top, 6)

                    if rangeActive {
                        rangeFilterContent
                    } else {
                        // 2-Tab Segmented Bar
                        HStack(spacing: 6) {
                            segBtn("智能预算", idx: 0)
                            segBtn("周期账单", idx: 1)
                        }
                        .padding(4)
                        .background(p.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.cardBorder, lineWidth: 1))

                        if subTab == 0 {
                            budgetTabContent
                        } else {
                            recurringTabContent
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
        .onAppear {
            Task { await store.syncNow(forceFullPull: false, silent: true) }
        }
        .sheet(isPresented: $showRangeSheet) { rangePickerSheet }
        .sheet(isPresented: $showBudgetEditor) { budgetEditorSheet }
        .sheet(item: $viewingBudget) { b in budgetDetailSheet(b) }
        .sheet(item: $viewingRec) { bill in recurringDetailSheet(bill) }
        .sheet(item: $recEditorBox) { box in RecurringBillEditorSheet(editing: box.item) }
        .sheet(item: $viewingRangeTx) { tx in rangeTxDetailSheet(tx) }
        .alert("确认删除该分类预算？", isPresented: Binding(
            get: { pendingDeleteBudget != nil },
            set: { if !$0 { pendingDeleteBudget = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteBudget = nil }
            Button("确认删除", role: .destructive) {
                if let b = pendingDeleteBudget { store.deleteBudget(b.id) }
                pendingDeleteBudget = nil
            }
        } message: {
            Text("删除后将不再追踪该分类本月预算。")
        }
        .alert("确认删除该周期规则？", isPresented: Binding(
            get: { pendingDeleteRec != nil },
            set: { if !$0 { pendingDeleteRec = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteRec = nil }
            Button("确认删除", role: .destructive) {
                if let bill = pendingDeleteRec { store.deleteRecurringBill(bill.id) }
                pendingDeleteRec = nil
            }
        } message: {
            Text("删除后已生成的历史账单仍会保留，仅停止后续计划。")
        }
        .alert("确认删除这条账单？", isPresented: Binding(
            get: { pendingDeleteRangeTx != nil },
            set: { if !$0 { pendingDeleteRangeTx = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteRangeTx = nil }
            Button("确认删除", role: .destructive) {
                if let tx = pendingDeleteRangeTx { store.deleteTransaction(tx.id) }
                pendingDeleteRangeTx = nil
            }
        } message: {
            Text("删除后无法恢复，确定要继续吗？")
        }
    }

    private func segBtn(_ title: String, idx: Int) -> some View {
        let p = store.themeStyle.palette
        let active = subTab == idx
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            subTab = idx
        } label: {
            Text(title)
                .font(.system(size: 14, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : p.textSecondary)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(active ? AnyShapeStyle(LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.clear))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var budgetTabContent: some View {
        let p = store.themeStyle.palette
        let limit = totalBudget?.limitCents ?? 0
        let remaining = limit - monthExpense
        let isOver = limit > 0 && remaining < 0
        let ratio = limit > 0 ? max(0.0, min(1.0, Double(remaining) / Double(limit))) : 0.68

        return VStack(spacing: 14) {
            // Liquid Wave Total Budget Hero Card
            LuminaCard(cornerRadius: 24, padding: 18) {
                VStack(spacing: 14) {
                    HStack {
                        Text("月度总预算").font(.system(size: 16, weight: .bold)).foregroundColor(p.textPrimary)
                        Spacer()
                        Button(limit > 0 ? "调整总额度" : "设置预算") {
                            budgetIsTotal = true
                            budgetLimitText = limit > 0 ? LuminaFormat.centsToInput(limit) : ""
                            showBudgetEditor = true
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(p.primary)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(p.primarySoft)
                        .clipShape(Capsule())
                    }

                    LiquidWaveBudgetGauge(
                        remainingRatio: ratio,
                        isOverBudget: isOver,
                        centerTitle: limit == 0 ? "未设预算" : (isOver ? "已超支" : "预算剩余"),
                        centerAmount: limit == 0 ? "点击设置" : LuminaFormat.yuanCompact(abs(remaining), hidden: store.hideAmounts),
                        accent: p.primary,
                        size: 154
                    )

                    HStack {
                        VStack(spacing: 3) {
                            Text("总预算").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                            Text(limit > 0 ? LuminaFormat.yuan(limit, hidden: store.hideAmounts) : "未设置")
                                .font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                        }.frame(maxWidth: .infinity)
                        VStack(spacing: 3) {
                            Text("本月已花").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                            Text(LuminaFormat.yuan(monthExpense, hidden: store.hideAmounts))
                                .font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundColor(p.expense)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }

            // Per-Category Budgets
            LuminaCard(cornerRadius: 22, padding: 16) {
                VStack(spacing: 12) {
                    HStack {
                        Text("分类预算").font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                        Spacer()
                        Button("+ 添加分类预算") {
                            budgetIsTotal = false
                            budgetCatId = store.snapshot.categories.first(where: { $0.kind == "EXPENSE" && $0.enabled })?.id ?? ""
                            budgetLimitText = ""
                            showBudgetEditor = true
                        }
                        .font(.system(size: 12.5, weight: .semibold)).foregroundColor(p.primary)
                    }

                    if categoryBudgets.isEmpty {
                        Text("暂未设置分类预算").font(.system(size: 13)).foregroundColor(p.textMuted).padding(.vertical, 12)
                    } else {
                        ForEach(categoryBudgets) { b in
                            categoryBudgetRow(b)
                        }
                    }
                }
            }
        }
    }

    private var recurringTabContent: some View {
        let p = store.themeStyle.palette
        let activeBills = store.snapshot.recurringBills.filter { $0.isActive == 1 && !$0.isCompletedInstallment && !$0.isExpiredByEndDate }
        let fixedExp = activeBills.filter { $0.type == "EXPENSE" }.reduce(Int64(0)) { $0 + $1.amountCents }
        let fixedInc = activeBills.filter { $0.type == "INCOME" }.reduce(Int64(0)) { $0 + $1.amountCents }
        let nowMs = Date.nowMs

        return VStack(spacing: 12) {
            if !store.snapshot.recurringBills.isEmpty {
                LuminaCard(cornerRadius: 20, padding: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("生效规则 \(activeBills.count) / \(store.snapshot.recurringBills.count) 条")
                                .font(.system(size: 12)).foregroundColor(p.textMuted)
                            Text("固定支出 \(LuminaFormat.yuanCompact(fixedExp, hidden: store.hideAmounts))")
                                .font(.system(size: 14.5, weight: .bold).monospacedDigit()).foregroundColor(p.expense)
                        }
                        Spacer()
                        if fixedInc > 0 {
                            VStack(alignment: .trailing, spacing: 3) {
                                Text("固定收入").font(.system(size: 12)).foregroundColor(p.textMuted)
                                Text(LuminaFormat.yuanCompact(fixedInc, hidden: store.hideAmounts))
                                    .font(.system(size: 14.5, weight: .bold).monospacedDigit()).foregroundColor(p.income)
                            }
                        }
                    }
                }
            }

            HStack {
                Text("固定收支与分期规则").font(.system(size: 15, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                Button("+ 新建规则") {
                    recEditorBox = EditorBox(item: nil)
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(p.primary)
                .clipShape(Capsule())
            }

            if store.snapshot.recurringBills.isEmpty {
                LuminaCard(cornerRadius: 20, padding: 28) {
                    Text("还没有周期账单，点击右上角添加房租、工资或分期吧")
                        .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                }
            } else {
                ForEach(store.snapshot.recurringBills) { bill in
                    recurringBillCard(bill, nowMs: nowMs)
                }
            }
        }
    }

    private var rangeFilterContent: some View {
        let p = store.themeStyle.palette
        let statRange = rangeFilteredTxs.filter { !$0.excluded }
        let exp = statRange.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let inc = statRange.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        return VStack(spacing: 12) {
            LuminaCard(cornerRadius: 20, padding: 16) {
                VStack(spacing: 10) {
                    HStack {
                        Text("\(LuminaFormat.ymd(from: rangeStart)) 至 \(LuminaFormat.ymd(from: rangeEnd))")
                            .font(.system(size: 13.5, weight: .bold).monospacedDigit()).foregroundColor(p.primary)
                        Spacer()
                        Button("退出筛选") { rangeActive = false }.font(.system(size: 12.5)).foregroundColor(p.expense)
                    }
                    HStack {
                        VStack {
                            Text("区间支出").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                            Text(LuminaFormat.yuan(exp, hidden: store.hideAmounts)).font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundColor(p.expense)
                        }.frame(maxWidth: .infinity)
                        VStack {
                            Text("区间收入").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                            Text(LuminaFormat.yuan(inc, hidden: store.hideAmounts)).font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundColor(p.income)
                        }.frame(maxWidth: .infinity)
                        VStack {
                            Text("笔数").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                            Text("\(rangeFilteredTxs.count) 笔").font(.system(size: 15, weight: .bold).monospacedDigit())
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
            ForEach(rangeFilteredTxs) { tx in
                rangeTxRow(tx)
            }
        }
    }

    private func categoryBudgetRow(_ b: Budget) -> some View {
        let p = store.themeStyle.palette
        let cat = b.categoryId.flatMap { catMap[$0] }
        let spent = monthTxs.filter { !$0.excluded && $0.txType == .expense && $0.categoryId == b.categoryId }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let pct = b.limitCents > 0 ? min(1.0, Double(spent) / Double(b.limitCents)) : 0
        let color = cat.map { Color(hex: $0.colorHex) } ?? p.primary
        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    budgetIsTotal = false
                    budgetCatId = b.categoryId ?? ""
                    budgetLimitText = LuminaFormat.centsToInput(b.limitCents)
                    showBudgetEditor = true
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteBudget = b
                }
            ],
            onTap: { viewingBudget = b }
        ) {
            VStack(spacing: 6) {
                HStack {
                    CategoryIconBadge(iconKey: cat?.iconKey ?? "settings", color: color, size: 32)
                    Text(cat?.name ?? "分类").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                    Spacer()
                    Text("\(LuminaFormat.yuanCompact(spent, hidden: store.hideAmounts)) / \(LuminaFormat.yuanCompact(b.limitCents, hidden: store.hideAmounts))")
                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(spent > b.limitCents ? p.expense : p.textSecondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.surfaceElevated)
                        Capsule().fill(spent > b.limitCents ? p.expense : color)
                            .frame(width: geo.size.width * CGFloat(pct))
                    }
                }
                .frame(height: 6)
            }
            .padding(.vertical, 4)
            .background(p.surface)
        }
    }

    private func recurringBillCard(_ bill: RecurringBill, nowMs: Int64) -> some View {
        let p = store.themeStyle.palette
        let isEnded = bill.isCompletedInstallment || bill.isExpiredByEndDate
        let statusTuple: (String, Color, Color) = {
            if bill.isCompletedInstallment { return ("已还清", Color(hex: "#16A37A"), Color(hex: "#E4F6EE")) }
            if bill.isExpiredByEndDate { return ("已截止", Color(hex: "#64748B"), Color(hex: "#F1F5F9")) }
            if bill.isActive == 0 { return ("已暂停", Color(hex: "#64748B"), Color(hex: "#F1F5F9")) }
            if bill.nextRunAt <= nowMs { return ("已到期", Color(hex: "#D97706"), Color(hex: "#FEF3C7")) }
            return bill.autoPost == 1
                ? ("自动入账", p.primary, p.primarySoft)
                : ("手动确认", Color(hex: "#5A8BE8"), Color(hex: "#E7F1FF"))
        }()

        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    recEditorBox = EditorBox(item: bill)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteRec = bill
                }
            ],
            onTap: { viewingRec = bill }
        ) {
            LuminaCard(cornerRadius: 18, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(bill.title).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                                Text(statusTuple.0)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(statusTuple.1)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(statusTuple.2)
                                    .clipShape(Capsule())
                            }
                            Text(bill.scheduleRuleSummary)
                                .font(.system(size: 12)).foregroundColor(p.textSecondary)
                            Text(isEnded ? "已执行 \(bill.completedInstallments) 次" : "下次 \(LuminaFormat.ymd(fromMs: bill.nextRunAt)) · 已执行 \(bill.completedInstallments) 次")
                                .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(LuminaFormat.yuan(bill.amountCents, hidden: store.hideAmounts))
                                .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                                .foregroundColor(bill.type == "INCOME" ? p.income : p.expense)
                            if !isEnded {
                                Button("立即入账") {
                                    HapticManager.confirm(enabled: store.hapticEnabled)
                                    store.executeRecurringBill(bill)
                                }
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(p.primary)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(p.primarySoft)
                                .clipShape(Capsule())
                            }
                        }
                    }

                    if bill.totalInstallments > 0 {
                        let ratio = min(1.0, max(0.0, Double(bill.completedInstallments) / Double(max(1, bill.totalInstallments))))
                        let remainPeriods = max(0, bill.totalInstallments - bill.completedInstallments)
                        let remainCents = Int64(remainPeriods) * bill.amountCents
                        VStack(spacing: 4) {
                            HStack {
                                Text("分期进度：\(bill.completedInstallments)/\(bill.totalInstallments) 期")
                                    .font(.system(size: 11).monospacedDigit()).foregroundColor(p.textMuted)
                                Spacer()
                                Text(remainPeriods == 0 ? "已全部还清" : "剩余待还 \(LuminaFormat.yuanCompact(remainCents, hidden: store.hideAmounts))")
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundColor(remainPeriods == 0 ? p.income : p.primary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.surfaceElevated)
                                    Capsule().fill(remainPeriods == 0 ? p.income : p.primary)
                                        .frame(width: geo.size.width * CGFloat(ratio))
                                }
                            }.frame(height: 5)
                        }
                    }
                }
            }
        }
    }

    private func rangeTxRow(_ tx: LedgerTransaction) -> some View {
        let p = store.themeStyle.palette
        let cat = tx.categoryId.flatMap { catMap[$0] }
        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    onEditTransaction(tx)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteRangeTx = tx
                }
            ],
            onTap: { viewingRangeTx = tx }
        ) {
            LuminaCard(cornerRadius: 16, padding: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(tx.note.isEmpty ? (cat?.name ?? tx.txType.label) : "\(cat?.name ?? tx.txType.label) · \(tx.note)")
                                .font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary).lineLimit(1)
                            if tx.isPendingFutureEntry {
                                Text("待入账").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#3B82F6"))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Color(hex: "#E8F1FF")).clipShape(Capsule())
                            }
                            if tx.excluded {
                                Text("不入账").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#64748B"))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Color(hex: "#F1F5F9")).clipShape(Capsule())
                            }
                            if tx.reimbursable {
                                Text("待报销").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#D97706"))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Color(hex: "#FEF3C7")).clipShape(Capsule())
                            } else if tx.isReimbursed {
                                Text("已报销").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Color(hex: "#16A37A"))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Color(hex: "#E4F6EE")).clipShape(Capsule())
                            }
                        }
                        Text(LuminaFormat.dotDateHour(fromMs: tx.occurredAt))
                            .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                    }
                    Spacer()
                    Text(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))
                        .font(.system(size: 15, weight: .bold).monospacedDigit())
                        .foregroundColor(tx.excluded ? p.textMuted : (tx.txType == .income ? p.income : p.expense))
                }
            }
        }
    }

    private func budgetDetailSheet(_ b: Budget) -> some View {
        let p = store.themeStyle.palette
        let cat = b.categoryId.flatMap { catMap[$0] }
        let spent = monthTxs.filter { !$0.excluded && $0.txType == .expense && $0.categoryId == b.categoryId }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let remain = b.limitCents - spent
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CategoryIconBadge(iconKey: cat?.iconKey ?? "settings", color: cat.map { Color(hex: $0.colorHex) } ?? p.primary, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(cat?.name ?? "分类")预算").font(.system(size: 17, weight: .bold)).foregroundColor(p.textPrimary)
                    Text(LuminaFormat.ymDisplay(b.yearMonth)).font(.system(size: 12)).foregroundColor(p.textMuted)
                }
                Spacer()
            }
            Divider()
            HStack { Text("预算额度").foregroundColor(p.textMuted); Spacer(); Text(LuminaFormat.yuan(b.limitCents, hidden: store.hideAmounts)).fontWeight(.semibold).monospacedDigit() }
            HStack { Text("本月已花").foregroundColor(p.textMuted); Spacer(); Text(LuminaFormat.yuan(spent, hidden: store.hideAmounts)).foregroundColor(p.expense).monospacedDigit() }
            HStack { Text(remain >= 0 ? "剩余可用" : "已超支").foregroundColor(p.textMuted); Spacer(); Text(LuminaFormat.yuan(abs(remain), hidden: store.hideAmounts)).foregroundColor(remain >= 0 ? p.income : p.expense).fontWeight(.bold).monospacedDigit() }
            Spacer(minLength: 8)
            DetailActionFooter(
                deleteTitle: "确认删除该分类预算？",
                deleteMessage: "删除后将不再追踪该分类本月预算。",
                onDelete: {
                    store.deleteBudget(b.id)
                    viewingBudget = nil
                },
                onEdit: {
                    viewingBudget = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        budgetIsTotal = false
                        budgetCatId = b.categoryId ?? ""
                        budgetLimitText = LuminaFormat.centsToInput(b.limitCents)
                        showBudgetEditor = true
                    }
                }
            )
        }
        .padding(20)
        .presentationDetents([.height(290)])
    }

    private func recurringDetailSheet(_ bill: RecurringBill) -> some View {
        let p = store.themeStyle.palette
        let isEnded = bill.isCompletedInstallment || bill.isExpiredByEndDate
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bill.title).font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                    Text(bill.scheduleRuleSummary).font(.system(size: 12.5)).foregroundColor(p.textSecondary)
                }
                Spacer()
                Text(LuminaFormat.yuan(bill.amountCents, hidden: store.hideAmounts))
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundColor(bill.type == "INCOME" ? p.income : p.expense)
            }
            Divider()
            HStack { Text("类型").foregroundColor(p.textMuted); Spacer(); Text(bill.type == "INCOME" ? "固定收入" : (bill.totalInstallments > 0 ? "分期计划" : "固定支出")) }
            HStack { Text("下次入账").foregroundColor(p.textMuted); Spacer(); Text(isEnded ? "已结束" : LuminaFormat.ymd(fromMs: bill.nextRunAt)).monospacedDigit() }
            if bill.totalInstallments > 0 {
                HStack { Text("分期进度").foregroundColor(p.textMuted); Spacer(); Text("\(bill.completedInstallments) / \(bill.totalInstallments) 期").monospacedDigit() }
            }
            HStack { Text("执行方式").foregroundColor(p.textMuted); Spacer(); Text(bill.autoPost == 1 ? "到期自动入账" : "手动确认入账") }
            if !bill.note.isEmpty {
                HStack { Text("备注").foregroundColor(p.textMuted); Spacer(); Text(bill.note) }
            }
            if !isEnded {
                Button {
                    HapticManager.confirm(enabled: store.hapticEnabled)
                    store.executeRecurringBill(bill)
                    viewingRec = nil
                } label: {
                    Text("立即执行入账")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .background(p.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 4)
            DetailActionFooter(
                deleteTitle: "确认删除该周期规则？",
                deleteMessage: "删除后已生成的历史账单仍会保留，仅停止后续计划。",
                onDelete: {
                    store.deleteRecurringBill(bill.id)
                    viewingRec = nil
                },
                onEdit: {
                    viewingRec = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        recEditorBox = EditorBox(item: bill)
                    }
                }
            )
        }
        .padding(20)
        .presentationDetents([.height(390)])
    }

    private func rangeTxDetailSheet(_ tx: LedgerTransaction) -> some View {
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
            HStack { Text("入账状态").foregroundColor(p.textMuted); Spacer(); Text(tx.isPendingFutureEntry ? "待入账" : (tx.excluded ? "不入账" : "已入账")) }
            if tx.reimbursable || tx.isReimbursed {
                HStack { Text("报销状态").foregroundColor(p.textMuted); Spacer(); Text(tx.isReimbursed ? "已报销" : "待报销").foregroundColor(tx.isReimbursed ? Color(hex: "#16A37A") : Color(hex: "#D97706")) }
            }
            Spacer(minLength: 6)
            DetailActionFooter(
                deleteTitle: "确认删除这条账单？",
                deleteMessage: "删除后无法恢复，确定要继续吗？",
                reimburseLabel: tx.reimbursable ? "已报销" : nil,
                onReimburse: tx.reimbursable ? { excludeFromStats in
                    store.markTransactionReimbursed(tx.id, excludeFromStats: excludeFromStats)
                    viewingRangeTx = nil
                } : nil,
                onDelete: {
                    store.deleteTransaction(tx.id)
                    viewingRangeTx = nil
                },
                onEdit: {
                    viewingRangeTx = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        onEditTransaction(tx)
                    }
                }
            )
        }
        .padding(20)
        .presentationDetents([.height(320)])
    }

    private var rangePickerSheet: some View {
        NavigationStack {
            Form {
                DatePicker("开始日期", selection: $rangeStart, displayedComponents: .date)
                DatePicker("结束日期", selection: $rangeEnd, displayedComponents: .date)
            }
            .navigationTitle("筛选指定区间账单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { showRangeSheet = false } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认筛选") {
                        rangeActive = true
                        showRangeSheet = false
                    }.fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var budgetEditorSheet: some View {
        NavigationStack {
            Form {
                if !budgetIsTotal {
                    Picker("支出分类", selection: $budgetCatId) {
                        ForEach(store.snapshot.categories.filter { $0.kind == "EXPENSE" && $0.enabled }) { c in
                            Text(c.name).tag(c.id)
                        }
                    }
                }
                TextField("预算金额（元）", text: $budgetLimitText).keyboardType(.decimalPad)
            }
            .navigationTitle(budgetIsTotal ? "设置月度总预算" : "设置分类预算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { showBudgetEditor = false } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cents = Int64(((Double(budgetLimitText) ?? 0) * 100).rounded())
                        guard cents > 0 else { return }
                        store.saveBudget(yearMonth: store.selectedMonth, categoryId: budgetIsTotal ? nil : budgetCatId, limitCents: cents)
                        showBudgetEditor = false
                    }.fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.height(260)])
    }
}

private struct RecurringBillEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: RecurringBill?

    @State private var title: String
    @State private var type: String
    @State private var amountText: String
    @State private var frequency: String
    @State private var dayOfPeriod: Int
    @State private var shortMonthAdvanceDays: Int
    @State private var selectedMonths: Set<Int>
    @State private var selectedWeekdays: Set<Int>
    @State private var hasEndDate: Bool
    @State private var endDate: Date
    @State private var totalInstallments: Int
    @State private var completedInstallments: Int
    @State private var autoPost: Bool
    @State private var isActive: Bool
    @State private var categoryId: String
    @State private var accountId: String
    @State private var note: String

    init(editing: RecurringBill?) {
        self.editing = editing
        if let e = editing {
            _title = State(initialValue: e.title)
            _type = State(initialValue: e.type)
            _amountText = State(initialValue: LuminaFormat.centsToInput(e.amountCents))
            _frequency = State(initialValue: e.frequency)
            _dayOfPeriod = State(initialValue: max(1, min(31, e.dayOfPeriod)))
            _shortMonthAdvanceDays = State(initialValue: e.shortMonthAdvanceDays)
            _selectedMonths = State(initialValue: Set(LuminaFormat.parseIntCsv(e.customMonths, min: 1, max: 12)))
            _selectedWeekdays = State(initialValue: Set(LuminaFormat.parseIntCsv(e.customWeekdays, min: 1, max: 7)))
            if let ed = e.endDate?.nilIfBlank {
                _hasEndDate = State(initialValue: true)
                _endDate = State(initialValue: LuminaFormat.date(fromYmd: ed))
            } else {
                _hasEndDate = State(initialValue: false)
                _endDate = State(initialValue: Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date())
            }
            _totalInstallments = State(initialValue: max(2, e.totalInstallments > 0 ? e.totalInstallments : 12))
            _completedInstallments = State(initialValue: e.completedInstallments)
            _autoPost = State(initialValue: e.autoPost == 1)
            _isActive = State(initialValue: e.isActive == 1)
            _categoryId = State(initialValue: e.categoryId ?? "")
            _accountId = State(initialValue: e.accountId)
            _note = State(initialValue: e.note)
        } else {
            _title = State(initialValue: "")
            _type = State(initialValue: "EXPENSE")
            _amountText = State(initialValue: "")
            _frequency = State(initialValue: "MONTHLY")
            _dayOfPeriod = State(initialValue: Calendar.current.component(.day, from: Date()))
            _shortMonthAdvanceDays = State(initialValue: 0)
            _selectedMonths = State(initialValue: [])
            _selectedWeekdays = State(initialValue: [])
            _hasEndDate = State(initialValue: false)
            _endDate = State(initialValue: Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date())
            _totalInstallments = State(initialValue: 12)
            _completedInstallments = State(initialValue: 0)
            _autoPost = State(initialValue: true)
            _isActive = State(initialValue: true)
            _categoryId = State(initialValue: "")
            _accountId = State(initialValue: "")
            _note = State(initialValue: "")
        }
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("基本信息") {
                    Picker("类型", selection: $type) {
                        Text("固定支出").tag("EXPENSE")
                        Text("固定收入").tag("INCOME")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newKind in
                        let validCats = store.snapshot.categories.filter { $0.kind == newKind && $0.enabled }
                        if !validCats.contains(where: { $0.id == categoryId }) {
                            categoryId = validCats.first?.id ?? ""
                        }
                    }
                    TextField("规则名称（如 房租、月薪）", text: $title)
                    TextField("金额（元）", text: $amountText).keyboardType(.decimalPad)
                    Picker("所属分类", selection: $categoryId) {
                        ForEach(store.snapshot.categories.filter { $0.kind == type && $0.enabled }) { c in
                            Text(c.name).tag(c.id)
                        }
                    }
                    Picker("关联账户", selection: $accountId) {
                        ForEach(store.snapshot.accounts) { a in Text(a.name).tag(a.id) }
                    }
                }

                Section("周期与高级日期规则") {
                    Picker("周期频率", selection: $frequency) {
                        Text("每月").tag("MONTHLY")
                        Text("每周").tag("WEEKLY")
                        Text("每年").tag("YEARLY")
                        Text("分期").tag("INSTALLMENT")
                    }.pickerStyle(.segmented)

                    if frequency == "WEEKLY" {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(selectedWeekdays.isEmpty ? "自定义星期（留空默认每天）" : "已选：\(selectedWeekdays.sorted().map { LuminaFormat.weekdayShort($0) }.joined(separator: "、"))")
                                .font(.caption).foregroundColor(.secondary)
                            let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
                            LazyVGrid(columns: cols, spacing: 6) {
                                ForEach(1...7, id: \.self) { wd in
                                    let active = selectedWeekdays.contains(wd)
                                    Button {
                                        if active { selectedWeekdays.remove(wd) } else { selectedWeekdays.insert(wd) }
                                    } label: {
                                        Text(["一", "二", "三", "四", "五", "六", "日"][wd - 1])
                                            .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                            .foregroundColor(active ? .white : p.textPrimary)
                                            .frame(maxWidth: .infinity).padding(.vertical, 7)
                                            .background(active ? p.primary : p.surfaceElevated)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    } else {
                        Stepper("每月日期：\(dayOfPeriod) 日", value: $dayOfPeriod, in: 1...31)
                        if dayOfPeriod >= 29 {
                            Stepper(
                                shortMonthAdvanceDays == 0 ? "小月（28/29/30天）：当月最后一天" : "小月（28/29/30天）：提前 \(shortMonthAdvanceDays) 天",
                                value: $shortMonthAdvanceDays,
                                in: 0...5
                            )
                        }

                        if frequency == "MONTHLY" || frequency == "YEARLY" {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(selectedMonths.isEmpty ? "指定月份（留空默认每月）" : "已选月份：\(selectedMonths.sorted().map { "\($0)月" }.joined(separator: "、"))")
                                    .font(.caption).foregroundColor(.secondary)
                                let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)
                                LazyVGrid(columns: cols, spacing: 6) {
                                    ForEach(1...12, id: \.self) { m in
                                        let active = selectedMonths.contains(m)
                                        Button {
                                            if active { selectedMonths.remove(m) } else { selectedMonths.insert(m) }
                                        } label: {
                                            Text("\(m)月")
                                                .font(.system(size: 12, weight: active ? .bold : .medium))
                                                .foregroundColor(active ? .white : p.textPrimary)
                                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                                                .background(active ? p.primary : p.surfaceElevated)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        if frequency == "INSTALLMENT" {
                            Stepper("总期数：\(totalInstallments) 期", value: $totalInstallments, in: 2...60)
                            Stepper("已还期数：\(completedInstallments) 期", value: $completedInstallments, in: 0...totalInstallments)
                        }
                    }

                    if frequency != "INSTALLMENT" {
                        Toggle("设置截止日期（关闭为长期）", isOn: $hasEndDate)
                        if hasEndDate {
                            DatePicker("截止日期", selection: $endDate, displayedComponents: .date)
                        }
                    }
                }

                Section("执行方式与备注") {
                    Toggle("到期自动入账", isOn: $autoPost)
                    Toggle("启用该规则", isOn: $isActive)
                    TextField("备注（选填）", text: $note)
                }
            }
            .navigationTitle(editing != nil ? "编辑周期账单" : "新建周期账单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cents = Int64(((Double(amountText) ?? 0) * 100).rounded())
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty, cents > 0, !accountId.isEmpty else {
                            store.showToast("请填写完整规则名称与金额", isError: true)
                            return
                        }
                        let monthsCsv = (frequency == "MONTHLY" || frequency == "YEARLY")
                            ? selectedMonths.sorted().map(String.init).joined(separator: ",")
                            : ""
                        let weekdaysCsv = frequency == "WEEKLY"
                            ? selectedWeekdays.sorted().map(String.init).joined(separator: ",")
                            : ""
                        let finalEndDate: String? = (frequency != "INSTALLMENT" && hasEndDate) ? LuminaFormat.ymd(from: endDate) : nil
                        let nextRun = LuminaFormat.computeNextRecurringRunAt(
                            frequency: frequency,
                            dayOfPeriod: dayOfPeriod,
                            shortMonthAdvanceDays: dayOfPeriod >= 29 ? shortMonthAdvanceDays : 0,
                            customMonthsCsv: monthsCsv,
                            customWeekdaysCsv: weekdaysCsv,
                            endDate: finalEndDate,
                            afterMs: Date.nowMs,
                            includeStartDay: true
                        )
                        let row = RecurringBill(
                            id: editing?.id ?? "",
                            ledgerId: store.activeLedgerId,
                            title: title,
                            type: type,
                            amountCents: cents,
                            categoryId: categoryId.isEmpty ? nil : categoryId,
                            accountId: accountId,
                            targetAccountId: nil,
                            frequency: frequency,
                            dayOfPeriod: dayOfPeriod,
                            shortMonthAdvanceDays: dayOfPeriod >= 29 ? shortMonthAdvanceDays : 0,
                            customMonths: monthsCsv,
                            customWeekdays: weekdaysCsv,
                            endDate: finalEndDate,
                            nextRunAt: nextRun,
                            totalInstallments: frequency == "INSTALLMENT" ? totalInstallments : 0,
                            completedInstallments: frequency == "INSTALLMENT" ? min(completedInstallments, totalInstallments) : (editing?.completedInstallments ?? 0),
                            autoPost: autoPost ? 1 : 0,
                            isActive: isActive ? 1 : 0,
                            note: note,
                            createdBy: editing?.createdBy,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveRecurringBill(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if accountId.isEmpty {
                    accountId = store.snapshot.accounts.first?.id ?? ""
                }
                if categoryId.isEmpty {
                    categoryId = store.snapshot.categories.first(where: { $0.kind == type && $0.enabled })?.id ?? ""
                }
            }
        }
    }
}

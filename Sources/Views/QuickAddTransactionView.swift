import SwiftUI

struct QuickAddTransactionView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var editingTx: LedgerTransaction? = nil
    var initialType: TransactionType = .expense
    var initialDate: Date? = nil
    var preferMilkTeaCategory: Bool = false

    @State private var txType: TransactionType = .expense
    @State private var expr: String = ""
    @State private var feeText: String = ""
    @State private var note: String = ""
    @State private var selectedDate: Date = Date()
    @State private var selectedCategoryId: String = ""
    @State private var selectedAccountId: String = ""
    @State private var selectedTargetAccountId: String = ""
    @State private var showDatePicker = false
    @State private var isReimbursable = false
    @State private var excludeFromStats = false
    @State private var showDeleteConfirm = false

    // Installment state (only for new non-transfer transactions)
    @State private var showInstallmentSheet = false
    @State private var installmentPeriods: Int = 1 // 1 = no installment, >=2 = installment
    @State private var installmentRepayDay: Int = Calendar.current.component(.day, from: Date())
    @State private var installmentShortAdvance: Int = 0
    @State private var installmentStartDate: Date = Date()

    init(
        editingTx: LedgerTransaction? = nil,
        initialType: TransactionType = .expense,
        initialDate: Date? = nil,
        preferMilkTeaCategory: Bool = false
    ) {
        self.editingTx = editingTx
        self.initialType = initialType
        self.initialDate = initialDate
        self.preferMilkTeaCategory = preferMilkTeaCategory

        if let tx = editingTx {
            _txType = State(initialValue: tx.txType)
            _expr = State(initialValue: LuminaFormat.centsToInput(tx.amountCents))
            _feeText = State(initialValue: tx.feeCents > 0 ? LuminaFormat.centsToInput(tx.feeCents) : "")
            _note = State(initialValue: tx.note)
            _selectedDate = State(initialValue: Date(ms: tx.occurredAt))
            _selectedCategoryId = State(initialValue: tx.categoryId ?? "")
            _selectedAccountId = State(initialValue: tx.accountId)
            _selectedTargetAccountId = State(initialValue: tx.targetAccountId ?? "")
            _isReimbursable = State(initialValue: tx.reimbursable)
            _excludeFromStats = State(initialValue: tx.excluded)
            _installmentPeriods = State(initialValue: 1)
            _installmentStartDate = State(initialValue: Date(ms: tx.occurredAt))
            _installmentRepayDay = State(initialValue: Calendar.current.component(.day, from: Date(ms: tx.occurredAt)))
        } else {
            let initD = initialDate ?? Date()
            _txType = State(initialValue: initialType)
            _selectedDate = State(initialValue: initD)
            _installmentStartDate = State(initialValue: initD)
            _installmentRepayDay = State(initialValue: Calendar.current.component(.day, from: initD))
        }
    }

    private var enabledCategories: [Category] {
        let kind = txType == .income ? "INCOME" : "EXPENSE"
        return store.snapshot.categories.filter { $0.enabled && $0.kind == kind }.sortedWithOtherLast()
    }

    private var targetAccounts: [Account] {
        store.snapshot.accounts.filter { $0.id != selectedAccountId }
    }

    private var evaluatedCents: Int64 {
        LuminaFormat.parseExpressionToCents(expr)
    }

    private let keypad: [[String]] = [
        ["7", "8", "9", "⌫"],
        ["4", "5", "6", "+"],
        ["1", "2", "3", "-"],
        ["C", "0", ".", "保存"]
    ]

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Type switcher
                        HStack(spacing: 6) {
                            ForEach(TransactionType.allCases, id: \.self) { t in
                                Button {
                                    HapticManager.keyTap(enabled: store.hapticEnabled)
                                    txType = t
                                    if t != .transfer, !enabledCategories.contains(where: { $0.id == selectedCategoryId }) {
                                        selectedCategoryId = enabledCategories.first?.id ?? ""
                                    }
                                } label: {
                                    Text(t.label)
                                        .font(.system(size: 14, weight: txType == t ? .bold : .medium))
                                        .foregroundColor(txType == t ? .white : p.textSecondary)
                                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                                        .background(txType == t ? p.primary : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                        .padding(4)
                        .background(p.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                        // Big Amount Display
                        VStack(spacing: 4) {
                            HStack {
                                Text(expr.isEmpty ? "0.00" : expr)
                                    .font(.system(size: 13).monospacedDigit())
                                    .foregroundColor(p.textMuted)
                                Spacer()
                                Text(LuminaFormat.yuan(evaluatedCents))
                                    .font(.system(size: 32, weight: .bold).monospacedDigit())
                                    .foregroundColor(excludeFromStats ? p.textMuted : (txType == .income ? p.income : (txType == .transfer ? p.transfer : p.expense)))
                            }
                            if excludeFromStats || installmentPeriods > 1 || isReimbursable {
                                HStack(spacing: 6) {
                                    if excludeFromStats {
                                        Text("不入账 · 不计入收支统计与账户余额")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(p.textSecondary)
                                            .padding(.horizontal, 8).padding(.vertical, 2)
                                            .background(p.surface)
                                            .clipShape(Capsule())
                                    }
                                    if installmentPeriods > 1 && editingTx == nil && txType != .transfer {
                                        let perTxt = evaluatedCents > 0
                                            ? " · 每期约 \(LuminaFormat.yuan(max(Int64(1), evaluatedCents / Int64(installmentPeriods))))"
                                            : ""
                                        Text("分期 \(installmentPeriods)期\(perTxt)")
                                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                            .foregroundColor(p.primary)
                                            .padding(.horizontal, 8).padding(.vertical, 2)
                                            .background(p.primarySoft)
                                            .clipShape(Capsule())
                                    }
                                    if isReimbursable && txType != .transfer {
                                        Text("待报销")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(Color(hex: "#D97706"))
                                            .padding(.horizontal, 8).padding(.vertical, 2)
                                            .background(Color(hex: "#FEF3C7"))
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                }
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(p.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        // Categories Grid (Expense / Income)
                        if txType != .transfer {
                            let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)
                            LazyVGrid(columns: cols, spacing: 12) {
                                ForEach(enabledCategories) { cat in
                                    let sel = cat.id == selectedCategoryId
                                    let c = Color(hex: cat.colorHex)
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        selectedCategoryId = cat.id
                                    } label: {
                                        VStack(spacing: 5) {
                                            ZStack {
                                                Circle()
                                                    .fill(sel ? c.opacity(0.18) : Color(hex: "#F3F4F6"))
                                                    .overlay(Circle().stroke(sel ? c : .clear, lineWidth: 1.5))
                                                Image(systemName: CategoryIconLibrary.symbol(for: cat.iconKey))
                                                    .font(.system(size: 18, weight: .medium))
                                                    .foregroundColor(sel ? c : Color(hex: "#4A4E57"))
                                            }
                                            .frame(width: 44, height: 44)
                                            Text(cat.name)
                                                .font(.system(size: 11, weight: sel ? .bold : .regular))
                                                .foregroundColor(sel ? c : p.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Accounts Picker
                        VStack(alignment: .leading, spacing: 8) {
                            Text(txType == .transfer ? "转出账户" : "记账账户")
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(p.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(store.snapshot.accounts) { acc in
                                        let sel = acc.id == selectedAccountId
                                        Button {
                                            HapticManager.keyTap(enabled: store.hapticEnabled)
                                            selectedAccountId = acc.id
                                            if selectedTargetAccountId == acc.id {
                                                selectedTargetAccountId = targetAccounts.first?.id ?? ""
                                            }
                                        } label: {
                                            Text(acc.name)
                                                .font(.system(size: 12.5, weight: sel ? .bold : .medium))
                                                .foregroundColor(sel ? .white : p.textSecondary)
                                                .padding(.horizontal, 14).padding(.vertical, 7)
                                                .background(sel ? p.primary : p.surfaceElevated)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                            }
                        }

                        if txType == .transfer {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("转入账户").font(.system(size: 12, weight: .semibold)).foregroundColor(p.textSecondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(targetAccounts) { acc in
                                            let sel = acc.id == selectedTargetAccountId
                                            Button {
                                                selectedTargetAccountId = acc.id
                                            } label: {
                                                Text(acc.name)
                                                    .font(.system(size: 12.5, weight: sel ? .bold : .medium))
                                                    .foregroundColor(sel ? .white : p.textSecondary)
                                                    .padding(.horizontal, 14).padding(.vertical, 7)
                                                    .background(sel ? p.transfer : p.surfaceElevated)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                    }
                                }
                            }
                            TextField("手续费（选填，元）", text: $feeText)
                                .keyboardType(.decimalPad)
                                .padding(.horizontal, 12).frame(height: 40)
                                .background(p.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        // Quick Date Chips + 不入账 + 分期 + 日历
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                let cal = Calendar.current
                                let today = Date()
                                let yest = cal.date(byAdding: .day, value: -1, to: today) ?? today
                                let before = cal.date(byAdding: .day, value: -2, to: today) ?? today
                                quickDateChip("今天", date: today)
                                quickDateChip("昨天", date: yest)
                                quickDateChip("前天", date: before)

                                // 不入账（位于「前天」与「分期」之间）
                                Button {
                                    HapticManager.keyTap(enabled: store.hapticEnabled)
                                    excludeFromStats.toggle()
                                } label: {
                                    HStack(spacing: 3) {
                                        if excludeFromStats {
                                            Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold))
                                        }
                                        Text("不入账")
                                            .font(.system(size: 12, weight: excludeFromStats ? .bold : .medium))
                                    }
                                    .foregroundColor(excludeFromStats ? .white : p.textSecondary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(excludeFromStats ? Color(hex: "#64748B") : p.surfaceElevated)
                                    .clipShape(Capsule())
                                }

                                // 分期（位于「不入账」与「日历」之间，新建非转账时显示）
                                if editingTx == nil && txType != .transfer {
                                    let instOn = installmentPeriods > 1
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        showInstallmentSheet = true
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "calendar.badge.clock").font(.system(size: 10.5))
                                            Text(instOn ? "分期 \(installmentPeriods)期" : "分期")
                                                .font(.system(size: 12, weight: instOn ? .bold : .medium))
                                        }
                                        .foregroundColor(instOn ? .white : p.textSecondary)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(instOn ? p.primary : p.surfaceElevated)
                                        .clipShape(Capsule())
                                    }
                                }

                                // 日历
                                Button { showDatePicker.toggle() } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "calendar").font(.system(size: 11.5))
                                        Text(LuminaFormat.ymd(from: selectedDate).replacingOccurrences(of: "-", with: "."))
                                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                    }
                                    .foregroundColor(p.primary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(p.primarySoft)
                                    .clipShape(Capsule())
                                }
                            }
                        }

                        if showDatePicker {
                            DatePicker("", selection: $selectedDate, displayedComponents: .date)
                                .datePickerStyle(.graphical)
                        }

                        // 缩短备注框 + 右侧「报销」高亮按钮
                        HStack(spacing: 8) {
                            TextField(
                                preferMilkTeaCategory ? "填写奶茶店与饮品名（如 霸王茶姬·伯牙绝弦）" : "写点备注（如餐厅名、奶茶店、用途...）",
                                text: $note
                            )
                            .padding(.horizontal, 12).frame(height: 42)
                            .background(p.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            if txType != .transfer {
                                Button {
                                    HapticManager.keyTap(enabled: store.hapticEnabled)
                                    isReimbursable.toggle()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: isReimbursable ? "checkmark.seal.fill" : "doc.text")
                                            .font(.system(size: 13, weight: .semibold))
                                        Text("报销")
                                            .font(.system(size: 13.5, weight: .bold))
                                    }
                                    .foregroundColor(isReimbursable ? .white : Color(hex: "#D97706"))
                                    .padding(.horizontal, 14)
                                    .frame(height: 42)
                                    .background(
                                        isReimbursable
                                            ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#F59E0B"), Color(hex: "#D97706")], startPoint: .leading, endPoint: .trailing))
                                            : AnyShapeStyle(Color(hex: "#FEF3C7"))
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(Color(hex: "#F59E0B").opacity(isReimbursable ? 0 : 0.4), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                }

                // Calculator Keypad
                VStack(spacing: 8) {
                    ForEach(keypad, id: \.self) { row in
                        HStack(spacing: 8) {
                            ForEach(row, id: \.self) { key in
                                Button {
                                    handleKey(key)
                                } label: {
                                    Text(key)
                                        .font(.system(size: key == "保存" ? 16 : 20, weight: .bold).monospacedDigit())
                                        .foregroundColor(key == "保存" ? .white : p.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(
                                            key == "保存"
                                                ? AnyShapeStyle(LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .leading, endPoint: .trailing))
                                                : AnyShapeStyle(p.surfaceElevated)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(p.surface)
            }
            .navigationTitle(editingTx != nil ? "编辑账单" : "记一笔")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                if editingTx != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("删除", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .alert("确认删除这笔账单？", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认删除", role: .destructive) {
                    if let edit = editingTx {
                        store.deleteTransaction(edit.id)
                    }
                    dismiss()
                }
            } message: {
                Text("删除后将同步回滚对应账户余额。")
            }
            .onAppear(perform: setupInitialState)
            .sheet(isPresented: $showInstallmentSheet) {
                installmentConfigSheet
            }
        }
    }

    private var installmentConfigSheet: some View {
        let p = store.themeStyle.palette
        let cal = Calendar.current
        let startComps = cal.dateComponents([.year, .month], from: installmentStartDate)
        let curComps = cal.dateComponents([.year, .month], from: Date())
        let elapsed = ((curComps.year ?? 2026) - (startComps.year ?? 2026)) * 12 + ((curComps.month ?? 1) - (startComps.month ?? 1))
        let draftPeriods = max(2, installmentPeriods == 1 ? 6 : installmentPeriods)
        let pastCount = max(0, min(draftPeriods - 1, elapsed))
        let generatedNow = max(1, min(draftPeriods, elapsed + 1))
        let totalCents = evaluatedCents
        let perPeriodCents: Int64 = totalCents > 0 ? max(Int64(1), totalCents / Int64(draftPeriods)) : 0
        let firstPeriodExtra: Int64 = totalCents > 0 ? max(Int64(0), totalCents - perPeriodCents * Int64(draftPeriods)) : 0

        return NavigationStack {
            Form {
                Section("分期期数（输入金额为总金额，按期数平摊）") {
                    if totalCents > 0 {
                        HStack {
                            Text("总金额 \(LuminaFormat.yuan(totalCents))")
                                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                .foregroundColor(p.textSecondary)
                            Spacer()
                            Text("每期约 \(LuminaFormat.yuan(perPeriodCents))")
                                .font(.system(size: 14, weight: .bold).monospacedDigit())
                                .foregroundColor(p.primary)
                        }
                        if firstPeriodExtra > 0 {
                            Text("余数 \(LuminaFormat.yuan(firstPeriodExtra)) 自动计入第 1 期，确保总和分毫不差（区别于固定周期收支）")
                                .font(.system(size: 11.5))
                                .foregroundColor(p.textMuted)
                        }
                    } else {
                        Text("请输入分期总金额，保存时自动按「总金额 ÷ 期数」计算每期还款额（区别于固定周期收支）")
                            .font(.system(size: 12))
                            .foregroundColor(p.textMuted)
                    }
                    HStack(spacing: 8) {
                        ForEach([3, 6, 12, 24], id: \.self) { n in
                            let sel = draftPeriods == n
                            Button {
                                HapticManager.keyTap(enabled: store.hapticEnabled)
                                installmentPeriods = n
                            } label: {
                                Text("\(n)期")
                                    .font(.system(size: 13, weight: sel ? .bold : .medium))
                                    .foregroundColor(sel ? .white : p.textPrimary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                                    .background(sel ? p.primary : p.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Stepper("自定义期数：\(draftPeriods) 期", value: Binding(
                        get: { draftPeriods },
                        set: { installmentPeriods = max(2, min(60, $0)) }
                    ), in: 2...60)
                }

                Section("每月还款日与小月规则") {
                    Stepper("每月还款日：\(installmentRepayDay) 日", value: $installmentRepayDay, in: 1...31)
                    if installmentRepayDay >= 29 {
                        Stepper(
                            installmentShortAdvance == 0 ? "小月规则：当月最后一天" : "小月（28/29/30天）提前 \(installmentShortAdvance) 天",
                            value: $installmentShortAdvance,
                            in: 0...3
                        )
                    }
                }

                Section("分期开始日期（支持自动补录往期）") {
                    DatePicker("开始日期", selection: $installmentStartDate, displayedComponents: .date)
                    if pastCount > 0 {
                        Text("从 \(LuminaFormat.ymd(from: installmentStartDate)) 开始：将自动补录前 \(pastCount) 期至对应历史月份，并记录本期（共生成 \(generatedNow)/\(draftPeriods) 期），剩余 \(max(0, draftPeriods - generatedNow)) 期按月自动续记。")
                            .font(.system(size: 12))
                            .foregroundColor(p.primary)
                    } else {
                        Text("将从 \(LuminaFormat.ymd(from: installmentStartDate)) 开始记入第 1/\(draftPeriods) 期，剩余 \(draftPeriods - 1) 期每月 \(installmentRepayDay) 日自动入账。")
                            .font(.system(size: 12))
                            .foregroundColor(p.textSecondary)
                    }
                }

                if installmentPeriods > 1 {
                    Section {
                        Button("取消分期（恢复单笔账单）", role: .destructive) {
                            installmentPeriods = 1
                            showInstallmentSheet = false
                        }
                    }
                }
            }
            .navigationTitle("分期设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭") { showInstallmentSheet = false } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("应用分期") {
                        if installmentPeriods < 2 { installmentPeriods = 6 }
                        showInstallmentSheet = false
                    }.fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func quickDateChip(_ label: String, date: Date) -> some View {
        let p = store.themeStyle.palette
        let sel = LuminaFormat.ymd(from: selectedDate) == LuminaFormat.ymd(from: date)
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            selectedDate = date
        } label: {
            Text(label)
                .font(.system(size: 12, weight: sel ? .bold : .medium))
                .foregroundColor(sel ? p.primary : p.textSecondary)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(sel ? p.primarySoft : p.surfaceElevated)
                .clipShape(Capsule())
        }
    }

    private func setupInitialState() {
        if let tx = editingTx {
            txType = tx.txType
            expr = LuminaFormat.centsToInput(tx.amountCents)
            feeText = tx.feeCents > 0 ? LuminaFormat.centsToInput(tx.feeCents) : ""
            note = tx.note
            selectedDate = Date(ms: tx.occurredAt)
            selectedAccountId = tx.accountId
            selectedTargetAccountId = tx.targetAccountId ?? ""
            selectedCategoryId = tx.categoryId ?? ""
            isReimbursable = tx.reimbursable
            excludeFromStats = tx.excluded
            installmentPeriods = 1
        } else {
            txType = initialType
            selectedDate = initialDate ?? Date()
            installmentStartDate = selectedDate
            installmentRepayDay = Calendar.current.component(.day, from: selectedDate)
            selectedAccountId = store.snapshot.accounts.first?.id ?? ""
            selectedTargetAccountId = store.snapshot.accounts.first(where: { $0.id != selectedAccountId })?.id ?? ""
            if preferMilkTeaCategory, let mtCat = enabledCategories.first(where: {
                $0.name.contains("奶茶") || $0.name.contains("饮品") || $0.name.contains("咖啡") || $0.iconKey == "local_cafe"
            }) {
                selectedCategoryId = mtCat.id
            } else {
                selectedCategoryId = enabledCategories.first?.id ?? ""
            }
        }
    }

    private func handleKey(_ key: String) {
        if key == "保存" {
            guard evaluatedCents > 0, !selectedAccountId.isEmpty else {
                store.showToast("请输入有效金额", isError: true)
                return
            }
            if txType == .transfer && (selectedTargetAccountId.isEmpty || selectedTargetAccountId == selectedAccountId) {
                store.showToast("请选择不同的转入账户", isError: true)
                return
            }
            HapticManager.confirm(enabled: store.hapticEnabled)
            let feeCents = txType == .transfer ? LuminaFormat.parseExpressionToCents(feeText) : 0
            let occurredMs: Int64
            if let edit = editingTx, LuminaFormat.ymd(fromMs: edit.occurredAt) == LuminaFormat.ymd(from: selectedDate) {
                occurredMs = edit.occurredAt
            } else {
                occurredMs = LuminaFormat.occurredAtMs(forDate: selectedDate)
            }
            let resolvedReimb: Int = {
                if txType == .transfer { return 0 }
                if let edit = editingTx, edit.isReimbursed && !isReimbursable { return 2 }
                return isReimbursable ? 1 : 0
            }()
            let tx = LedgerTransaction(
                id: editingTx?.id ?? "",
                ledgerId: store.activeLedgerId,
                type: txType.rawValue,
                amountCents: evaluatedCents,
                feeCents: feeCents,
                categoryId: txType == .transfer ? nil : (selectedCategoryId.isEmpty ? nil : selectedCategoryId),
                accountId: selectedAccountId,
                targetAccountId: txType == .transfer ? selectedTargetAccountId : nil,
                occurredAt: occurredMs,
                note: note,
                recurringRuleId: editingTx?.recurringRuleId,
                isReimbursable: resolvedReimb,
                excludeFromStats: excludeFromStats ? 1 : 0,
                createdBy: editingTx?.createdBy,
                updatedBy: store.currentUser?.id,
                createdAt: editingTx?.createdAt ?? Date.nowMs,
                updatedAt: Date.nowMs,
                deletedAt: nil
            )
            if editingTx == nil && txType != .transfer && installmentPeriods > 1 {
                store.saveTransaction(
                    tx,
                    installmentCount: installmentPeriods,
                    installmentRepayDay: installmentRepayDay,
                    installmentShortMonthAdvance: installmentShortAdvance,
                    installmentStartDate: installmentStartDate
                )
            } else {
                store.saveTransaction(tx)
            }
            dismiss()
            return
        }

        HapticManager.keyTap(enabled: store.hapticEnabled)
        switch key {
        case "⌫":
            if !expr.isEmpty { expr.removeLast() }
        case "C":
            expr = ""
        case "+", "-":
            if expr.isEmpty { return }
            if expr.hasSuffix("+") || expr.hasSuffix("-") { expr.removeLast() }
            expr.append(key)
        case ".":
            let lastNum = expr.split(whereSeparator: { $0 == "+" || $0 == "-" }).last.map(String.init) ?? ""
            if lastNum.contains(".") { return }
            expr.append(lastNum.isEmpty ? "0." : ".")
        default:
            if expr.count < 16 { expr.append(key) }
        }
    }
}

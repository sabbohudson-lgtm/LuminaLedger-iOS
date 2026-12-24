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
                        HStack {
                            Text(expr.isEmpty ? "0.00" : expr)
                                .font(.system(size: 13).monospacedDigit())
                                .foregroundColor(p.textMuted)
                            Spacer()
                            Text(LuminaFormat.yuan(evaluatedCents))
                                .font(.system(size: 32, weight: .bold).monospacedDigit())
                                .foregroundColor(txType == .income ? p.income : (txType == .transfer ? p.transfer : p.expense))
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

                        // Quick Date Chips + Note
                        HStack(spacing: 8) {
                            let cal = Calendar.current
                            let today = Date()
                            let yest = cal.date(byAdding: .day, value: -1, to: today) ?? today
                            let before = cal.date(byAdding: .day, value: -2, to: today) ?? today
                            quickDateChip("今天", date: today)
                            quickDateChip("昨天", date: yest)
                            quickDateChip("前天", date: before)
                            Spacer()
                            Button { showDatePicker.toggle() } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "calendar").font(.system(size: 12))
                                    Text(LuminaFormat.ymd(from: selectedDate).replacingOccurrences(of: "-", with: "."))
                                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                }
                                .foregroundColor(p.primary)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(p.primarySoft)
                                .clipShape(Capsule())
                            }
                        }

                        if showDatePicker {
                            DatePicker("", selection: $selectedDate, displayedComponents: .date)
                                .datePickerStyle(.graphical)
                        }

                        TextField(
                            preferMilkTeaCategory ? "填写奶茶店与饮品名（如 霸王茶姬·伯牙绝弦）" : "写点备注（如餐厅名、奶茶店饮品名、用途...）",
                            text: $note
                        )
                        .padding(.horizontal, 12).frame(height: 42)
                        .background(p.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                if let edit = editingTx {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("删除", role: .destructive) {
                            store.deleteTransaction(edit.id)
                            dismiss()
                        }
                    }
                }
            }
            .onAppear(perform: setupInitialState)
        }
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
        } else {
            txType = initialType
            selectedDate = initialDate ?? Date()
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
                createdBy: editingTx?.createdBy,
                updatedBy: store.currentUser?.id,
                createdAt: editingTx?.createdAt ?? Date.nowMs,
                updatedAt: Date.nowMs,
                deletedAt: nil
            )
            store.saveTransaction(tx)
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

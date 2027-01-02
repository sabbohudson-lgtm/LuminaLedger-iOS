import Foundation
import AppIntents

// MARK: - iOS 专属：App Intents & 快捷指令（Shortcuts）

@available(iOS 16.0, *)
struct SmartTextBookkeepIntent: AppIntent {
    static var title: LocalizedStringResource = "一句话智能记账"
    static var description = IntentDescription("用自然语言记账，如“吃饭花费20元”“打车三十五待报销”，自动匹配用户自定义分类并入账。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "记账内容", requestValueDialog: IntentDialog("请说或输入消费内容，例如“吃饭花费20元”"))
    var sentence: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            return .result(dialog: "请提供要记录的账单内容")
        }

        let prefs = PreferencesManager.shared
        let db = LocalSQLiteStore.shared
        let ledgers = db.loadLedgers()
        let activeId = !prefs.activeLedgerId.isEmpty ? prefs.activeLedgerId : (ledgers.first?.id ?? "")
        guard !activeId.isEmpty else {
            return .result(dialog: "请先打开 Heynote 登录账号")
        }

        let snap = db.loadSnapshot(activeLedgerId: activeId)
        let parsed = SmartBookkeepingParser.parse(
            sentence: clean,
            categories: snap.categories,
            accounts: snap.accounts
        )
        guard parsed.amountCents > 0 else {
            return .result(dialog: "未识别到有效金额，请重试，例如“午饭花了25元”")
        }

        let accId = parsed.matchedAccount?.id ?? snap.accounts.first?.id ?? ""
        guard !accId.isEmpty else {
            return .result(dialog: "当前账本还没有可用账户，请先在 Heynote 中同步账本")
        }

        let now = Date.nowMs
        let uid = prefs.savedUser?.id
        let tx = LedgerTransaction(
            id: LuminaFormat.genId("tx"),
            ledgerId: activeId,
            type: parsed.txType.rawValue,
            amountCents: parsed.amountCents,
            feeCents: 0,
            categoryId: parsed.matchedCategory?.id,
            accountId: accId,
            targetAccountId: nil,
            occurredAt: parsed.occurredAtMs,
            note: parsed.note,
            recurringRuleId: nil,
            isReimbursable: parsed.isReimbursable ? 1 : 0,
            excludeFromStats: parsed.excludeFromStats ? 1 : 0,
            createdBy: uid,
            updatedBy: uid,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
        db.saveTransactionWithBalance(tx, previous: nil)
        if parsed.isReimbursable && prefs.autoReimburseMemoEnabled, let userId = uid, !userId.isEmpty {
            let catName = parsed.matchedCategory?.name ?? parsed.txType.label
            let amountStr = LuminaFormat.yuan(parsed.amountCents)
            let dateStr = LuminaFormat.dotDateHour(fromMs: parsed.occurredAtMs)
            var lines = ["金额：\(amountStr)", "分类：\(catName)", "时间：\(dateStr)"]
            if !parsed.note.isEmpty { lines.append("备注：\(parsed.note)") }
            let memo = MemoItem(
                id: LuminaFormat.genId("memo"),
                userId: userId,
                title: "待报销 · \(catName) \(amountStr)",
                content: lines.joined(separator: "\n"),
                tag: "待报销",
                isPinned: 0,
                reminderAt: nil,
                linkedTxId: tx.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
            db.upsert(table: .memos, id: memo.id, scopeId: userId, updatedAt: now, deletedAt: nil, value: memo)
        }
        HeynoteIntentHelper.refreshWidget(activeLedgerId: activeId)

        let catName = parsed.matchedCategory?.name ?? parsed.txType.label
        let yuanStr = LuminaFormat.yuan(parsed.amountCents)
        return .result(dialog: "已记入\(parsed.txType.label) \(yuanStr) 到「\(catName)」")
    }
}

@available(iOS 16.0, *)
struct QuickAddBookkeepIntent: AppIntent {
    static var title: LocalizedStringResource = "快速记一笔"
    static var description = IntentDescription("指定金额、收支类型和分类快速记录一笔账单。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "金额（元）", requestValueDialog: IntentDialog("请输入金额（元）"))
    var amount: Double

    @Parameter(title: "是否为收入", default: false)
    var isIncome: Bool

    @Parameter(title: "分类名称")
    var categoryName: String?

    @Parameter(title: "备注")
    var note: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let cents = Int64((max(0, amount) * 100.0).rounded())
        guard cents > 0 else {
            return .result(dialog: "金额需大于 0")
        }
        let prefs = PreferencesManager.shared
        let db = LocalSQLiteStore.shared
        let ledgers = db.loadLedgers()
        let activeId = !prefs.activeLedgerId.isEmpty ? prefs.activeLedgerId : (ledgers.first?.id ?? "")
        guard !activeId.isEmpty else {
            return .result(dialog: "请先打开 Heynote 登录账号")
        }

        let snap = db.loadSnapshot(activeLedgerId: activeId)
        guard let acc = snap.accounts.first else {
            return .result(dialog: "未找到可用记账账户")
        }

        let txType: TransactionType = isIncome ? .income : .expense
        let hintText = [categoryName ?? "", note ?? ""].joined(separator: " ")
        let parsed = SmartBookkeepingParser.parse(sentence: hintText, categories: snap.categories, accounts: snap.accounts)
        let explicitCat = categoryName?.trimmingCharacters(in: .whitespaces).nilIfBlank.flatMap { name in
            snap.categories.first(where: { $0.enabled && $0.kind == txType.rawValue && $0.name.contains(name) })
        }
        let chosenCat = explicitCat ?? parsed.matchedCategory ?? snap.categories.first(where: { $0.enabled && $0.kind == txType.rawValue })

        let now = Date.nowMs
        let uid = prefs.savedUser?.id
        let tx = LedgerTransaction(
            id: LuminaFormat.genId("tx"),
            ledgerId: activeId,
            type: txType.rawValue,
            amountCents: cents,
            feeCents: 0,
            categoryId: chosenCat?.id,
            accountId: acc.id,
            targetAccountId: nil,
            occurredAt: now,
            note: note?.trimmingCharacters(in: .whitespaces) ?? "",
            recurringRuleId: nil,
            isReimbursable: 0,
            excludeFromStats: 0,
            createdBy: uid,
            updatedBy: uid,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
        db.saveTransactionWithBalance(tx, previous: nil)
        HeynoteIntentHelper.refreshWidget(activeLedgerId: activeId)

        let catLabel = chosenCat?.name ?? txType.label
        return .result(dialog: "已记入\(txType.label) \(LuminaFormat.yuan(cents)) 到「\(catLabel)」")
    }
}

@available(iOS 16.0, *)
struct ScreenshotBookkeepIntent: AppIntent {
    static var title: LocalizedStringResource = "截屏识别金额记账"
    static var description = IntentDescription("识别截屏里的金额数字并弹出记账选择框，配合 iPhone「轻点背面两下」或付款自动化一键记账。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "截屏图片")
    var screenshot: IntentFile?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let file = screenshot {
            let payload = await ScreenshotAmountOCR.recognize(imageData: file.data)
            WidgetSharedBridge.savePendingOCR(payload)
            if let top = payload.candidates.first {
                let topStr = String(format: "¥%.2f", top)
                return .result(dialog: "已识别到 \(payload.candidates.count) 个金额（首推 \(topStr)），请在 Heynote 中选择分类记账")
            }
            return .result(dialog: "正在打开 Heynote 截屏识别面板")
        } else {
            let empty = PendingOCRAmountPayload(candidates: [], suggestedNote: "", rawText: "", createdAtMs: Date.nowMs)
            WidgetSharedBridge.savePendingOCR(empty)
            return .result(dialog: "正在打开 Heynote 截屏识别记账")
        }
    }
}

@available(iOS 16.0, *)
struct HeynoteShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SmartTextBookkeepIntent(),
            phrases: [
                "用\(.applicationName)一句话记账",
                "用\(.applicationName)智能记账",
                "\(.applicationName)记一笔"
            ]
        )
        AppShortcut(
            intent: ScreenshotBookkeepIntent(),
            phrases: [
                "用\(.applicationName)截屏记账",
                "\(.applicationName)识别截图记账"
            ]
        )
    }
}

private enum HeynoteIntentHelper {
    static func refreshWidget(activeLedgerId: String) {
        let db = LocalSQLiteStore.shared
        let prefs = PreferencesManager.shared
        let ledgers = db.loadLedgers()
        let activeLedger = ledgers.first(where: { $0.id == activeLedgerId }) ?? ledgers.first
        let snap = db.loadSnapshot(activeLedgerId: activeLedgerId)

        let curYm = LuminaFormat.currentYm()
        let monthTxs = snap.transactions.filter { !$0.excluded && LuminaFormat.ym(fromMs: $0.occurredAt) == curYm }
        let exp = monthTxs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let inc = monthTxs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        let totalBudget = snap.budgets.first(where: { $0.yearMonth == curYm && $0.categoryId == nil })?.limitCents ?? 0
        let remaining = totalBudget > 0 ? (totalBudget - exp) : 0
        let ratio = totalBudget > 0 ? max(0.0, min(1.0, Double(remaining) / Double(totalBudget))) : 1.0
        let nearestAnn = snap.anniversaries
            .map { ($0, LunarCalendarHelper.computeCountdown(for: $0)) }
            .filter { $0.1.daysUntil >= 0 }
            .min { $0.1.daysUntil < $1.1.daysUntil }
        let pendingReimburse = snap.transactions.filter { $0.reimbursable && !$0.isReimbursed }.count

        WidgetSharedBridge.writeSnapshot(
            WidgetSharedSnapshot(
                ledgerName: activeLedger?.name ?? "默认账本",
                themeStyleRaw: prefs.themeStyleRaw,
                monthLabel: LuminaFormat.ymDisplay(curYm),
                monthExpenseCents: exp,
                monthIncomeCents: inc,
                monthBudgetLimitCents: totalBudget,
                budgetRemainingCents: remaining,
                budgetRatio: ratio,
                nearestAnniversaryTitle: nearestAnn?.0.title,
                nearestAnniversaryDays: nearestAnn?.1.daysUntil,
                pendingReimburseCount: pendingReimburse,
                updatedAtMs: Date.nowMs
            )
        )
    }
}

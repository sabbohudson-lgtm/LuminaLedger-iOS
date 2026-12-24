import Foundation
import SwiftUI
import UserNotifications

struct ToastBannerItem: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let isError: Bool
    let durationSec: Double
}

@MainActor
final class AppStore: ObservableObject {
    @Published var isLoggedIn: Bool = false
    @Published var currentUser: UserProfile? = nil
    @Published var savedAccounts: [SavedAccount] = []
    @Published var isAuthLoading: Bool = false
    @Published var authError: String? = nil

    @Published var ledgers: [LedgerBook] = []
    @Published var activeLedgerId: String = ""
    @Published var friendsState: FriendsState = FriendsState()
    @Published var snapshot: LedgerSnapshot = LedgerSnapshot()

    @Published var selectedMonth: String = LuminaFormat.currentYm()
    @Published var themeStyle: AppThemeStyle = .lavenderWhite
    @Published var hideAmounts: Bool = false
    @Published var hapticEnabled: Bool = true
    @Published var customBgPath: String? = nil
    @Published var customBgVeilAlpha: Double = 0.72
    @Published var assetCategories: [String] = PreferencesManager.defaultAssetCategories
    @Published var savingsLocations: [String] = PreferencesManager.defaultSavingsLocations
    @Published var dailyReminder: DailyReminderConfig = DailyReminderConfig()

    @Published var isSyncing: Bool = false
    @Published var banner: ToastBannerItem? = nil

    private let prefs = PreferencesManager.shared
    private let db = LocalSQLiteStore.shared
    private let api = CloudflareAPIClient.shared
    private var toastTask: Task<Void, Never>? = nil

    var activeLedger: LedgerBook? {
        ledgers.first(where: { $0.id == activeLedgerId }) ?? ledgers.first
    }

    var memberDisplayNameMap: [String: String] {
        var map: [String: String] = [:]
        for m in activeLedger?.members ?? [] {
            map[m.userId] = m.displayName.isEmpty ? m.username : m.displayName
        }
        return map
    }

    init() {
        themeStyle = AppThemeStyle.from(prefs.themeStyleRaw)
        hideAmounts = prefs.hideAmounts
        hapticEnabled = prefs.hapticEnabled
        customBgPath = prefs.customBgPath
        customBgVeilAlpha = prefs.customBgVeilAlpha
        assetCategories = prefs.assetCategories
        savingsLocations = prefs.savingsLocations
        dailyReminder = prefs.dailyReminder
        savedAccounts = prefs.savedAccounts

        let token = prefs.authToken
        if !token.isEmpty, let user = prefs.savedUser {
            isLoggedIn = true
            currentUser = user
            ledgers = db.loadLedgers()
            activeLedgerId = resolveActiveLedgerId(preferred: prefs.activeLedgerId, list: ledgers)
            reloadSnapshot()
            Task { await syncNow(forceFullPull: false, silent: true) }
            Task { await refreshFriends() }
        }
    }

    private func resolveActiveLedgerId(preferred: String, list: [LedgerBook]) -> String {
        if !preferred.isEmpty, list.contains(where: { $0.id == preferred }) { return preferred }
        return list.first?.id ?? ""
    }

    func reloadSnapshot() {
        snapshot = db.loadSnapshot(activeLedgerId: activeLedgerId)
        syncAllLocalReminders()
    }

    func showToast(_ message: String, isError: Bool = false, durationSec: Double = 0.9) {
        toastTask?.cancel()
        let item = ToastBannerItem(message: message, isError: isError, durationSec: durationSec)
        banner = item
        toastTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(durationSec * 1_000_000_000))
            if !Task.isCancelled && banner?.id == item.id {
                banner = nil
            }
        }
    }

    func onAppForeground() {
        guard isLoggedIn else { return }
        Task {
            await syncNow(forceFullPull: false, silent: true)
            await refreshFriends()
        }
    }

    // MARK: - Auth

    func login(username: String, password: String) async {
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.login(username: username, password: password)
            guard res.ok, let token = res.token, let user = res.user else {
                authError = res.error ?? "登录失败"
                isAuthLoading = false
                return
            }
            applyAuthSuccess(token: token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
            await refreshFriends()
        } catch {
            authError = error.localizedDescription
        }
        isAuthLoading = false
    }

    func register(username: String, password: String, displayName: String) async {
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.register(username: username, password: password, displayName: displayName)
            guard res.ok, let token = res.token, let user = res.user else {
                authError = res.error ?? "注册失败"
                isAuthLoading = false
                return
            }
            applyAuthSuccess(token: token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
        } catch {
            authError = error.localizedDescription
        }
        isAuthLoading = false
    }

    func switchToSavedAccount(_ acc: SavedAccount) async {
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.getMe(token: acc.token)
            guard res.ok, let user = res.user else {
                authError = res.error ?? "登录状态已过期，请重新输入密码"
                isAuthLoading = false
                return
            }
            applyAuthSuccess(token: acc.token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
            await refreshFriends()
            showToast("已切换至 \(user.displayName)")
        } catch {
            authError = error.localizedDescription
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
        isAuthLoading = false
    }

    func removeSavedAccount(_ userId: String) {
        prefs.removeSavedAccount(userId: userId)
        savedAccounts = prefs.savedAccounts
    }

    private func applyAuthSuccess(token: String, user: UserProfile, ledgers list: [LedgerBook]) {
        db.clearAll()
        prefs.saveSession(token: token, user: user)
        prefs.setLastSyncAtMs(0)
        db.replaceLedgers(list)
        savedAccounts = prefs.savedAccounts
        currentUser = user
        isLoggedIn = true
        ledgers = list
        activeLedgerId = resolveActiveLedgerId(preferred: "", list: list)
        prefs.activeLedgerId = activeLedgerId
        reloadSnapshot()
    }

    func logout() {
        prefs.clearSession()
        db.clearAll()
        isLoggedIn = false
        currentUser = nil
        ledgers = []
        activeLedgerId = ""
        friendsState = FriendsState()
        snapshot = LedgerSnapshot()
        savedAccounts = prefs.savedAccounts
    }

    // MARK: - Cloud Sync Engine

    func syncNow(forceFullPull: Bool = false, silent: Bool = true) async {
        let token = prefs.authToken
        guard isLoggedIn, !token.isEmpty, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            let lastSync = prefs.getLastSyncAtMs()
            let sinceForPull: Int64 = forceFullPull ? 0 : lastSync
            let localChanges = db.getChangesSince(lastSync)
            let prevLedgerIds = Set(ledgers.map { $0.id })

            let res = try await api.sync(token: token, lastSyncAt: sinceForPull, changes: localChanges)
            guard res.ok else {
                if !silent { showToast(res.error ?? "同步失败", isError: true, durationSec: 1.6) }
                return
            }

            if let u = res.user {
                currentUser = u
                prefs.saveSession(token: token, user: u)
                savedAccounts = prefs.savedAccounts
            }
            var hasNewLedger = false
            if let remoteLedgers = res.ledgers, !remoteLedgers.isEmpty {
                hasNewLedger = remoteLedgers.contains { !prevLedgerIds.contains($0.id) }
                db.replaceLedgers(remoteLedgers)
                ledgers = remoteLedgers
                activeLedgerId = resolveActiveLedgerId(preferred: activeLedgerId, list: remoteLedgers)
                prefs.activeLedgerId = activeLedgerId
            }
            if let changes = res.changes {
                db.applyRemoteChanges(changes)
            }

            if hasNewLedger && sinceForPull > 0 {
                let fullRes = try await api.sync(token: token, lastSyncAt: 0, changes: SyncPayload())
                if let fullChanges = fullRes.changes {
                    db.applyRemoteChanges(fullChanges)
                }
                prefs.setLastSyncAtMs(fullRes.serverTime ?? res.serverTime ?? Date.nowMs)
            } else {
                prefs.setLastSyncAtMs(res.serverTime ?? Date.nowMs)
            }

            reloadSnapshot()
            if !silent { showToast("已同步云端最新数据") }
        } catch {
            if !silent { showToast(error.localizedDescription, isError: true, durationSec: 1.8) }
        }
    }

    private func triggerBackgroundSync() {
        Task { await syncNow(forceFullPull: false, silent: true) }
    }

    // MARK: - Month & Ledger Switching

    func selectMonth(_ ym: String) {
        selectedMonth = ym
    }

    func shiftMonth(_ delta: Int) {
        selectedMonth = LuminaFormat.shiftYm(selectedMonth, byMonths: delta)
    }

    func selectLedger(_ id: String) {
        guard ledgers.contains(where: { $0.id == id }) else { return }
        activeLedgerId = id
        prefs.activeLedgerId = id
        reloadSnapshot()
    }

    // MARK: - Preferences & Appearance

    func toggleHideAmounts() {
        hideAmounts.toggle()
        prefs.hideAmounts = hideAmounts
    }

    func setThemeStyle(_ style: AppThemeStyle) {
        themeStyle = style
        prefs.themeStyleRaw = style.rawValue
    }

    func setHapticEnabled(_ enabled: Bool) {
        hapticEnabled = enabled
        prefs.hapticEnabled = enabled
    }

    func setCustomBackground(path: String?) {
        customBgPath = path
        prefs.customBgPath = path
        showToast(path == nil ? "已恢复默认主题背景" : "全局自定义背景已生效")
    }

    func setCustomBackgroundVeil(_ alpha: Double) {
        customBgVeilAlpha = alpha
        prefs.customBgVeilAlpha = alpha
    }

    // MARK: - Profile & Image Upload

    func updateProfile(displayName: String, motto: String, avatarUrl: String?) async {
        do {
            let res = try await api.updateProfile(token: prefs.authToken, displayName: displayName, motto: motto, avatarUrl: avatarUrl)
            if let u = res.user {
                currentUser = u
                prefs.saveSession(token: prefs.authToken, user: u)
                savedAccounts = prefs.savedAccounts
                showToast("个人资料已保存")
            }
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func uploadImageBase64(_ base64: String) async throws -> String {
        try await api.uploadImage(token: prefs.authToken, base64: base64)
    }

    // MARK: - Transactions (0.5s Pill Toast + Account Balance Sync)

    func saveTransaction(_ tx: LedgerTransaction) {
        let now = Date.nowMs
        let isEdit = !tx.id.isEmpty
        let prev = isEdit ? snapshot.transactions.first(where: { $0.id == tx.id }) : nil
        let finalTx = LedgerTransaction(
            id: isEdit ? tx.id : LuminaFormat.genId("tx"),
            ledgerId: tx.ledgerId.isEmpty ? activeLedgerId : tx.ledgerId,
            type: tx.type,
            amountCents: tx.amountCents,
            feeCents: tx.feeCents,
            categoryId: tx.txType == .transfer ? nil : tx.categoryId,
            accountId: tx.accountId,
            targetAccountId: tx.txType == .transfer ? tx.targetAccountId : nil,
            occurredAt: tx.occurredAt,
            note: tx.note.trimmingCharacters(in: .whitespaces),
            recurringRuleId: tx.recurringRuleId ?? prev?.recurringRuleId,
            createdBy: prev?.createdBy ?? currentUser?.id,
            updatedBy: currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.saveTransactionWithBalance(finalTx, previous: prev)
        let txYm = LuminaFormat.ym(fromMs: finalTx.occurredAt)
        if txYm != selectedMonth {
            selectedMonth = txYm
        }
        reloadSnapshot()
        showToast(isEdit ? "账单已更新" : "已记一笔", durationSec: 0.5)
        triggerBackgroundSync()
    }

    func deleteTransaction(_ id: String) {
        guard var target = snapshot.transactions.first(where: { $0.id == id }) else { return }
        let prev = target
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        target.updatedBy = currentUser?.id
        db.saveTransactionWithBalance(target, previous: prev)
        reloadSnapshot()
        showToast("账单已删除", durationSec: 0.7)
        triggerBackgroundSync()
    }

    // MARK: - Categories

    func saveCategory(_ cat: Category) {
        let now = Date.nowMs
        let isEdit = !cat.id.isEmpty
        let prev = isEdit ? snapshot.categories.first(where: { $0.id == cat.id }) : nil
        let finalCat = Category(
            id: isEdit ? cat.id : LuminaFormat.genId("cat"),
            ledgerId: cat.ledgerId.isEmpty ? activeLedgerId : cat.ledgerId,
            name: cat.name.trimmingCharacters(in: .whitespaces),
            kind: cat.kind,
            iconKey: cat.iconKey,
            colorHex: cat.colorHex,
            isSystem: prev?.isSystem ?? 0,
            isEnabled: cat.isEnabled,
            sortOrder: isEdit ? cat.sortOrder : ((snapshot.categories.map { $0.sortOrder }.max() ?? 0) + 1),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .categories, id: finalCat.id, scopeId: finalCat.ledgerId, updatedAt: now, deletedAt: nil, value: finalCat)
        reloadSnapshot()
        showToast(isEdit ? "分类已更新" : "分类已创建")
        triggerBackgroundSync()
    }

    func toggleCategoryEnabled(_ cat: Category, enabled: Bool) {
        var updated = cat
        updated.isEnabled = enabled ? 1 : 0
        updated.updatedAt = Date.nowMs
        db.upsert(table: .categories, id: updated.id, scopeId: updated.ledgerId, updatedAt: updated.updatedAt, deletedAt: nil, value: updated)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func deleteCategory(_ id: String) {
        guard var cat = snapshot.categories.first(where: { $0.id == id }), !cat.isOtherCategory else { return }
        let now = Date.nowMs
        cat.deletedAt = now
        cat.updatedAt = now
        db.upsert(table: .categories, id: cat.id, scopeId: cat.ledgerId, updatedAt: now, deletedAt: now, value: cat)
        reloadSnapshot()
        showToast("分类已删除")
        triggerBackgroundSync()
    }

    // MARK: - Budgets & Recurring Bills

    func saveBudget(yearMonth: String, categoryId: String?, limitCents: Int64) {
        let now = Date.nowMs
        let existing = snapshot.budgets.first(where: { $0.yearMonth == yearMonth && $0.categoryId == categoryId })
        let row = Budget(
            id: existing?.id ?? LuminaFormat.genId("bud"),
            ledgerId: activeLedgerId,
            yearMonth: yearMonth,
            categoryId: categoryId,
            limitCents: limitCents,
            alertThreshold: existing?.alertThreshold ?? 0.8,
            createdBy: existing?.createdBy ?? currentUser?.id,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .budgets, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast("预算已保存")
        triggerBackgroundSync()
    }

    func deleteBudget(_ id: String) {
        guard var target = snapshot.budgets.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .budgets, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("预算已删除")
        triggerBackgroundSync()
    }

    func saveRecurringBill(_ bill: RecurringBill) {
        let now = Date.nowMs
        let isEdit = !bill.id.isEmpty
        let prev = isEdit ? snapshot.recurringBills.first(where: { $0.id == bill.id }) : nil
        let row = RecurringBill(
            id: isEdit ? bill.id : LuminaFormat.genId("rec"),
            ledgerId: activeLedgerId,
            title: bill.title.trimmingCharacters(in: .whitespaces),
            type: bill.type,
            amountCents: bill.amountCents,
            categoryId: bill.categoryId,
            accountId: bill.accountId,
            targetAccountId: bill.targetAccountId,
            frequency: bill.frequency,
            dayOfPeriod: bill.dayOfPeriod,
            nextRunAt: bill.nextRunAt > 0 ? bill.nextRunAt : now,
            totalInstallments: bill.totalInstallments,
            completedInstallments: bill.completedInstallments,
            autoPost: bill.autoPost,
            isActive: bill.isActive,
            note: bill.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .recurringBills, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "周期账单已更新" : "周期账单已创建")
        triggerBackgroundSync()
    }

    func executeRecurringBill(_ bill: RecurringBill) {
        let now = Date.nowMs
        saveTransaction(
            LedgerTransaction(
                id: "",
                ledgerId: activeLedgerId,
                type: bill.type,
                amountCents: bill.amountCents,
                feeCents: 0,
                categoryId: bill.categoryId,
                accountId: bill.accountId,
                targetAccountId: bill.targetAccountId,
                occurredAt: now,
                note: bill.note.isEmpty ? bill.title : "\(bill.title) · \(bill.note)",
                recurringRuleId: bill.id,
                createdBy: currentUser?.id,
                updatedBy: currentUser?.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
        )
        var next = bill
        let cal = Calendar.current
        let base = Date(ms: bill.nextRunAt > 0 ? bill.nextRunAt : now)
        let nextDate: Date
        switch bill.frequency {
        case "WEEKLY": nextDate = cal.date(byAdding: .day, value: 7, to: base) ?? base
        case "YEARLY": nextDate = cal.date(byAdding: .year, value: 1, to: base) ?? base
        default: nextDate = cal.date(byAdding: .month, value: 1, to: base) ?? base
        }
        next.completedInstallments += 1
        next.nextRunAt = nextDate.ms
        next.updatedAt = now
        db.upsert(table: .recurringBills, id: next.id, scopeId: next.ledgerId, updatedAt: now, deletedAt: nil, value: next)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func deleteRecurringBill(_ id: String) {
        guard var target = snapshot.recurringBills.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .recurringBills, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除周期账单")
        triggerBackgroundSync()
    }

    // MARK: - Owned Assets (Independent of Transactions)

    func saveOwnedAsset(_ asset: OwnedAsset, alsoRecordBill: Bool = false, billAccountId: String? = nil, billCategoryId: String? = nil) {
        let now = Date.nowMs
        let isEdit = !asset.id.isEmpty
        let prev = isEdit ? snapshot.ownedAssets.first(where: { $0.id == asset.id }) : nil
        let row = OwnedAsset(
            id: isEdit ? asset.id : LuminaFormat.genId("ast"),
            ledgerId: activeLedgerId,
            ownerTag: asset.ownerTag,
            name: asset.name.trimmingCharacters(in: .whitespaces),
            category: asset.category,
            priceCents: asset.priceCents,
            purchaseDate: asset.purchaseDate,
            expiryDate: asset.expiryDate,
            status: asset.status,
            extrasJson: asset.extrasJson,
            imageBase64: asset.imageBase64,
            note: asset.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .ownedAssets, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        if alsoRecordBill && !isEdit && row.priceCents > 0, let accId = billAccountId, !accId.isEmpty {
            saveTransaction(
                LedgerTransaction(
                    id: "",
                    ledgerId: activeLedgerId,
                    type: "EXPENSE",
                    amountCents: row.priceCents,
                    feeCents: 0,
                    categoryId: billCategoryId,
                    accountId: accId,
                    targetAccountId: nil,
                    occurredAt: LuminaFormat.occurredAtMs(forDate: LuminaFormat.date(fromYmd: row.purchaseDate)),
                    note: "购入资产：\(row.name)",
                    recurringRuleId: nil,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now,
                    updatedAt: now,
                    deletedAt: nil
                )
            )
        } else {
            reloadSnapshot()
            showToast(isEdit ? "资产已更新" : "资产已录入")
            triggerBackgroundSync()
        }
    }

    func deleteOwnedAsset(_ id: String) {
        guard var target = snapshot.ownedAssets.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .ownedAssets, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除资产")
        triggerBackgroundSync()
    }

    func saveAssetCategories(_ list: [String]) {
        prefs.assetCategories = list
        assetCategories = prefs.assetCategories
    }

    // MARK: - Savings Plans & Records

    func saveSavingsPlan(_ plan: SavingsPlan) {
        let now = Date.nowMs
        let isEdit = !plan.id.isEmpty
        let prev = isEdit ? snapshot.savingsPlans.first(where: { $0.id == plan.id }) : nil
        let row = SavingsPlan(
            id: isEdit ? plan.id : LuminaFormat.genId("svp"),
            ledgerId: activeLedgerId,
            name: plan.name.trimmingCharacters(in: .whitespaces),
            targetCents: plan.targetCents,
            defaultLocation: plan.defaultLocation,
            targetDate: plan.targetDate,
            autoDepositEnabled: plan.autoDepositEnabled,
            depositFrequency: plan.depositFrequency,
            depositAmountCents: plan.depositAmountCents,
            depositDayOfPeriod: plan.depositDayOfPeriod,
            nextDepositAt: plan.nextDepositAt,
            colorHex: plan.colorHex,
            iconKey: plan.iconKey,
            note: plan.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .savingsPlans, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "存钱计划已更新" : "存钱计划已创建")
        triggerBackgroundSync()
    }

    func deleteSavingsPlan(_ id: String) {
        guard var target = snapshot.savingsPlans.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .savingsPlans, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        for var rec in snapshot.savingsRecords where rec.planId == id {
            rec.deletedAt = now
            rec.updatedAt = now
            db.upsert(table: .savingsRecords, id: rec.id, scopeId: rec.ledgerId, updatedAt: now, deletedAt: now, value: rec)
        }
        reloadSnapshot()
        showToast("存钱计划已删除")
        triggerBackgroundSync()
    }

    func saveSavingsRecord(_ rec: SavingsRecord) {
        let now = Date.nowMs
        let isEdit = !rec.id.isEmpty
        let prev = isEdit ? snapshot.savingsRecords.first(where: { $0.id == rec.id }) : nil
        let row = SavingsRecord(
            id: isEdit ? rec.id : LuminaFormat.genId("svr"),
            planId: rec.planId,
            ledgerId: activeLedgerId,
            type: rec.type,
            amountCents: rec.amountCents,
            locationName: rec.locationName,
            occurredAt: rec.occurredAt,
            isAuto: rec.isAuto,
            note: rec.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .savingsRecords, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(row.type == "DEPOSIT" ? "已存入一笔" : "已取出一笔", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func deleteSavingsRecord(_ id: String) {
        guard var target = snapshot.savingsRecords.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .savingsRecords, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("存钱明细已删除")
        triggerBackgroundSync()
    }

    func saveSavingsLocations(_ list: [String]) {
        prefs.savingsLocations = list
        savingsLocations = prefs.savingsLocations
    }

    // MARK: - Anniversaries & Memos

    func saveAnniversary(_ item: AnniversaryItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.anniversaries.first(where: { $0.id == item.id }) : nil
        let row = AnniversaryItem(
            id: isEdit ? item.id : LuminaFormat.genId("ann"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            category: item.category,
            isLunar: item.isLunar,
            year: item.year,
            month: item.month,
            day: item.day,
            isLeapMonth: item.isLeapMonth,
            repeatYearly: item.repeatYearly,
            isPinned: item.isPinned,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            reminderAt: item.reminderAt,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .anniversaries, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "纪念日已更新" : "已添加纪念日")
        triggerBackgroundSync()
    }

    func deleteAnniversary(_ id: String) {
        guard var target = snapshot.anniversaries.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .anniversaries, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["ann_\(id)"])
        reloadSnapshot()
        showToast("已删除纪念日")
        triggerBackgroundSync()
    }

    func saveMemo(_ item: MemoItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.memos.first(where: { $0.id == item.id }) : nil
        let row = MemoItem(
            id: isEdit ? item.id : LuminaFormat.genId("memo"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            content: item.content,
            tag: item.tag,
            colorHex: item.colorHex,
            isPinned: item.isPinned,
            reminderAt: item.reminderAt,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .memos, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "备忘录已更新" : "备忘录已保存")
        triggerBackgroundSync()
    }

    func deleteMemo(_ id: String) {
        guard var target = snapshot.memos.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .memos, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["memo_\(id)"])
        reloadSnapshot()
        showToast("已删除备忘录")
        triggerBackgroundSync()
    }

    // MARK: - Expiry Items

    func saveExpiryItem(_ item: ExpiryItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.expiryItems.first(where: { $0.id == item.id }) : nil
        let row = ExpiryItem(
            id: isEdit ? item.id : LuminaFormat.genId("exp"),
            userId: uid,
            name: item.name.trimmingCharacters(in: .whitespaces),
            itemType: item.itemType,
            category: item.category,
            startDate: item.startDate,
            durationValue: item.durationValue,
            durationUnit: item.durationUnit,
            expireDate: item.expireDate,
            priceCents: item.priceCents,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .expiryItems, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "到期记录已更新" : "已添加到期记录")
        triggerBackgroundSync()
    }

    func deleteExpiryItem(_ id: String) {
        guard var target = snapshot.expiryItems.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .expiryItems, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除该记录")
        triggerBackgroundSync()
    }

    // MARK: - Timeline Events & Todo Tasks

    func saveTimelineEvent(_ item: TimelineEvent) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.timelineEvents.first(where: { $0.id == item.id }) : nil
        let row = TimelineEvent(
            id: isEdit ? item.id : LuminaFormat.genId("tl"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            eventDate: item.eventDate,
            startTime: item.startTime,
            endTime: item.endTime?.nilIfBlank,
            durationSeconds: item.durationSeconds,
            category: item.category,
            iconKey: item.iconKey,
            colorHex: item.colorHex,
            repeatRule: item.repeatRule.trimmingCharacters(in: .whitespaces),
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .timelineEvents, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "时间线记录已更新" : "已记录到时间线", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func deleteTimelineEvent(_ id: String) {
        guard var target = snapshot.timelineEvents.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .timelineEvents, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除时间线记录")
        triggerBackgroundSync()
    }

    func saveTodoTask(_ item: TodoTask) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.todoTasks.first(where: { $0.id == item.id }) : nil
        let row = TodoTask(
            id: isEdit ? item.id : LuminaFormat.genId("td"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            category: item.category,
            dueDate: item.dueDate?.nilIfBlank,
            dueTime: item.dueTime?.nilIfBlank,
            repeatLabel: item.repeatLabel.trimmingCharacters(in: .whitespaces),
            subtasksJson: item.subtasksJson,
            isCompleted: item.isCompleted,
            completedAt: item.completedAt,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .todoTasks, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "待办已更新" : "已添加待办任务", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func toggleTodoCompleted(_ item: TodoTask) {
        var next = item
        let now = Date.nowMs
        if item.completed {
            next.isCompleted = 0
            next.completedAt = nil
        } else {
            next.isCompleted = 1
            next.completedAt = now
        }
        next.updatedAt = now
        db.upsert(table: .todoTasks, id: next.id, scopeId: next.userId, updatedAt: now, deletedAt: nil, value: next)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func deleteTodoTask(_ id: String) {
        guard var target = snapshot.todoTasks.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .todoTasks, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除待办任务")
        triggerBackgroundSync()
    }

    // MARK: - Friends & Multi-Ledgers

    func refreshFriends() async {
        guard isLoggedIn else { return }
        do {
            let res = try await api.getFriends(token: prefs.authToken)
            friendsState = FriendsState(
                friends: res.friends ?? [],
                incoming: res.incoming ?? [],
                outgoing: res.outgoing ?? []
            )
        } catch {}
    }

    func sendFriendRequest(_ username: String) async {
        do {
            let res = try await api.sendFriendRequest(token: prefs.authToken, username: username)
            await refreshFriends()
            showToast(res.message ?? "好友申请已发送")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func respondFriendRequest(friendshipId: String, accept: Bool) async {
        do {
            _ = try await api.respondFriendRequest(token: prefs.authToken, friendshipId: friendshipId, accept: accept)
            await refreshFriends()
            showToast(accept ? "已同意好友申请" : "已拒绝申请")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func removeFriend(_ friendshipId: String) async {
        do {
            _ = try await api.removeFriend(token: prefs.authToken, friendshipId: friendshipId)
            await refreshFriends()
            showToast("已移除好友")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func createLedger(name: String, description: String, isShared: Bool, colorHex: String) async {
        do {
            let res = try await api.createLedger(token: prefs.authToken, name: name, description: description, isShared: isShared, colorHex: colorHex)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            if let newId = res.ledgerId {
                activeLedgerId = newId
                prefs.activeLedgerId = newId
            }
            await syncNow(forceFullPull: true, silent: true)
            showToast("账本已创建")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func renameLedger(ledgerId: String, name: String, description: String) async {
        do {
            let res = try await api.updateLedger(token: prefs.authToken, ledgerId: ledgerId, name: name, description: description)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("账本已更新")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func deleteLedger(_ ledgerId: String) async {
        do {
            let res = try await api.deleteLedger(token: prefs.authToken, ledgerId: ledgerId)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
                activeLedgerId = resolveActiveLedgerId(preferred: activeLedgerId, list: list)
                prefs.activeLedgerId = activeLedgerId
                reloadSnapshot()
            }
            showToast("账本已删除")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func shareLedger(ledgerId: String, friendUserId: String) async {
        do {
            let res = try await api.shareLedger(token: prefs.authToken, ledgerId: ledgerId, friendUserId: friendUserId)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("已共享给好友")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func removeLedgerMember(ledgerId: String, memberUserId: String) async {
        do {
            let res = try await api.removeLedgerMember(token: prefs.authToken, ledgerId: ledgerId, memberUserId: memberUserId)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("已移除成员")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    // MARK: - Local iOS Notifications (Daily + Anniversary + Memo)

    func updateDailyReminder(_ cfg: DailyReminderConfig) {
        dailyReminder = cfg
        prefs.dailyReminder = cfg
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily_ledger_reminder"])
        if cfg.enabled {
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                guard granted else { return }
                let content = UNMutableNotificationContent()
                content.title = "随手记提醒"
                content.body = cfg.message
                content.sound = .default
                var dateComp = DateComponents()
                dateComp.hour = cfg.hour
                dateComp.minute = cfg.minute
                let trigger = UNCalendarNotificationTrigger(dateMatching: dateComp, repeats: true)
                let req = UNNotificationRequest(identifier: "daily_ledger_reminder", content: content, trigger: trigger)
                center.add(req)
            }
        }
        showToast(cfg.enabled ? "已开启每日 \(cfg.formattedTime) 提醒" : "已关闭每日记账提醒")
    }

    func sendTestNotification() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "随手记测试通知"
            content.body = "通知权限正常，到点将准时提醒您记账与纪念日。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            center.add(UNNotificationRequest(identifier: "test_notif_\(UUID().uuidString)", content: content, trigger: trigger))
        }
        showToast("2 秒后将弹出测试通知")
    }

    func syncAllLocalReminders() {
        let center = UNUserNotificationCenter.current()
        let nowMs = Date.nowMs
        for ann in snapshot.anniversaries {
            let reqId = "ann_\(ann.id)"
            center.removePendingNotificationRequests(withIdentifiers: [reqId])
            if let rem = ann.reminderAt, rem > nowMs {
                scheduleOneShotNotification(id: reqId, title: "纪念日提醒 · \(ann.title)", body: ann.note.isEmpty ? "重要日子即将到来" : ann.note, atMs: rem)
            }
        }
        for memo in snapshot.memos {
            let reqId = "memo_\(memo.id)"
            center.removePendingNotificationRequests(withIdentifiers: [reqId])
            if let rem = memo.reminderAt, rem > nowMs {
                scheduleOneShotNotification(id: reqId, title: "备忘录提醒 · \(memo.title.isEmpty ? memo.tag : memo.title)", body: memo.content.isEmpty ? "记得查看这条备忘录" : memo.content, atMs: rem)
            }
        }
    }

    private func scheduleOneShotNotification(id: String, title: String, body: String, atMs: Int64) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(ms: atMs))
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

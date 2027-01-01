import Foundation
import SwiftUI
import UserNotifications

struct ToastBannerItem: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let isError: Bool
    let durationSec: Double
}

final class HeynoteNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge, .list])
    }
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
    @Published var autoReimburseMemoEnabled: Bool = true
    @Published var customBgPath: String? = nil
    @Published var customBgVeilAlpha: Double = 0.72
    @Published var assetCategories: [String] = PreferencesManager.defaultAssetCategories
    @Published var savingsLocations: [String] = PreferencesManager.defaultSavingsLocations
    @Published var goodItemChannels: [String] = PreferencesManager.defaultGoodItemChannels
    @Published var goodItemCategories: [String] = PreferencesManager.defaultGoodItemCategories
    @Published var dailyReminder: DailyReminderConfig = DailyReminderConfig()
    @Published var customReminders: [CustomDateReminder] = []

    @Published var isSyncing: Bool = false
    @Published var banner: ToastBannerItem? = nil

    private let prefs = PreferencesManager.shared
    private let db = LocalSQLiteStore.shared
    private let api = CloudflareAPIClient.shared
    private let notifDelegate = HeynoteNotificationDelegate()
    private var toastTask: Task<Void, Never>? = nil
    private var pendingAutoSync: Bool = false
    private var pendingForceFullPull: Bool = false
    private let currentSyncSchemaVersion: Int = 3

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
        UNUserNotificationCenter.current().delegate = notifDelegate
        themeStyle = AppThemeStyle.from(prefs.themeStyleRaw)
        hideAmounts = prefs.hideAmounts
        hapticEnabled = prefs.hapticEnabled
        autoReimburseMemoEnabled = prefs.autoReimburseMemoEnabled
        customBgPath = prefs.customBgPath
        customBgVeilAlpha = prefs.customBgVeilAlpha
        assetCategories = prefs.assetCategories
        savingsLocations = prefs.savingsLocations
        goodItemChannels = prefs.goodItemChannels
        goodItemCategories = prefs.goodItemCategories
        dailyReminder = prefs.dailyReminder
        customReminders = prefs.customReminders
        savedAccounts = prefs.savedAccounts

        let token = prefs.authToken
        if !token.isEmpty, let user = prefs.savedUser {
            isLoggedIn = true
            currentUser = user
            ledgers = db.loadLedgers()
            activeLedgerId = resolveActiveLedgerId(preferred: prefs.activeLedgerId, list: ledgers)
            reloadSnapshot()
            processDueAutoRecurringBills()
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
        processDueAutoRecurringBills()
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
        guard isLoggedIn, !token.isEmpty else { return }
        if isSyncing {
            pendingAutoSync = true
            if forceFullPull { pendingForceFullPull = true }
            return
        }
        isSyncing = true

        do {
            let lastSync = prefs.getLastSyncAtMs()
            let needsSchemaFullPull = prefs.syncSchemaVersion < currentSyncSchemaVersion
            let effectiveFullPull = forceFullPull || needsSchemaFullPull
            let sinceForPull: Int64 = effectiveFullPull ? 0 : lastSync
            // 60-second safety overlap prevents minor device clock skew from skipping freshly saved local changes
            let localSince: Int64 = lastSync > 60_000 ? lastSync - 60_000 : 0
            let localChanges = db.getChangesSince(localSince)
            let prevLedgerIds = Set(ledgers.map { $0.id })

            let res = try await api.sync(token: token, lastSyncAt: sinceForPull, changes: localChanges)
            guard res.ok else {
                if !silent { showToast(res.error ?? "同步失败", isError: true, durationSec: 1.6) }
                isSyncing = false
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
            if needsSchemaFullPull {
                prefs.syncSchemaVersion = currentSyncSchemaVersion
            }

            reloadSnapshot()
            if !silent { showToast("已同步云端最新数据") }
        } catch {
            if !silent { showToast(error.localizedDescription, isError: true, durationSec: 1.8) }
        }

        isSyncing = false
        if pendingAutoSync {
            let nextFull = pendingForceFullPull
            pendingAutoSync = false
            pendingForceFullPull = false
            await syncNow(forceFullPull: nextFull, silent: true)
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

    func setAutoReimburseMemoEnabled(_ enabled: Bool) {
        autoReimburseMemoEnabled = enabled
        prefs.autoReimburseMemoEnabled = enabled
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

    // MARK: - Transactions (0.5s Pill Toast + Account Balance Sync + Installments + Reimburse Memo)

    func saveTransaction(
        _ tx: LedgerTransaction,
        installmentCount: Int = 1,
        installmentRepayDay: Int? = nil,
        installmentShortMonthAdvance: Int = 0,
        installmentStartDate: Date? = nil
    ) {
        let now = Date.nowMs
        let isEdit = !tx.id.isEmpty
        let lid = tx.ledgerId.isEmpty ? activeLedgerId : tx.ledgerId
        let trimmedNote = tx.note.trimmingCharacters(in: .whitespaces)
        let catName = tx.categoryId.flatMap { cid in snapshot.categories.first(where: { $0.id == cid })?.name } ?? tx.txType.label

        // Multi-period installment creation with automatic past-period backfill
        if !isEdit && installmentCount > 1 && tx.txType != .transfer {
            let periods = max(2, min(60, installmentCount))
            let startDate = installmentStartDate ?? Date(ms: tx.occurredAt)
            let cal = Calendar.current
            let startComps = cal.dateComponents([.year, .month, .day], from: startDate)
            let startYear = startComps.year ?? cal.component(.year, from: Date())
            let startMonth = startComps.month ?? cal.component(.month, from: Date())
            let repayDay = max(1, min(31, installmentRepayDay ?? (startComps.day ?? 1)))

            let todayComps = cal.dateComponents([.year, .month], from: Date())
            let curYear = todayComps.year ?? startYear
            let curMonth = todayComps.month ?? startMonth
            let monthsElapsed = (curYear - startYear) * 12 + (curMonth - startMonth)
            // Backfill past months + current month (clamped to 1...periods)
            let toGenerate = max(1, min(periods, monthsElapsed + 1))

            let ruleId = LuminaFormat.genId("rec")
            let baseLabel = trimmedNote.isEmpty ? catName : trimmedNote

            // Split amount evenly (first period absorbs remainder if not divisible) or keep per-period?
            // Matches Android: total amount entered is split per period when >= periods, or wait:
            // On Android QuickAdd: entered amount is the TOTAL amount, perPeriod = total / periods (remainder on first)
            // Wait — let's check: user says "比如今天记录的520元，但用户实际上是9月开始的，12月才开始记录，那么用户相当于已经前面还了3期了，这三期账单记录到对应月份，以及当前的记录到当前月份" -> per-period amount = amountCents!
            // Actually let's check: on Android each installment period records perPeriodCents = tx.amountCents (each period's bill amount).
            let perPeriodCents = tx.amountCents
            var lastGeneratedMs = tx.occurredAt

            for idx in 0..<toGenerate {
                let totalM = (startYear * 12 + (startMonth - 1)) + idx
                let y = totalM / 12
                let m = (totalM % 12) + 1
                let d = LuminaFormat.resolveRecurringDayInMonth(
                    year: y,
                    month: m,
                    desiredDay: repayDay,
                    shortMonthAdvanceDays: installmentShortMonthAdvance
                )
                let occDate = LuminaFormat.dateForYmd(year: y, month: m, day: d, hour: 10, minute: 0)
                let occMs = occDate.ms
                lastGeneratedMs = occMs
                let periodNote = baseLabel.isEmpty ? "分期第\(idx + 1)/\(periods)期" : "\(baseLabel) (第\(idx + 1)/\(periods)期)"
                let partTx = LedgerTransaction(
                    id: LuminaFormat.genId("tx"),
                    ledgerId: lid,
                    type: tx.type,
                    amountCents: perPeriodCents,
                    feeCents: idx == 0 ? tx.feeCents : 0,
                    categoryId: tx.categoryId,
                    accountId: tx.accountId,
                    targetAccountId: nil,
                    occurredAt: occMs,
                    note: periodNote,
                    recurringRuleId: ruleId,
                    isReimbursable: tx.isReimbursable,
                    excludeFromStats: tx.excludeFromStats,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now + Int64(idx),
                    updatedAt: now + Int64(idx),
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(partTx, previous: nil)
            }

            let nextTotalM = (startYear * 12 + (startMonth - 1)) + toGenerate
            let nextY = nextTotalM / 12
            let nextM = (nextTotalM % 12) + 1
            let nextD = LuminaFormat.resolveRecurringDayInMonth(
                year: nextY,
                month: nextM,
                desiredDay: repayDay,
                shortMonthAdvanceDays: installmentShortMonthAdvance
            )
            let nextRunMs = LuminaFormat.dateForYmd(year: nextY, month: nextM, day: nextD, hour: 9, minute: 0).ms

            let rule = RecurringBill(
                id: ruleId,
                ledgerId: lid,
                title: "\(baseLabel)（\(periods)期分期）",
                type: tx.type,
                amountCents: perPeriodCents,
                categoryId: tx.categoryId,
                accountId: tx.accountId,
                targetAccountId: nil,
                frequency: "INSTALLMENT",
                dayOfPeriod: repayDay,
                shortMonthAdvanceDays: installmentShortMonthAdvance,
                customMonths: "",
                customWeekdays: "",
                endDate: nil,
                nextRunAt: nextRunMs,
                totalInstallments: periods,
                completedInstallments: toGenerate,
                autoPost: 1,
                isActive: toGenerate >= periods ? 0 : 1,
                note: trimmedNote,
                createdBy: currentUser?.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
            db.upsert(table: .recurringBills, id: rule.id, scopeId: rule.ledgerId, updatedAt: now, deletedAt: nil, value: rule)

            if tx.reimbursable && autoReimburseMemoEnabled {
                createReimburseMemoIfNeeded(
                    amountCents: perPeriodCents,
                    categoryName: catName,
                    note: "\(baseLabel)（\(periods)期分期，已入账\(toGenerate)期）",
                    occurredAt: lastGeneratedMs
                )
            }

            let txYm = LuminaFormat.ym(fromMs: lastGeneratedMs)
            if txYm != selectedMonth { selectedMonth = txYm }
            reloadSnapshot()
            if toGenerate > 1 {
                showToast("已分期：补录前\(toGenerate - 1)期并记入本期（共\(toGenerate)/\(periods)期）", durationSec: 1.4)
            } else {
                showToast("已创建 \(periods) 期分期并记入第 1 期", durationSec: 1.0)
            }
            triggerBackgroundSync()
            return
        }

        let prev = isEdit ? snapshot.transactions.first(where: { $0.id == tx.id }) : nil
        let finalTx = LedgerTransaction(
            id: isEdit ? tx.id : LuminaFormat.genId("tx"),
            ledgerId: lid,
            type: tx.type,
            amountCents: tx.amountCents,
            feeCents: tx.feeCents,
            categoryId: tx.txType == .transfer ? nil : tx.categoryId,
            accountId: tx.accountId,
            targetAccountId: tx.txType == .transfer ? tx.targetAccountId : nil,
            occurredAt: tx.occurredAt,
            note: trimmedNote,
            recurringRuleId: tx.recurringRuleId ?? prev?.recurringRuleId,
            isReimbursable: tx.isReimbursable,
            excludeFromStats: tx.excludeFromStats,
            createdBy: prev?.createdBy ?? currentUser?.id,
            updatedBy: currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.saveTransactionWithBalance(finalTx, previous: prev)

        // Auto-create "待报销" memo when marked reimbursable
        let newlyReimbursable = finalTx.reimbursable && (!isEdit || prev?.reimbursable != true)
        if newlyReimbursable && autoReimburseMemoEnabled {
            createReimburseMemoIfNeeded(
                amountCents: finalTx.amountCents,
                categoryName: catName,
                note: finalTx.note,
                occurredAt: finalTx.occurredAt
            )
        }

        let txYm = LuminaFormat.ym(fromMs: finalTx.occurredAt)
        if txYm != selectedMonth {
            selectedMonth = txYm
        }
        reloadSnapshot()
        if finalTx.excluded {
            showToast(isEdit ? "账单已更新（不入账）" : "已记录（不入账）", durationSec: 0.7)
        } else {
            showToast(isEdit ? "账单已更新" : "已记一笔", durationSec: 0.5)
        }
        triggerBackgroundSync()
    }

    private func createReimburseMemoIfNeeded(amountCents: Int64, categoryName: String, note: String, occurredAt: Int64) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let dateStr = LuminaFormat.dotDateHour(fromMs: occurredAt)
        let amountStr = LuminaFormat.yuan(amountCents)
        let title = "待报销 · \(categoryName) \(amountStr)"
        var lines = [
            "金额：\(amountStr)",
            "分类：\(categoryName)",
            "时间：\(dateStr)"
        ]
        if !note.isEmpty { lines.append("备注：\(note)") }
        let memo = MemoItem(
            id: LuminaFormat.genId("memo"),
            userId: uid,
            title: title,
            content: lines.joined(separator: "\n"),
            tag: "待报销",
            colorHex: "#FFF8EC",
            isPinned: 0,
            reminderAt: nil,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .memos, id: memo.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: memo)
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
        let computedNext = LuminaFormat.computeNextRecurringRunAt(
            frequency: bill.frequency,
            dayOfPeriod: bill.dayOfPeriod,
            shortMonthAdvanceDays: bill.shortMonthAdvanceDays,
            customMonthsCsv: bill.customMonths,
            customWeekdaysCsv: bill.customWeekdays,
            endDate: bill.endDate,
            afterMs: now,
            includeStartDay: true
        )
        let finalNextRunAt = bill.nextRunAt > 0 ? bill.nextRunAt : computedNext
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
            dayOfPeriod: max(1, min(31, bill.dayOfPeriod)),
            shortMonthAdvanceDays: max(0, min(10, bill.shortMonthAdvanceDays)),
            customMonths: bill.customMonths.trimmingCharacters(in: .whitespaces),
            customWeekdays: bill.customWeekdays.trimmingCharacters(in: .whitespaces),
            endDate: bill.endDate?.nilIfBlank,
            nextRunAt: finalNextRunAt,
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
        if bill.isCompletedInstallment {
            showToast("该分期账单已全部还清", isError: false, durationSec: 1.2)
            return
        }
        if bill.isExpiredByEndDate {
            showToast("该周期账单已超过截止日期", isError: true, durationSec: 1.4)
            return
        }
        let now = Date.nowMs
        let periodLabel = bill.totalInstallments > 0 ? " (第\(bill.completedInstallments + 1)/\(bill.totalInstallments)期)" : ""
        let noteText = (bill.note.isEmpty ? bill.title : "\(bill.title) · \(bill.note)") + periodLabel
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
                note: noteText,
                recurringRuleId: bill.id,
                createdBy: currentUser?.id,
                updatedBy: currentUser?.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
        )
        var next = bill
        let baseMs = max(bill.nextRunAt, now)
        let nextMs = LuminaFormat.computeNextRecurringRunAt(
            frequency: bill.frequency,
            dayOfPeriod: bill.dayOfPeriod,
            shortMonthAdvanceDays: bill.shortMonthAdvanceDays,
            customMonthsCsv: bill.customMonths,
            customWeekdaysCsv: bill.customWeekdays,
            endDate: bill.endDate,
            afterMs: baseMs,
            includeStartDay: false
        )
        next.completedInstallments += 1
        next.nextRunAt = nextMs
        if next.isCompletedInstallment {
            next.isActive = 0
        } else if let end = next.endDate?.nilIfBlank, LuminaFormat.ymd(fromMs: nextMs) > end {
            next.isActive = 0
        }
        next.updatedAt = now
        db.upsert(table: .recurringBills, id: next.id, scopeId: next.ledgerId, updatedAt: now, deletedAt: nil, value: next)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func processDueAutoRecurringBills() {
        guard isLoggedIn, !activeLedgerId.isEmpty else { return }
        let now = Date.nowMs
        let todayYmd = LuminaFormat.todayYmd()
        var postedAny = false

        for bill in snapshot.recurringBills {
            guard bill.isActive == 1, bill.autoPost == 1, !bill.isCompletedInstallment else { continue }
            var current = bill
            var guardCount = 0
            while current.isActive == 1 && !current.isCompletedInstallment && current.nextRunAt <= now && guardCount < 24 {
                let runYmd = LuminaFormat.ymd(fromMs: current.nextRunAt)
                if let end = current.endDate?.nilIfBlank, runYmd > end {
                    current.isActive = 0
                    current.updatedAt = now
                    db.upsert(table: .recurringBills, id: current.id, scopeId: current.ledgerId, updatedAt: now, deletedAt: nil, value: current)
                    postedAny = true
                    break
                }
                let periodLabel = current.totalInstallments > 0 ? " (第\(current.completedInstallments + 1)/\(current.totalInstallments)期)" : ""
                let noteText = (current.note.isEmpty ? current.title : "\(current.title) · \(current.note)") + periodLabel
                let tx = LedgerTransaction(
                    id: LuminaFormat.genId("tx"),
                    ledgerId: current.ledgerId,
                    type: current.type,
                    amountCents: current.amountCents,
                    feeCents: 0,
                    categoryId: current.categoryId,
                    accountId: current.accountId,
                    targetAccountId: current.targetAccountId,
                    occurredAt: current.nextRunAt,
                    note: noteText,
                    recurringRuleId: current.id,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now + Int64(guardCount),
                    updatedAt: now + Int64(guardCount),
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(tx, previous: nil)
                let nextMs = LuminaFormat.computeNextRecurringRunAt(
                    frequency: current.frequency,
                    dayOfPeriod: current.dayOfPeriod,
                    shortMonthAdvanceDays: current.shortMonthAdvanceDays,
                    customMonthsCsv: current.customMonths,
                    customWeekdaysCsv: current.customWeekdays,
                    endDate: current.endDate,
                    afterMs: current.nextRunAt,
                    includeStartDay: false
                )
                current.completedInstallments += 1
                current.nextRunAt = nextMs
                if current.isCompletedInstallment || (current.endDate?.nilIfBlank != nil && (LuminaFormat.ymd(fromMs: nextMs) > (current.endDate ?? "") || todayYmd > (current.endDate ?? ""))) {
                    current.isActive = 0
                }
                current.updatedAt = now
                db.upsert(table: .recurringBills, id: current.id, scopeId: current.ledgerId, updatedAt: now, deletedAt: nil, value: current)
                postedAny = true
                guardCount += 1
            }
        }
        if postedAny {
            reloadSnapshot()
            triggerBackgroundSync()
        }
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
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? asset.ledgerId.nilIfBlank ?? activeLedgerId
        let row = OwnedAsset(
            id: isEdit ? asset.id : LuminaFormat.genId("ast"),
            ledgerId: targetLedgerId,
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
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? plan.ledgerId.nilIfBlank ?? activeLedgerId
        let row = SavingsPlan(
            id: isEdit ? plan.id : LuminaFormat.genId("svp"),
            ledgerId: targetLedgerId,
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
        let planLedgerId = snapshot.savingsPlans.first(where: { $0.id == rec.planId })?.ledgerId.nilIfBlank
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? planLedgerId ?? activeLedgerId
        let row = SavingsRecord(
            id: isEdit ? rec.id : LuminaFormat.genId("svr"),
            planId: rec.planId,
            ledgerId: targetLedgerId,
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

    // MARK: - Good Items (好物清单)

    func saveGoodItem(_ item: GoodItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.goodItems.first(where: { $0.id == item.id }) : nil
        let row = GoodItem(
            id: isEdit ? item.id : LuminaFormat.genId("good"),
            userId: uid,
            name: item.name.trimmingCharacters(in: .whitespaces),
            brand: item.brand.trimmingCharacters(in: .whitespaces),
            channel: item.channel.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : item.channel.trimmingCharacters(in: .whitespaces),
            shop: item.shop.trimmingCharacters(in: .whitespaces),
            priceCents: max(0, item.priceCents),
            category: item.category.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : item.category.trimmingCharacters(in: .whitespaces),
            quantity: max(1, item.quantity),
            rating: min(5, max(1, item.rating)),
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .goodItems, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "好物已更新" : "已添加至好物清单", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func deleteGoodItem(_ id: String) {
        guard var target = snapshot.goodItems.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .goodItems, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除该好物")
        triggerBackgroundSync()
    }

    func saveGoodItemChannels(_ list: [String]) {
        prefs.goodItemChannels = list
        goodItemChannels = prefs.goodItemChannels
    }

    func saveGoodItemCategories(_ list: [String]) {
        prefs.goodItemCategories = list
        goodItemCategories = prefs.goodItemCategories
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

    func createLedger(
        name: String,
        description: String,
        isShared: Bool,
        colorHex: String,
        ledgerType: String = "DAILY",
        displayMode: String = "MONTHLY"
    ) async {
        do {
            let res = try await api.createLedger(
                token: prefs.authToken,
                name: name,
                description: description,
                isShared: isShared,
                colorHex: colorHex,
                ledgerType: ledgerType,
                displayMode: displayMode
            )
            if let list = res.ledgers, !list.isEmpty {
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

    func renameLedger(
        ledgerId: String,
        name: String,
        description: String,
        ledgerType: String? = nil,
        displayMode: String? = nil,
        colorHex: String? = nil
    ) async {
        do {
            let res = try await api.updateLedger(
                token: prefs.authToken,
                ledgerId: ledgerId,
                name: name,
                description: description,
                ledgerType: ledgerType,
                displayMode: displayMode,
                colorHex: colorHex
            )
            if let list = res.ledgers, !list.isEmpty {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("账本已更新")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func toggleLedgerDisplayMode(_ ledger: LedgerBook) async {
        let nextMode: LedgerDisplayMode = ledger.isAllTimeDisplay ? .monthly : .allTime
        await renameLedger(
            ledgerId: ledger.id,
            name: ledger.name,
            description: ledger.description,
            ledgerType: ledger.ledgerType,
            displayMode: nextMode.rawValue,
            colorHex: ledger.colorHex
        )
    }

    func deleteLedger(_ ledgerId: String) async {
        do {
            let res = try await api.deleteLedger(token: prefs.authToken, ledgerId: ledgerId)
            if let list = res.ledgers, !list.isEmpty {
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

    // MARK: - Local iOS Notifications (Daily + Anniversary + Memo + Custom Date)

    func saveCustomReminder(_ item: CustomDateReminder) {
        var list = customReminders
        let finalItem = CustomDateReminder(
            id: item.id.isEmpty ? LuminaFormat.genId("crm") : item.id,
            title: item.title.trimmingCharacters(in: .whitespaces).isEmpty ? "自定义提醒" : item.title.trimmingCharacters(in: .whitespaces),
            note: item.note.trimmingCharacters(in: .whitespaces),
            triggerAtMillis: item.triggerAtMillis,
            enabled: item.enabled
        )
        list.removeAll { $0.id == finalItem.id }
        list.append(finalItem)
        prefs.customReminders = list
        customReminders = prefs.customReminders
        syncAllLocalReminders()
        showToast("已设置自定义提醒")
    }

    func toggleCustomReminder(_ item: CustomDateReminder) {
        var updated = item
        updated.enabled.toggle()
        saveCustomReminder(updated)
    }

    func deleteCustomReminder(_ id: String) {
        var list = customReminders
        list.removeAll { $0.id == id }
        prefs.customReminders = list
        customReminders = prefs.customReminders
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["custom_\(id)"])
        showToast("已删除自定义提醒")
    }

    func updateDailyReminder(_ cfg: DailyReminderConfig) {
        dailyReminder = cfg
        prefs.dailyReminder = cfg
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily_ledger_reminder"])
        if cfg.enabled {
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                if !granted {
                    Task { @MainActor [weak self] in
                        self?.showToast("通知权限未开启，请在系统设置中允许 Heynote 通知", isError: true, durationSec: 2.2)
                    }
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Heynote 提醒"
                content.body = cfg.message
                content.sound = .default
                var dateComp = DateComponents()
                dateComp.hour = cfg.hour
                dateComp.minute = cfg.minute
                dateComp.second = 0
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
            if !granted {
                Task { @MainActor [weak self] in
                    self?.showToast("通知权限未开启，请在系统设置中允许 Heynote 通知", isError: true, durationSec: 2.2)
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Heynote 测试通知"
            content.body = "通知权限正常，到点将准时提醒您记账、纪念日与自定义日程。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            center.add(UNNotificationRequest(identifier: "test_notif_\(UUID().uuidString)", content: content, trigger: trigger))
        }
        showToast("2 秒后将弹出测试通知")
    }

    func syncAllLocalReminders() {
        let center = UNUserNotificationCenter.current()
        let nowMs = Date.nowMs
        let anns = snapshot.anniversaries
        let memos = snapshot.memos
        let customs = customReminders

        let hasAnyFuture =
            anns.contains { ($0.reminderAt ?? 0) > nowMs } ||
            memos.contains { ($0.reminderAt ?? 0) > nowMs } ||
            customs.contains { $0.enabled && $0.triggerAtMillis > nowMs }

        if hasAnyFuture {
            center.getNotificationSettings { settings in
                if settings.authorizationStatus == .notDetermined {
                    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                        if granted {
                            Self.scheduleAllReminders(anns: anns, memos: memos, customs: customs, nowMs: nowMs)
                        }
                    }
                } else if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                    Self.scheduleAllReminders(anns: anns, memos: memos, customs: customs, nowMs: nowMs)
                }
            }
        } else {
            Self.scheduleAllReminders(anns: anns, memos: memos, customs: customs, nowMs: nowMs)
        }
    }

    nonisolated private static func scheduleAllReminders(
        anns: [AnniversaryItem],
        memos: [MemoItem],
        customs: [CustomDateReminder],
        nowMs: Int64
    ) {
        let center = UNUserNotificationCenter.current()
        for ann in anns {
            let reqId = "ann_\(ann.id)"
            center.removePendingNotificationRequests(withIdentifiers: [reqId])
            if let rem = ann.reminderAt, rem > nowMs {
                scheduleOneShotNotification(id: reqId, title: "纪念日提醒 · \(ann.title)", body: ann.note.isEmpty ? "重要日子即将到来" : ann.note, atMs: rem)
            }
        }
        for memo in memos {
            let reqId = "memo_\(memo.id)"
            center.removePendingNotificationRequests(withIdentifiers: [reqId])
            if let rem = memo.reminderAt, rem > nowMs {
                scheduleOneShotNotification(id: reqId, title: "备忘录提醒 · \(memo.title.isEmpty ? memo.tag : memo.title)", body: memo.content.isEmpty ? "记得查看这条备忘录" : memo.content, atMs: rem)
            }
        }
        for crm in customs {
            let reqId = "custom_\(crm.id)"
            center.removePendingNotificationRequests(withIdentifiers: [reqId])
            if crm.enabled && crm.triggerAtMillis > nowMs {
                scheduleOneShotNotification(id: reqId, title: "提醒 · \(crm.title)", body: crm.note.isEmpty ? "您设置的自定义日期提醒到点了" : crm.note, atMs: crm.triggerAtMillis)
            }
        }
    }

    nonisolated private static func scheduleOneShotNotification(id: String, title: String, body: String, atMs: Int64) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(ms: atMs))
        comps.second = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

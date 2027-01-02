import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Offline-first native SQLite3 persistence engine for all 14 LuminaLedger entity collections.
/// Uses indexed relational columns (id, scope_id, updated_at, deleted_at) paired with type-safe Codable JSON payloads
/// for 100% lossless round-trip parity with Cloudflare D1.
final class LocalSQLiteStore {
    static let shared = LocalSQLiteStore()

    private var db: OpaquePointer?
    private let lock = NSLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    enum Table: String, CaseIterable {
        case ledgers = "ledgers"
        case accounts = "accounts"
        case categories = "categories"
        case transactions = "transactions"
        case budgets = "budgets"
        case recurringBills = "recurring_bills"
        case ownedAssets = "owned_assets"
        case anniversaries = "anniversaries"
        case memos = "memos"
        case savingsPlans = "savings_plans"
        case savingsRecords = "savings_records"
        case expiryItems = "expiry_items"
        case timelineEvents = "timeline_events"
        case todoTasks = "todo_tasks"
        case goodItems = "good_items"
        case countingSessions = "counting_sessions"
        case countingTemplates = "counting_templates"
    }

    private init() {
        openDatabase()
    }

    private func openDatabase() {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dbUrl = docs.appendingPathComponent("lumina_ledger_ios_v2.sqlite")
        if sqlite3_open(dbUrl.path, &db) == SQLITE_OK {
            exec("PRAGMA journal_mode = WAL;")
            exec("""
                CREATE TABLE IF NOT EXISTS entities (
                    table_name TEXT NOT NULL,
                    id TEXT NOT NULL,
                    scope_id TEXT NOT NULL DEFAULT '',
                    updated_at INTEGER NOT NULL DEFAULT 0,
                    deleted_at INTEGER DEFAULT NULL,
                    payload_json TEXT NOT NULL,
                    PRIMARY KEY (table_name, id)
                );
            """)
            exec("CREATE INDEX IF NOT EXISTS idx_ent_table_scope ON entities(table_name, scope_id, deleted_at);")
            exec("CREATE INDEX IF NOT EXISTS idx_ent_table_upd ON entities(table_name, updated_at);")
        }
    }

    private func exec(_ sql: String) {
        guard let db else { return }
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        exec("DELETE FROM entities;")
    }

    func replaceLedgers(_ ledgers: [LedgerBook]) {
        lock.lock()
        defer { lock.unlock() }
        exec("BEGIN IMMEDIATE;")
        exec("DELETE FROM entities WHERE table_name = '\(Table.ledgers.rawValue)';")
        for l in ledgers {
            upsertUnsafe(table: .ledgers, id: l.id, scopeId: l.ownerId, updatedAt: l.updatedAt, deletedAt: nil, value: l)
        }
        exec("COMMIT;")
    }

    func loadLedgers() -> [LedgerBook] {
        lock.lock()
        defer { lock.unlock() }
        let items: [LedgerBook] = queryUnsafe(table: .ledgers, scopeId: nil, includeDeleted: false)
        return items.sorted { $0.createdAt < $1.createdAt }
    }

    func upsert<T: Encodable>(table: Table, id: String, scopeId: String, updatedAt: Int64, deletedAt: Int64?, value: T) {
        lock.lock()
        defer { lock.unlock() }
        upsertUnsafe(table: table, id: id, scopeId: scopeId, updatedAt: updatedAt, deletedAt: deletedAt, value: value)
    }

    private func upsertUnsafe<T: Encodable>(table: Table, id: String, scopeId: String, updatedAt: Int64, deletedAt: Int64?, value: T) {
        guard let db,
              let jsonData = try? encoder.encode(value),
              let jsonStr = String(data: jsonData, encoding: .utf8) else { return }

        let sql = """
            INSERT OR REPLACE INTO entities (table_name, id, scope_id, updated_at, deleted_at, payload_json)
            VALUES (?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, table.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, id, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, scopeId, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int64(stmt, 4, updatedAt)
            if let del = deletedAt {
                sqlite3_bind_int64(stmt, 5, del)
            } else {
                sqlite3_bind_null(stmt, 5)
            }
            sqlite3_bind_text(stmt, 6, jsonStr, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
    }

    private func updatedAtUnsafe(table: Table, id: String) -> Int64? {
        guard let db else { return nil }
        let sql = "SELECT updated_at FROM entities WHERE table_name = ? AND id = ? LIMIT 1;"
        var stmt: OpaquePointer?
        var result: Int64? = nil
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, table.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, id, -1, SQLITE_TRANSIENT)
            if sqlite3_step(stmt) == SQLITE_ROW {
                result = sqlite3_column_int64(stmt, 0)
            }
        }
        sqlite3_finalize(stmt)
        return result
    }

    private func queryUnsafe<T: Decodable>(table: Table, scopeId: String?, includeDeleted: Bool, updatedAfter: Int64? = nil) -> [T] {
        guard let db else { return [] }
        var clauses = ["table_name = ?"]
        if scopeId != nil { clauses.append("scope_id = ?") }
        if !includeDeleted { clauses.append("deleted_at IS NULL") }
        if updatedAfter != nil { clauses.append("updated_at > ?") }
        let sql = "SELECT payload_json FROM entities WHERE \(clauses.joined(separator: " AND "));"

        var stmt: OpaquePointer?
        var out: [T] = []
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            var idx: Int32 = 1
            sqlite3_bind_text(stmt, idx, table.rawValue, -1, SQLITE_TRANSIENT); idx += 1
            if let scope = scopeId {
                sqlite3_bind_text(stmt, idx, scope, -1, SQLITE_TRANSIENT); idx += 1
            }
            if let ts = updatedAfter {
                sqlite3_bind_int64(stmt, idx, ts); idx += 1
            }
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(stmt, 0) {
                    let str = String(cString: cStr)
                    if let data = str.data(using: .utf8),
                       let obj = try? decoder.decode(T.self, from: data) {
                        out.append(obj)
                    }
                }
            }
        }
        sqlite3_finalize(stmt)
        return out
    }

    func loadSnapshot(activeLedgerId: String) -> LedgerSnapshot {
        lock.lock()
        defer { lock.unlock() }
        let lid = activeLedgerId.isEmpty ? nil : activeLedgerId

        let accounts: [Account] = lid == nil ? [] : queryUnsafe(table: .accounts, scopeId: lid, includeDeleted: false)
        let categories: [Category] = lid == nil ? [] : queryUnsafe(table: .categories, scopeId: lid, includeDeleted: false)
        let transactions: [LedgerTransaction] = lid == nil ? [] : queryUnsafe(table: .transactions, scopeId: lid, includeDeleted: false)
        let budgets: [Budget] = lid == nil ? [] : queryUnsafe(table: .budgets, scopeId: lid, includeDeleted: false)
        let recurring: [RecurringBill] = lid == nil ? [] : queryUnsafe(table: .recurringBills, scopeId: lid, includeDeleted: false)

        // 应用中心全部独立于账本切换（我的资产、存钱计划、纪念日、备忘录、会员保质期、时间线、好物清单）
        let assets: [OwnedAsset] = queryUnsafe(table: .ownedAssets, scopeId: nil, includeDeleted: false)
        let plans: [SavingsPlan] = queryUnsafe(table: .savingsPlans, scopeId: nil, includeDeleted: false)
        let records: [SavingsRecord] = queryUnsafe(table: .savingsRecords, scopeId: nil, includeDeleted: false)
        let anns: [AnniversaryItem] = queryUnsafe(table: .anniversaries, scopeId: nil, includeDeleted: false)
        let memos: [MemoItem] = queryUnsafe(table: .memos, scopeId: nil, includeDeleted: false)
        let expiries: [ExpiryItem] = queryUnsafe(table: .expiryItems, scopeId: nil, includeDeleted: false)
        let timelines: [TimelineEvent] = queryUnsafe(table: .timelineEvents, scopeId: nil, includeDeleted: false)
        let todos: [TodoTask] = queryUnsafe(table: .todoTasks, scopeId: nil, includeDeleted: false)
        let goods: [GoodItem] = queryUnsafe(table: .goodItems, scopeId: nil, includeDeleted: false)
        let countings: [CountingSession] = queryUnsafe(table: .countingSessions, scopeId: nil, includeDeleted: false)
        let storedTemplates: [CountingTemplate] = queryUnsafe(table: .countingTemplates, scopeId: nil, includeDeleted: true)

        let sortedBudgets = budgets.sorted { $0.updatedAt > $1.updatedAt }
        var seenBudgetKeys = Set<String>()
        let dedupBudgets = sortedBudgets.filter { seenBudgetKeys.insert("\($0.ledgerId)|\($0.yearMonth)|\($0.categoryId ?? "")").inserted }

        return LedgerSnapshot(
            accounts: accounts.sorted { $0.sortOrder < $1.sortOrder },
            categories: categories.sortedWithOtherLast(),
            transactions: transactions.sorted { $0.occurredAt > $1.occurredAt },
            budgets: dedupBudgets,
            recurringBills: recurring.sorted { $0.nextRunAt < $1.nextRunAt },
            ownedAssets: assets.sorted { $0.createdAt > $1.createdAt },
            anniversaries: anns.sorted { ($0.isPinned, $0.updatedAt) > ($1.isPinned, $1.updatedAt) },
            memos: memos.sorted { ($0.isPinned, $0.updatedAt) > ($1.isPinned, $1.updatedAt) },
            savingsPlans: plans.sorted { $0.createdAt > $1.createdAt },
            savingsRecords: records.sorted { $0.occurredAt > $1.occurredAt },
            expiryItems: expiries.sorted { $0.expireDate < $1.expireDate },
            timelineEvents: timelines.sorted { ($0.eventDate, $0.startTime) < ($1.eventDate, $1.startTime) },
            todoTasks: todos.sorted { ($0.isCompleted, $0.dueDate ?? "9999-99-99", -$0.updatedAt) < ($1.isCompleted, $1.dueDate ?? "9999-99-99", -$1.updatedAt) },
            goodItems: goods.sorted { ($0.rating, $0.updatedAt) > ($1.rating, $1.updatedAt) },
            countingSessions: countings.sorted { ($0.isFinished ? 1 : 0, -$0.updatedAt) < ($1.isFinished ? 1 : 0, -$1.updatedAt) },
            countingTemplates: CountingTemplate.merged(storedAll: storedTemplates)
        )
    }

    func getChangesSince(_ sinceMs: Int64) -> SyncPayload {
        lock.lock()
        defer { lock.unlock() }
        return SyncPayload(
            accounts: queryUnsafe(table: .accounts, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            categories: queryUnsafe(table: .categories, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            transactions: queryUnsafe(table: .transactions, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            budgets: queryUnsafe(table: .budgets, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            recurringBills: queryUnsafe(table: .recurringBills, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            ownedAssets: queryUnsafe(table: .ownedAssets, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            anniversaries: queryUnsafe(table: .anniversaries, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            memos: queryUnsafe(table: .memos, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            savingsPlans: queryUnsafe(table: .savingsPlans, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            savingsRecords: queryUnsafe(table: .savingsRecords, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            expiryItems: queryUnsafe(table: .expiryItems, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            timelineEvents: queryUnsafe(table: .timelineEvents, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            todoTasks: queryUnsafe(table: .todoTasks, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            goodItems: queryUnsafe(table: .goodItems, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            countingSessions: queryUnsafe(table: .countingSessions, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs),
            countingTemplates: queryUnsafe(table: .countingTemplates, scopeId: nil, includeDeleted: true, updatedAfter: sinceMs)
        )
    }

    /// Last-write-wins merge from Cloudflare D1
    func applyRemoteChanges(_ payload: SyncPayload) {
        lock.lock()
        defer { lock.unlock() }
        exec("BEGIN IMMEDIATE;")

        func merge<T: Encodable>(_ table: Table, _ items: [T], id: (T) -> String, scope: (T) -> String, upd: (T) -> Int64, del: (T) -> Int64?) {
            for item in items {
                let itemId = id(item)
                let remoteUpd = upd(item)
                if let localUpd = updatedAtUnsafe(table: table, id: itemId), remoteUpd < localUpd {
                    continue
                }
                upsertUnsafe(table: table, id: itemId, scopeId: scope(item), updatedAt: remoteUpd, deletedAt: del(item), value: item)
            }
        }

        merge(.accounts, payload.accounts, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.categories, payload.categories, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.transactions, payload.transactions, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.budgets, payload.budgets, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.recurringBills, payload.recurringBills, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.ownedAssets, payload.ownedAssets, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.anniversaries, payload.anniversaries, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.memos, payload.memos, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.savingsPlans, payload.savingsPlans, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.savingsRecords, payload.savingsRecords, id: { $0.id }, scope: { $0.ledgerId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.expiryItems, payload.expiryItems, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.timelineEvents, payload.timelineEvents, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.todoTasks, payload.todoTasks, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.goodItems, payload.goodItems, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.countingSessions, payload.countingSessions, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })
        merge(.countingTemplates, payload.countingTemplates, id: { $0.id }, scope: { $0.userId }, upd: { $0.updatedAt }, del: { $0.deletedAt })

        exec("COMMIT;")
    }

    // MARK: - Atomic Account Balance Mutation (1:1 Android LedgerRepository)

    func saveTransactionWithBalance(_ tx: LedgerTransaction, previous: LedgerTransaction?) {
        lock.lock()
        defer { lock.unlock() }
        exec("BEGIN IMMEDIATE;")
        let now = tx.updatedAt
        if let prev = previous, prev.deletedAt == nil {
            applyBalanceEffectUnsafe(tx: prev, reverse: true, now: now)
        }
        upsertUnsafe(table: .transactions, id: tx.id, scopeId: tx.ledgerId, updatedAt: tx.updatedAt, deletedAt: tx.deletedAt, value: tx)
        if tx.deletedAt == nil {
            applyBalanceEffectUnsafe(tx: tx, reverse: false, now: now)
        }
        exec("COMMIT;")
    }

    private func applyBalanceEffectUnsafe(tx: LedgerTransaction, reverse: Bool, now: Int64) {
        if tx.excluded { return }
        let sign: Int64 = reverse ? -1 : 1
        switch tx.txType {
        case .expense:
            adjustAccountBalanceUnsafe(accountId: tx.accountId, ledgerId: tx.ledgerId, delta: -sign * (tx.amountCents + tx.feeCents), now: now)
        case .income:
            adjustAccountBalanceUnsafe(accountId: tx.accountId, ledgerId: tx.ledgerId, delta: sign * (tx.amountCents - tx.feeCents), now: now)
        case .transfer:
            adjustAccountBalanceUnsafe(accountId: tx.accountId, ledgerId: tx.ledgerId, delta: -sign * (tx.amountCents + tx.feeCents), now: now)
            if let target = tx.targetAccountId, !target.isEmpty {
                adjustAccountBalanceUnsafe(accountId: target, ledgerId: tx.ledgerId, delta: sign * tx.amountCents, now: now)
            }
        }
    }

    private func adjustAccountBalanceUnsafe(accountId: String, ledgerId: String, delta: Int64, now: Int64) {
        guard delta != 0 else { return }
        let all: [Account] = queryUnsafe(table: .accounts, scopeId: ledgerId, includeDeleted: false)
        guard var acc = all.first(where: { $0.id == accountId }) else { return }
        acc.balanceCents += delta
        acc.updatedAt = now
        upsertUnsafe(table: .accounts, id: acc.id, scopeId: acc.ledgerId, updatedAt: acc.updatedAt, deletedAt: acc.deletedAt, value: acc)
    }

    // MARK: - 30-Day Recycle Bin (Query & One-Tap Restore)

    private func queryDeletedOnlyUnsafe<T: Decodable>(table: Table, sinceMs: Int64) -> [T] {
        guard let db else { return [] }
        let sql = "SELECT payload_json FROM entities WHERE table_name = ? AND deleted_at IS NOT NULL AND deleted_at >= ? ORDER BY deleted_at DESC;"
        var stmt: OpaquePointer?
        var out: [T] = []
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, table.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int64(stmt, 2, sinceMs)
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(stmt, 0) {
                    let str = String(cString: cStr)
                    if let data = str.data(using: .utf8),
                       let obj = try? decoder.decode(T.self, from: data) {
                        out.append(obj)
                    }
                }
            }
        }
        sqlite3_finalize(stmt)
        return out
    }

    func loadRecentDeletedEntries(retentionDays: Int = 30) -> [RecycleBinEntry] {
        lock.lock()
        defer { lock.unlock() }
        let now = Date.nowMs
        let retentionMs = Int64(retentionDays) * 86_400_000
        let cutoff = now - retentionMs
        let categories: [Category] = queryUnsafe(table: .categories, scopeId: nil, includeDeleted: true)
        let catMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })

        func remainDays(_ delAt: Int64) -> Int {
            let left = (delAt + retentionMs) - now
            return max(1, Int((left + 86_399_999) / 86_400_000))
        }

        var entries: [RecycleBinEntry] = []

        let delTxs: [LedgerTransaction] = queryDeletedOnlyUnsafe(table: .transactions, sinceMs: cutoff)
        for tx in delTxs {
            guard let del = tx.deletedAt else { continue }
            let catName = tx.categoryId.flatMap { catMap[$0] } ?? tx.txType.label
            let prefix = tx.txType == .income ? "+" : (tx.txType == .expense ? "-" : "")
            entries.append(RecycleBinEntry(
                kind: .transaction,
                id: tx.id,
                title: tx.note.isEmpty ? catName : "\(catName) · \(tx.note)",
                subtitle: "删除于 \(LuminaFormat.dotDateHour(fromMs: del))",
                amountText: "\(prefix)\(LuminaFormat.yuan(tx.amountCents))",
                deletedAt: del,
                daysRemaining: remainDays(del)
            ))
        }

        let delMemos: [MemoItem] = queryDeletedOnlyUnsafe(table: .memos, sinceMs: cutoff)
        for m in delMemos {
            guard let del = m.deletedAt else { continue }
            entries.append(RecycleBinEntry(
                kind: .memo,
                id: m.id,
                title: m.title.isEmpty ? "未命名备忘" : m.title,
                subtitle: "\(m.tag) · 删除于 \(LuminaFormat.dotDateHour(fromMs: del))",
                amountText: nil,
                deletedAt: del,
                daysRemaining: remainDays(del)
            ))
        }

        let delAnns: [AnniversaryItem] = queryDeletedOnlyUnsafe(table: .anniversaries, sinceMs: cutoff)
        for a in delAnns {
            guard let del = a.deletedAt else { continue }
            entries.append(RecycleBinEntry(
                kind: .anniversary,
                id: a.id,
                title: a.title,
                subtitle: "\(a.category) · 删除于 \(LuminaFormat.dotDateHour(fromMs: del))",
                amountText: nil,
                deletedAt: del,
                daysRemaining: remainDays(del)
            ))
        }

        let delAssets: [OwnedAsset] = queryDeletedOnlyUnsafe(table: .ownedAssets, sinceMs: cutoff)
        for ast in delAssets {
            guard let del = ast.deletedAt else { continue }
            entries.append(RecycleBinEntry(
                kind: .asset,
                id: ast.id,
                title: ast.name,
                subtitle: "\(ast.category) · 删除于 \(LuminaFormat.dotDateHour(fromMs: del))",
                amountText: LuminaFormat.yuan(ast.totalValueCents),
                deletedAt: del,
                daysRemaining: remainDays(del)
            ))
        }

        return entries.sorted { $0.deletedAt > $1.deletedAt }
    }

    func restoreDeletedEntry(kind: RecycleItemKind, id: String, userId: String?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let now = Date.nowMs
        exec("BEGIN IMMEDIATE;")
        var restored = false

        switch kind {
        case .transaction:
            let all: [LedgerTransaction] = queryUnsafe(table: .transactions, scopeId: nil, includeDeleted: true)
            if var tx = all.first(where: { $0.id == id && $0.deletedAt != nil }) {
                tx.deletedAt = nil
                tx.updatedAt = now
                if let uid = userId { tx.updatedBy = uid }
                upsertUnsafe(table: .transactions, id: tx.id, scopeId: tx.ledgerId, updatedAt: now, deletedAt: nil, value: tx)
                applyBalanceEffectUnsafe(tx: tx, reverse: false, now: now)
                restored = true
            }
        case .memo:
            let all: [MemoItem] = queryUnsafe(table: .memos, scopeId: nil, includeDeleted: true)
            if var m = all.first(where: { $0.id == id && $0.deletedAt != nil }) {
                m.deletedAt = nil
                m.updatedAt = now
                upsertUnsafe(table: .memos, id: m.id, scopeId: m.userId, updatedAt: now, deletedAt: nil, value: m)
                restored = true
            }
        case .anniversary:
            let all: [AnniversaryItem] = queryUnsafe(table: .anniversaries, scopeId: nil, includeDeleted: true)
            if var a = all.first(where: { $0.id == id && $0.deletedAt != nil }) {
                a.deletedAt = nil
                a.updatedAt = now
                upsertUnsafe(table: .anniversaries, id: a.id, scopeId: a.userId, updatedAt: now, deletedAt: nil, value: a)
                restored = true
            }
        case .asset:
            let all: [OwnedAsset] = queryUnsafe(table: .ownedAssets, scopeId: nil, includeDeleted: true)
            if var ast = all.first(where: { $0.id == id && $0.deletedAt != nil }) {
                ast.deletedAt = nil
                ast.updatedAt = now
                upsertUnsafe(table: .ownedAssets, id: ast.id, scopeId: ast.ledgerId, updatedAt: now, deletedAt: nil, value: ast)
                restored = true
            }
        }

        exec("COMMIT;")
        return restored
    }
}

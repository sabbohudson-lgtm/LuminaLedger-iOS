import Foundation

// MARK: - Auth & Sharing Models

struct UserProfile: Codable, Equatable, Identifiable {
    var id: String
    var username: String
    var displayName: String
    var motto: String
    var avatarUrl: String?
    var isAdmin: Bool
    var createdAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id, username, displayName, motto, avatarUrl, isAdmin, createdAt
    }

    init(
        id: String,
        username: String,
        displayName: String,
        motto: String = "记录生活，遇见更好的自己",
        avatarUrl: String? = nil,
        isAdmin: Bool = false,
        createdAt: Int64? = nil
    ) {
        self.id = id
        self.username = username.uppercased()
        self.displayName = displayName
        self.motto = motto
        self.avatarUrl = avatarUrl
        self.isAdmin = isAdmin
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.username = (try c.decode(String.self, forKey: .username)).uppercased()
        self.displayName = (try? c.decode(String.self, forKey: .displayName)) ?? self.username
        self.motto = (try? c.decode(String.self, forKey: .motto)) ?? "记录生活，遇见更好的自己"
        self.avatarUrl = try? c.decodeIfPresent(String.self, forKey: .avatarUrl)
        if let b = try? c.decode(Bool.self, forKey: .isAdmin) {
            self.isAdmin = b
        } else if let n = try? c.decode(Int.self, forKey: .isAdmin) {
            self.isAdmin = n == 1
        } else {
            self.isAdmin = self.username == "BISCUITS" || self.username == "BISCUIT"
        }
        self.createdAt = try? c.decodeIfPresent(Int64.self, forKey: .createdAt)
    }
}

struct SavedAccount: Codable, Equatable, Identifiable {
    var userId: String
    var username: String
    var displayName: String
    var motto: String
    var avatarUrl: String?
    var token: String
    var isAdmin: Bool
    var lastUsedAt: Int64

    var id: String { userId }
}

struct LedgerMember: Codable, Equatable, Identifiable {
    var userId: String
    var username: String
    var displayName: String
    var role: String

    var id: String { userId }
}

struct LedgerBook: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var description: String
    var iconKey: String
    var colorHex: String
    var ownerId: String
    var isShared: Bool
    var myRole: String
    var members: [LedgerMember]
    var createdAt: Int64
    var updatedAt: Int64

    enum CodingKeys: String, CodingKey {
        case id, name, description, iconKey, colorHex, ownerId, isShared, myRole, members, createdAt, updatedAt
    }

    init(
        id: String,
        name: String,
        description: String = "",
        iconKey: String = "book",
        colorHex: String = "#7B7AF7",
        ownerId: String = "",
        isShared: Bool = false,
        myRole: String = "owner",
        members: [LedgerMember] = [],
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.iconKey = iconKey
        self.colorHex = colorHex
        self.ownerId = ownerId
        self.isShared = isShared
        self.myRole = myRole
        self.members = members
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.description = (try? c.decode(String.self, forKey: .description)) ?? ""
        self.iconKey = (try? c.decode(String.self, forKey: .iconKey)) ?? "book"
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#7B7AF7"
        self.ownerId = (try? c.decode(String.self, forKey: .ownerId)) ?? ""
        if let b = try? c.decode(Bool.self, forKey: .isShared) {
            self.isShared = b
        } else if let n = try? c.decode(Int.self, forKey: .isShared) {
            self.isShared = n == 1
        } else {
            self.isShared = false
        }
        self.myRole = (try? c.decode(String.self, forKey: .myRole)) ?? "owner"
        self.members = (try? c.decode([LedgerMember].self, forKey: .members)) ?? []
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
    }
}

struct FriendItem: Codable, Equatable, Identifiable {
    var friendshipId: String
    var userId: String
    var username: String
    var displayName: String
    var status: String
    var createdAt: Int64

    var id: String { friendshipId }
}

struct FriendsState: Equatable {
    var friends: [FriendItem] = []
    var incoming: [FriendItem] = []
    var outgoing: [FriendItem] = []
}

// MARK: - Core Bookkeeping Enums & Rows (1:1 Cloudflare D1 snake_case)

enum AccountType: String, CaseIterable, Codable {
    case cash = "CASH"
    case wechat = "WECHAT"
    case alipay = "ALIPAY"
    case bankCard = "BANK_CARD"
    case creditCard = "CREDIT_CARD"
    case investment = "INVESTMENT"
    case other = "OTHER"

    var label: String {
        switch self {
        case .cash: return "现金"
        case .wechat: return "微信"
        case .alipay: return "支付宝"
        case .bankCard: return "储蓄卡"
        case .creditCard: return "信用卡"
        case .investment: return "理财账户"
        case .other: return "其他"
        }
    }

    static func from(_ raw: String) -> AccountType {
        AccountType(rawValue: raw) ?? .other
    }
}

enum CategoryKind: String, CaseIterable, Codable {
    case expense = "EXPENSE"
    case income = "INCOME"

    var label: String { self == .expense ? "支出" : "收入" }
}

enum TransactionType: String, CaseIterable, Codable {
    case expense = "EXPENSE"
    case income = "INCOME"
    case transfer = "TRANSFER"

    var label: String {
        switch self {
        case .expense: return "支出"
        case .income: return "收入"
        case .transfer: return "转账"
        }
    }
}

enum RecurringFrequency: String, CaseIterable, Codable {
    case monthly = "MONTHLY"
    case weekly = "WEEKLY"
    case yearly = "YEARLY"
    case installment = "INSTALLMENT"

    var label: String {
        switch self {
        case .monthly: return "每月"
        case .weekly: return "每周"
        case .yearly: return "每年"
        case .installment: return "分期"
        }
    }
}

struct Account: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var type: String
    var balanceCents: Int64
    var creditLimitCents: Int64
    var billingDay: Int
    var repaymentDay: Int
    var iconKey: String
    var colorHex: String
    var includeInNetWorth: Int
    var sortOrder: Int
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name, type
        case balanceCents = "balance_cents"
        case creditLimitCents = "credit_limit_cents"
        case billingDay = "billing_day"
        case repaymentDay = "repayment_day"
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case includeInNetWorth = "include_in_net_worth"
        case sortOrder = "sort_order"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct Category: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var kind: String
    var iconKey: String
    var colorHex: String
    var isSystem: Int
    var isEnabled: Int
    var sortOrder: Int
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var isOtherCategory: Bool {
        let t = name.trimmingCharacters(in: .whitespaces)
        return t == "其他" || t == "其他收入" || t == "其他支出"
    }

    var enabled: Bool { isEnabled != 0 }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name, kind
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case isSystem = "is_system"
        case isEnabled = "is_enabled"
        case sortOrder = "sort_order"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String = "",
        ledgerId: String = "",
        name: String,
        kind: String = "EXPENSE",
        iconKey: String = "restaurant",
        colorHex: String = "#8B8AF8",
        isSystem: Int = 0,
        isEnabled: Int = 1,
        sortOrder: Int = 0,
        createdBy: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.name = name
        self.kind = kind
        self.iconKey = iconKey
        self.colorHex = colorHex
        self.isSystem = isSystem
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.ledgerId = (try? c.decode(String.self, forKey: .ledgerId)) ?? ""
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "其他"
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? "EXPENSE"
        self.iconKey = (try? c.decode(String.self, forKey: .iconKey)) ?? "category"
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#8B8AF8"
        self.isSystem = (try? c.decode(Int.self, forKey: .isSystem)) ?? 0
        self.isEnabled = (try? c.decode(Int.self, forKey: .isEnabled)) ?? 1
        self.sortOrder = (try? c.decode(Int.self, forKey: .sortOrder)) ?? 0
        self.createdBy = try? c.decodeIfPresent(String.self, forKey: .createdBy)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct LedgerTransaction: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var type: String
    var amountCents: Int64
    var feeCents: Int64
    var categoryId: String?
    var accountId: String
    var targetAccountId: String?
    var occurredAt: Int64
    var note: String
    var recurringRuleId: String?
    var createdBy: String?
    var updatedBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var txType: TransactionType { TransactionType(rawValue: type) ?? .expense }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case type
        case amountCents = "amount_cents"
        case feeCents = "fee_cents"
        case categoryId = "category_id"
        case accountId = "account_id"
        case targetAccountId = "target_account_id"
        case occurredAt = "occurred_at"
        case note
        case recurringRuleId = "recurring_rule_id"
        case createdBy = "created_by"
        case updatedBy = "updated_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct Budget: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var yearMonth: String
    var categoryId: String?
    var limitCents: Int64
    var alertThreshold: Double
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case yearMonth = "year_month"
        case categoryId = "category_id"
        case limitCents = "limit_cents"
        case alertThreshold = "alert_threshold"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RecurringBill: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var title: String
    var type: String
    var amountCents: Int64
    var categoryId: String?
    var accountId: String
    var targetAccountId: String?
    var frequency: String
    var dayOfPeriod: Int
    var nextRunAt: Int64
    var totalInstallments: Int
    var completedInstallments: Int
    var autoPost: Int
    var isActive: Int
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case title, type
        case amountCents = "amount_cents"
        case categoryId = "category_id"
        case accountId = "account_id"
        case targetAccountId = "target_account_id"
        case frequency
        case dayOfPeriod = "day_of_period"
        case nextRunAt = "next_run_at"
        case totalInstallments = "total_installments"
        case completedInstallments = "completed_installments"
        case autoPost = "auto_post"
        case isActive = "is_active"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

// MARK: - Apps Hub Models (Assets, Savings, Anniversaries, Memos, Expiry, Timeline, Todos)

struct AssetExtraItem: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var amountCents: Int64
    var date: String

    enum CodingKeys: String, CodingKey {
        case name
        case amountCents = "amount_cents"
        case date
    }

    init(name: String, amountCents: Int64, date: String = LuminaFormat.todayYmd()) {
        self.id = UUID().uuidString
        self.name = name
        self.amountCents = amountCents
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID().uuidString
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "附加费用"
        self.amountCents = (try? c.decode(Int64.self, forKey: .amountCents)) ?? 0
        self.date = (try? c.decode(String.self, forKey: .date)) ?? ""
    }
}

struct OwnedAsset: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var ownerTag: String
    var name: String
    var category: String
    var priceCents: Int64
    var purchaseDate: String
    var expiryDate: String?
    var status: String // IN_USE | IDLE | RETIRED
    var extrasJson: String
    var imageBase64: String?
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var extras: [AssetExtraItem] {
        guard let data = extrasJson.data(using: .utf8),
              let arr = try? JSONDecoder().decode([AssetExtraItem].self, from: data) else { return [] }
        return arr
    }

    var totalValueCents: Int64 {
        priceCents + extras.reduce(0) { $0 + $1.amountCents }
    }

    var daysOwned: Int {
        let endStr = (status == "RETIRED" && !(expiryDate ?? "").isEmpty) ? (expiryDate ?? LuminaFormat.todayYmd()) : LuminaFormat.todayYmd()
        return max(1, LuminaFormat.daysBetween(startYmd: purchaseDate, endYmd: endStr) + 1)
    }

    var dailyYuan: Double {
        (Double(totalValueCents) / 100.0) / Double(daysOwned)
    }

    static func encodeExtras(_ list: [AssetExtraItem]) -> String {
        guard let data = try? JSONEncoder().encode(list), let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case ownerTag = "owner_tag"
        case name, category
        case priceCents = "price_cents"
        case purchaseDate = "purchase_date"
        case expiryDate = "expiry_date"
        case status
        case extrasJson = "extras_json"
        case imageBase64 = "image_base64"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct AnniversaryItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var category: String
    var isLunar: Int
    var year: Int
    var month: Int
    var day: Int
    var isLeapMonth: Int
    var repeatYearly: Int
    var isPinned: Int
    var colorHex: String
    var note: String
    var reminderAt: Int64?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, category
        case isLunar = "is_lunar"
        case year, month, day
        case isLeapMonth = "is_leap_month"
        case repeatYearly = "repeat_yearly"
        case isPinned = "is_pinned"
        case colorHex = "color_hex"
        case note
        case reminderAt = "reminder_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct MemoItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var content: String
    var tag: String
    var colorHex: String
    var isPinned: Int
    var reminderAt: Int64?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, content, tag
        case colorHex = "color_hex"
        case isPinned = "is_pinned"
        case reminderAt = "reminder_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct SavingsPlan: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var targetCents: Int64
    var defaultLocation: String
    var targetDate: String?
    var autoDepositEnabled: Int
    var depositFrequency: String
    var depositAmountCents: Int64
    var depositDayOfPeriod: Int
    var nextDepositAt: Int64
    var colorHex: String
    var iconKey: String
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name
        case targetCents = "target_cents"
        case defaultLocation = "default_location"
        case targetDate = "target_date"
        case autoDepositEnabled = "auto_deposit_enabled"
        case depositFrequency = "deposit_frequency"
        case depositAmountCents = "deposit_amount_cents"
        case depositDayOfPeriod = "deposit_day_of_period"
        case nextDepositAt = "next_deposit_at"
        case colorHex = "color_hex"
        case iconKey = "icon_key"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct SavingsRecord: Codable, Equatable, Identifiable {
    var id: String
    var planId: String
    var ledgerId: String
    var type: String // DEPOSIT | WITHDRAW
    var amountCents: Int64
    var locationName: String
    var occurredAt: Int64
    var isAuto: Int
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case planId = "plan_id"
        case ledgerId = "ledger_id"
        case type
        case amountCents = "amount_cents"
        case locationName = "location_name"
        case occurredAt = "occurred_at"
        case isAuto = "is_auto"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct ExpiryItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var name: String
    var itemType: String // MEMBERSHIP | PRODUCT
    var category: String
    var startDate: String
    var durationValue: Int
    var durationUnit: String // DAYS | MONTHS | YEARS | CUSTOM
    var expireDate: String
    var priceCents: Int64
    var colorHex: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var daysRemaining: Int {
        LuminaFormat.daysBetween(startYmd: LuminaFormat.todayYmd(), endYmd: expireDate)
    }

    var totalDurationDays: Int {
        max(1, LuminaFormat.daysBetween(startYmd: startDate, endYmd: expireDate))
    }

    var remainingProgress: Double {
        min(1.0, max(0.0, Double(daysRemaining) / Double(totalDurationDays)))
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case name
        case itemType = "item_type"
        case category
        case startDate = "start_date"
        case durationValue = "duration_value"
        case durationUnit = "duration_unit"
        case expireDate = "expire_date"
        case priceCents = "price_cents"
        case colorHex = "color_hex"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct TimelineEvent: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var eventDate: String
    var startTime: String
    var endTime: String?
    var durationSeconds: Int64
    var category: String
    var iconKey: String
    var colorHex: String
    var repeatRule: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var computedDurationSeconds: Int64 {
        if durationSeconds > 0 { return durationSeconds }
        guard let end = endTime, !end.isEmpty else { return 0 }
        let s = startTime.split(separator: ":").compactMap { Int($0) }
        let e = end.split(separator: ":").compactMap { Int($0) }
        guard s.count >= 2, e.count >= 2 else { return 0 }
        let sMin = s[0] * 60 + s[1]
        let eMin = e[0] * 60 + e[1]
        let diff = eMin >= sMin ? (eMin - sMin) : (24 * 60 - sMin + eMin)
        return Int64(diff * 60)
    }

    var formattedDuration: String? {
        let sec = computedDurationSeconds
        guard sec > 0 else { return nil }
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        return String(format: "时长 %02d:%02d:%02d", h, m, s)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title
        case eventDate = "event_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case durationSeconds = "duration_seconds"
        case category
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case repeatRule = "repeat_rule"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct TodoSubtask: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var done: Bool

    enum CodingKeys: String, CodingKey {
        case title, done
    }

    init(title: String, done: Bool = false) {
        self.id = UUID().uuidString
        self.title = title
        self.done = done
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID().uuidString
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.done = (try? c.decode(Bool.self, forKey: .done)) ?? false
    }
}

struct TodoTask: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var category: String
    var dueDate: String?
    var dueTime: String?
    var repeatLabel: String
    var subtasksJson: String
    var isCompleted: Int
    var completedAt: Int64?
    var colorHex: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var completed: Bool { isCompleted == 1 }

    var subtasks: [TodoSubtask] {
        guard let data = subtasksJson.data(using: .utf8),
              let list = try? JSONDecoder().decode([TodoSubtask].self, from: data) else { return [] }
        return list.filter { !$0.title.isEmpty }
    }

    var daysUntilDue: Int? {
        guard let due = dueDate, !due.isEmpty else { return nil }
        return LuminaFormat.daysBetween(startYmd: LuminaFormat.todayYmd(), endYmd: due)
    }

    static func encodeSubtasks(_ list: [TodoSubtask]) -> String {
        guard let data = try? JSONEncoder().encode(list), let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, category
        case dueDate = "due_date"
        case dueTime = "due_time"
        case repeatLabel = "repeat_label"
        case subtasksJson = "subtasks_json"
        case isCompleted = "is_completed"
        case completedAt = "completed_at"
        case colorHex = "color_hex"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

// MARK: - Sync & Snapshot Containers

struct SyncPayload: Codable {
    var accounts: [Account] = []
    var categories: [Category] = []
    var transactions: [LedgerTransaction] = []
    var budgets: [Budget] = []
    var recurringBills: [RecurringBill] = []
    var ownedAssets: [OwnedAsset] = []
    var anniversaries: [AnniversaryItem] = []
    var memos: [MemoItem] = []
    var savingsPlans: [SavingsPlan] = []
    var savingsRecords: [SavingsRecord] = []
    var expiryItems: [ExpiryItem] = []
    var timelineEvents: [TimelineEvent] = []
    var todoTasks: [TodoTask] = []

    init(
        accounts: [Account] = [],
        categories: [Category] = [],
        transactions: [LedgerTransaction] = [],
        budgets: [Budget] = [],
        recurringBills: [RecurringBill] = [],
        ownedAssets: [OwnedAsset] = [],
        anniversaries: [AnniversaryItem] = [],
        memos: [MemoItem] = [],
        savingsPlans: [SavingsPlan] = [],
        savingsRecords: [SavingsRecord] = [],
        expiryItems: [ExpiryItem] = [],
        timelineEvents: [TimelineEvent] = [],
        todoTasks: [TodoTask] = []
    ) {
        self.accounts = accounts
        self.categories = categories
        self.transactions = transactions
        self.budgets = budgets
        self.recurringBills = recurringBills
        self.ownedAssets = ownedAssets
        self.anniversaries = anniversaries
        self.memos = memos
        self.savingsPlans = savingsPlans
        self.savingsRecords = savingsRecords
        self.expiryItems = expiryItems
        self.timelineEvents = timelineEvents
        self.todoTasks = todoTasks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accounts = (try? c.decode([Account].self, forKey: .accounts)) ?? []
        categories = (try? c.decode([Category].self, forKey: .categories)) ?? []
        transactions = (try? c.decode([LedgerTransaction].self, forKey: .transactions)) ?? []
        budgets = (try? c.decode([Budget].self, forKey: .budgets)) ?? []
        recurringBills = (try? c.decode([RecurringBill].self, forKey: .recurringBills)) ?? []
        ownedAssets = (try? c.decode([OwnedAsset].self, forKey: .ownedAssets)) ?? []
        anniversaries = (try? c.decode([AnniversaryItem].self, forKey: .anniversaries)) ?? []
        memos = (try? c.decode([MemoItem].self, forKey: .memos)) ?? []
        savingsPlans = (try? c.decode([SavingsPlan].self, forKey: .savingsPlans)) ?? []
        savingsRecords = (try? c.decode([SavingsRecord].self, forKey: .savingsRecords)) ?? []
        expiryItems = (try? c.decode([ExpiryItem].self, forKey: .expiryItems)) ?? []
        timelineEvents = (try? c.decode([TimelineEvent].self, forKey: .timelineEvents)) ?? []
        todoTasks = (try? c.decode([TodoTask].self, forKey: .todoTasks)) ?? []
    }
}

struct LedgerSnapshot: Equatable {
    var accounts: [Account] = []
    var categories: [Category] = []
    var transactions: [LedgerTransaction] = []
    var budgets: [Budget] = []
    var recurringBills: [RecurringBill] = []
    var ownedAssets: [OwnedAsset] = []
    var anniversaries: [AnniversaryItem] = []
    var memos: [MemoItem] = []
    var savingsPlans: [SavingsPlan] = []
    var savingsRecords: [SavingsRecord] = []
    var expiryItems: [ExpiryItem] = []
    var timelineEvents: [TimelineEvent] = []
    var todoTasks: [TodoTask] = []
}

struct DailyReminderConfig: Codable, Equatable {
    var enabled: Bool = false
    var hour: Int = 21
    var minute: Int = 0
    var message: String = "随手一记，记录今天的每一笔收支吧"

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

// MARK: - Formatters & Utilities

extension Date {
    static var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000.0) }
    var ms: Int64 { Int64(self.timeIntervalSince1970 * 1000.0) }
    init(ms: Int64) { self.init(timeIntervalSince1970: Double(ms) / 1000.0) }
}

extension Array where Element == Category {
    func sortedWithOtherLast() -> [Category] {
        self.sorted { a, b in
            if a.isOtherCategory != b.isOtherCategory { return !a.isOtherCategory }
            if a.sortOrder != b.sortOrder { return a.sortOrder < b.sortOrder }
            return a.createdAt < b.createdAt
        }
    }
}

enum LuminaFormat {
    private static let ymdFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let ymFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f
    }()

    private static let dotDateHourFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy.MM.dd.HH"
        return f
    }()

    private static let reminderFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy.MM.dd HH:mm"
        return f
    }()

    private static let hmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    static func genId(_ prefix: String) -> String {
        "\(prefix)_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12).lowercased())"
    }

    static func todayYmd() -> String { ymdFormatter.string(from: Date()) }
    static func currentYm() -> String { ymFormatter.string(from: Date()) }
    static func currentHm() -> String { hmFormatter.string(from: Date()) }
    static func ymd(from date: Date) -> String { ymdFormatter.string(from: date) }
    static func ymd(fromMs ms: Int64) -> String { ymdFormatter.string(from: Date(ms: ms)) }
    static func ym(fromMs ms: Int64) -> String { ymFormatter.string(from: Date(ms: ms)) }
    static func dotDateHour(fromMs ms: Int64) -> String { dotDateHourFormatter.string(from: Date(ms: ms)) }
    static func reminderDateTime(fromMs ms: Int64) -> String { reminderFormatter.string(from: Date(ms: ms)) }

    static func date(fromYmd ymd: String) -> Date {
        ymdFormatter.date(from: ymd) ?? Date()
    }

    static func occurredAtMs(forDate date: Date) -> Int64 {
        let cal = Calendar.current
        let nowComp = cal.dateComponents([.hour, .minute, .second], from: Date())
        var comp = cal.dateComponents([.year, .month, .day], from: date)
        comp.hour = nowComp.hour
        comp.minute = nowComp.minute
        comp.second = nowComp.second
        return (cal.date(from: comp) ?? date).ms
    }

    static func shiftYm(_ ym: String, byMonths delta: Int) -> String {
        guard let d = ymFormatter.date(from: ym),
              let shifted = Calendar.current.date(byAdding: .month, value: delta, to: d) else {
            return ym
        }
        return ymFormatter.string(from: shifted)
    }

    static func ymDisplay(_ ym: String) -> String {
        let parts = ym.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return ym }
        return "\(y)年\(m)月"
    }

    static func monthBadge(_ ym: String) -> String {
        let cur = currentYm()
        if ym == cur { return "本月" }
        if ym == shiftYm(cur, byMonths: -1) { return "上月" }
        let parts = ym.split(separator: "-")
        if parts.count == 2, let m = Int(parts[1]) { return "\(m)月" }
        return ym
    }

    static func daysInMonth(_ ym: String) -> Int {
        guard let d = ymFormatter.date(from: ym),
              let range = Calendar.current.range(of: .day, in: .month, for: d) else { return 30 }
        return range.count
    }

    static func daysBetween(startYmd: String, endYmd: String) -> Int {
        let cal = Calendar.current
        let d1 = cal.startOfDay(for: date(fromYmd: startYmd))
        let d2 = cal.startOfDay(for: date(fromYmd: endYmd))
        return cal.dateComponents([.day], from: d1, to: d2).day ?? 0
    }

    static func dayGroupLabel(_ dateKey: String) -> String {
        let cal = Calendar.current
        let today = ymd(from: Date())
        let yest = ymd(from: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        let beforeYest = ymd(from: cal.date(byAdding: .day, value: -2, to: Date()) ?? Date())
        if dateKey == today { return "今天" }
        if dateKey == yest { return "昨天" }
        if dateKey == beforeYest { return "前天" }
        let parts = dateKey.split(separator: "-")
        if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) {
            let curYear = cal.component(.year, from: Date())
            return y == curYear ? "\(m)月\(d)日" : String(format: "%d.%02d.%02d", y, m, d)
        }
        return dateKey
    }

    static func computeExpireDate(startYmd: String, value: Int, unit: String) -> String {
        let base = date(fromYmd: startYmd)
        let v = max(1, value)
        let cal = Calendar.current
        let out: Date
        switch unit {
        case "DAYS": out = cal.date(byAdding: .day, value: v, to: base) ?? base
        case "MONTHS": out = cal.date(byAdding: .month, value: v, to: base) ?? base
        case "YEARS": out = cal.date(byAdding: .year, value: v, to: base) ?? base
        default: out = base
        }
        return ymd(from: out)
    }

    static func yuan(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "¥ ****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        return String(format: "%@¥%.2f", sign, val)
    }

    static func yuanSpaced(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "¥ ****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        return String(format: "%@¥ %.2f", sign, val)
    }

    static func yuanCompact(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        if val >= 10000.0 { return String(format: "%@¥%.2f万", sign, val / 10000.0) }
        if val.truncatingRemainder(dividingBy: 1.0) == 0 { return String(format: "%@¥%.0f", sign, val) }
        return String(format: "%@¥%.2f", sign, val)
    }

    static func centsToInput(_ cents: Int64) -> String {
        if cents <= 0 { return "" }
        let val = Double(cents) / 100.0
        if val.truncatingRemainder(dividingBy: 1.0) == 0 { return String(format: "%.0f", val) }
        let s = String(format: "%.2f", val)
        return s.hasSuffix("0") ? String(s.dropLast()) : s
    }

    static func parseExpressionToCents(_ expr: String) -> Int64 {
        let clean = expr.replacingOccurrences(of: " ", with: "")
        guard !clean.isEmpty else { return 0 }
        let pattern = "[+-]?[0-9]*\\.?[0-9]+"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let ns = clean as NSString
        let matches = regex.matches(in: clean, range: NSRange(location: 0, length: ns.length))
        var total = 0.0
        for m in matches {
            if let v = Double(ns.substring(with: m.range)) {
                total += v
            }
        }
        return max(0, Int64((total * 100.0).rounded()))
    }

    static func momDelta(current: Int64, previous: Int64) -> (text: String, diff: Int64) {
        let diff = current - previous
        if previous == 0 && current == 0 { return ("持平", 0) }
        if previous == 0 { return ("较上月新增", diff) }
        let pct = (Double(diff) / Double(abs(previous))) * 100.0
        let sign = pct >= 0 ? "+" : ""
        return (String(format: "较上月 %@%.0f%%", sign, pct), diff)
    }

    // MARK: Milk Tea Detection (1:1 Android BillCalendarDialog)

    static let milkTeaKeywords: [String] = [
        "奶茶", "茶饮", "饮品", "果茶", "柠檬茶", "轻乳茶", "牛乳", "鲜奶", "芝士", "芋泥", "波波",
        "杨枝甘露", "烧仙草", "抹茶", "乌龙", "拿铁", "美式", "咖啡", "生椰", "伯牙", "桂馥", "多肉",
        "霸王茶姬", "喜茶", "奈雪", "茶百道", "古茗", "蜜雪", "冰城", "一点点", "沪上阿姨", "茶颜",
        "书亦", "coco", "库迪", "瑞幸", "星巴克", "益禾堂", "甜啦啦", "茉莉奶白", "爷爷不泡茶", "柠季",
        "乐乐茶", "七分甜", "阿嬷手作", "茶话弄", "百分茶", "茶救星球", "眷茶", "悸动"
    ]

    static func isMilkTeaTransaction(_ tx: LedgerTransaction, category: Category?) -> Bool {
        guard tx.txType == .expense else { return false }
        let catName = (category?.name ?? "").lowercased()
        let noteLower = tx.note.lowercased()
        if catName.contains("奶茶") || catName.contains("茶饮") || catName.contains("饮品")
            || catName.contains("咖啡") || catName.contains("饮料") || category?.iconKey == "local_cafe" {
            return true
        }
        return milkTeaKeywords.contains { noteLower.contains($0) }
    }
}

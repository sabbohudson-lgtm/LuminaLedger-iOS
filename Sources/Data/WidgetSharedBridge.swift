import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

struct WidgetSharedSnapshot: Codable, Equatable {
    var ledgerName: String
    var themeStyleRaw: String
    var monthLabel: String
    var monthExpenseCents: Int64
    var monthIncomeCents: Int64
    var monthBudgetLimitCents: Int64
    var budgetRemainingCents: Int64
    var budgetRatio: Double // 0..1 remaining
    var nearestAnniversaryTitle: String?
    var nearestAnniversaryDays: Int?
    var pendingReimburseCount: Int
    var updatedAtMs: Int64

    static let placeholder = WidgetSharedSnapshot(
        ledgerName: "默认账本",
        themeStyleRaw: "LAVENDER_WHITE",
        monthLabel: "本月",
        monthExpenseCents: 0,
        monthIncomeCents: 0,
        monthBudgetLimitCents: 0,
        budgetRemainingCents: 0,
        budgetRatio: 1.0,
        nearestAnniversaryTitle: nil,
        nearestAnniversaryDays: nil,
        pendingReimburseCount: 0,
        updatedAtMs: Int64(Date().timeIntervalSince1970 * 1000.0)
    )
}

struct PendingOCRAmountPayload: Codable, Equatable {
    var candidates: [Double]
    var suggestedNote: String
    var rawText: String
    var createdAtMs: Int64
}

enum WidgetSharedBridge {
    static let appGroupId = "group.com.luminaledger.app"
    static let snapshotKey = "heynote_widget_snapshot_v1"
    static let pendingOCRKey = "heynote_pending_ocr_v1"

    private static var groupDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupId)
    }

    static func writeSnapshot(_ snapshot: WidgetSharedSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        groupDefaults?.set(data, forKey: snapshotKey)
        UserDefaults.standard.set(data, forKey: snapshotKey)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func readSnapshot() -> WidgetSharedSnapshot {
        if let data = groupDefaults?.data(forKey: snapshotKey),
           let snap = try? JSONDecoder().decode(WidgetSharedSnapshot.self, from: data) {
            return snap
        }
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let snap = try? JSONDecoder().decode(WidgetSharedSnapshot.self, from: data) {
            return snap
        }
        return .placeholder
    }

    static func savePendingOCR(_ payload: PendingOCRAmountPayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        groupDefaults?.set(data, forKey: pendingOCRKey)
        UserDefaults.standard.set(data, forKey: pendingOCRKey)
    }

    static func consumePendingOCR() -> PendingOCRAmountPayload? {
        let data = groupDefaults?.data(forKey: pendingOCRKey) ?? UserDefaults.standard.data(forKey: pendingOCRKey)
        groupDefaults?.removeObject(forKey: pendingOCRKey)
        UserDefaults.standard.removeObject(forKey: pendingOCRKey)
        guard let data,
              let payload = try? JSONDecoder().decode(PendingOCRAmountPayload.self, from: data) else {
            return nil
        }
        return payload
    }
}

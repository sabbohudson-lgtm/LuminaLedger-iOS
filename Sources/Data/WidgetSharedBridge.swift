import Foundation
import Security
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
        updatedAtMs: 0
    )
}

struct PendingOCRAmountPayload: Codable, Equatable {
    var candidates: [Double]
    var suggestedNote: String
    var rawText: String
    var createdAtMs: Int64
}

/// Multi-channel App <-> WidgetExtension shared bridge.
/// Automatically discovers real App Groups AND Shared Keychain Access Groups from
/// `embedded.mobileprovision` so Zeus, ESign, AltStore, SideStore, TrollStore, and
/// standard Xcode developer builds all sync widget data automatically with zero edits.
enum WidgetSharedBridge {
    static let fallbackAppGroupId = "group.com.luminaledger.app"
    static let snapshotKey = "heynote_widget_snapshot_v1"
    static let snapshotFileName = "heynote_widget_snapshot_v1.json"
    static let pendingOCRKey = "heynote_pending_ocr_v1"
    static let keychainService = "com.luminaledger.heynote.widget"
    static let keychainSnapshotAccount = "widget_snapshot_v1"
    static let keychainSharedSuffix = "com.luminaledger.heynote.shared"

    // MARK: - Dynamic Provisioning & Entitlement Discovery

    private struct ProvisionedChannels {
        let appGroups: [String]
        let keychainGroups: [String]
    }

    private static let discoveredChannels: ProvisionedChannels = resolveChannels()

    private static func resolveMainAppBundleId() -> String {
        let current = Bundle.main.bundleIdentifier ?? "com.luminaledger.app"
        if Bundle.main.bundleURL.pathExtension.lowercased() == "appex" {
            let parentAppURL = Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            if let parentBundle = Bundle(url: parentAppURL),
               let parentId = parentBundle.bundleIdentifier, !parentId.isEmpty {
                return parentId
            }
            let parts = current.split(separator: ".")
            if parts.count > 1 {
                return parts.dropLast().joined(separator: ".")
            }
        }
        return current
    }

    private static func mobileProvisionURLs() -> [URL] {
        var urls: [URL] = []
        if let own = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            urls.append(own)
        }
        if Bundle.main.bundleURL.pathExtension.lowercased() == "appex" {
            let parentAppURL = Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            let parentProv = parentAppURL.appendingPathComponent("embedded.mobileprovision")
            if FileManager.default.fileExists(atPath: parentProv.path) {
                urls.append(parentProv)
            }
        }
        return urls
    }

    private static func parseProvisioningEntitlements(from url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let startTag = Data("<plist".utf8)
        let endTag = Data("</plist>".utf8)
        guard let startRange = data.range(of: startTag),
              let endRange = data.range(of: endTag, in: startRange.lowerBound..<data.endIndex) else {
            return nil
        }
        let plistData = data.subdata(in: startRange.lowerBound..<endRange.upperBound)
        guard let obj = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
              let root = obj as? [String: Any],
              let entitlements = root["Entitlements"] as? [String: Any] else {
            return nil
        }
        return entitlements
    }

    private static func resolveChannels() -> ProvisionedChannels {
        let mainBundleId = resolveMainAppBundleId()
        var appGroups: [String] = []
        var keychainGroups: [String] = []

        func appendUnique(_ list: inout [String], _ value: String) {
            let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !clean.contains("*"), !list.contains(clean) else { return }
            list.append(clean)
        }

        for url in mobileProvisionURLs() {
            guard let ent = parseProvisioningEntitlements(from: url) else { continue }

            // 1. Discover real App Groups granted by Zeus / ESign / AltStore / SideStore / Xcode
            if let groups = ent["com.apple.security.application-groups"] as? [String] {
                for g in groups {
                    if g.contains("*") {
                        let prefix = g.replacingOccurrences(of: "*", with: "")
                        appendUnique(&appGroups, prefix + mainBundleId)
                        appendUnique(&appGroups, prefix + "com.luminaledger.app")
                    } else {
                        appendUnique(&appGroups, g)
                    }
                }
            }

            // 2. Discover real Keychain Access Groups (works on Zeus/ESign even when App Groups are NOT enabled!)
            if let kcGroups = ent["keychain-access-groups"] as? [String] {
                for kg in kcGroups {
                    if kg.hasSuffix(".*") {
                        let teamPrefix = String(kg.dropLast(1)) // keeps trailing dot, e.g. "TEAMID."
                        appendUnique(&keychainGroups, teamPrefix + keychainSharedSuffix)
                        appendUnique(&keychainGroups, teamPrefix + mainBundleId)
                    } else {
                        appendUnique(&keychainGroups, kg)
                    }
                }
            }

            // Also derive team prefix from application-identifier (e.g. "TEAMID.com.xxx.app")
            if let appId = ent["application-identifier"] as? String,
               let dotIdx = appId.firstIndex(of: ".") {
                let teamPrefix = String(appId[...dotIdx])
                appendUnique(&keychainGroups, teamPrefix + keychainSharedSuffix)
            }
        }

        // 3. Always include dynamic group.<mainBundleId> and static fallback (for TrollStore & original bundle)
        appendUnique(&appGroups, "group.\(mainBundleId)")
        appendUnique(&appGroups, fallbackAppGroupId)

        return ProvisionedChannels(appGroups: appGroups, keychainGroups: keychainGroups)
    }

    // MARK: - Snapshot Write / Read (App Group File + App Group UserDefaults + Shared Keychain + Standard Defaults)

    static func writeSnapshot(_ snapshot: WidgetSharedSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }

        // Channel A & B: App Group container file + UserDefaults(suiteName:) across all discovered groups
        for gid in discoveredChannels.appGroups {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gid) {
                let fileURL = dir.appendingPathComponent(snapshotFileName)
                try? data.write(to: fileURL, options: .atomic)
            }
            if let defaults = UserDefaults(suiteName: gid) {
                defaults.set(data, forKey: snapshotKey)
                defaults.synchronize()
            }
        }

        // Channel C: Shared Keychain across all discovered Team Keychain Access Groups
        // Works on Zeus / ESign / Enterprise certs even when App Groups capability is absent!
        for kg in discoveredChannels.keychainGroups {
            writeKeychainData(data, account: keychainSnapshotAccount, accessGroup: kg)
        }
        // Also write default keychain (no explicit accessGroup)
        writeKeychainData(data, account: keychainSnapshotAccount, accessGroup: nil)

        // Channel D: Standard UserDefaults local fallback
        UserDefaults.standard.set(data, forKey: snapshotKey)

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func readSnapshot() -> WidgetSharedSnapshot {
        var candidates: [WidgetSharedSnapshot] = []

        func collect(_ data: Data?) {
            guard let data,
                  let snap = try? JSONDecoder().decode(WidgetSharedSnapshot.self, from: data) else {
                return
            }
            candidates.append(snap)
        }

        // Channel A & B: App Group container JSON file & UserDefaults
        for gid in discoveredChannels.appGroups {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gid) {
                let fileURL = dir.appendingPathComponent(snapshotFileName)
                collect(try? Data(contentsOf: fileURL))
            }
            collect(UserDefaults(suiteName: gid)?.data(forKey: snapshotKey))
        }

        // Channel C: Shared Keychain (auto-bridges main App <-> WidgetExtension on Zeus/ESign)
        for kg in discoveredChannels.keychainGroups {
            collect(readKeychainData(account: keychainSnapshotAccount, accessGroup: kg))
        }
        collect(readKeychainData(account: keychainSnapshotAccount, accessGroup: nil))

        // Channel D: Standard UserDefaults fallback
        collect(UserDefaults.standard.data(forKey: snapshotKey))

        // Pick the newest real snapshot across all working channels
        if let freshest = candidates.max(by: { $0.updatedAtMs < $1.updatedAtMs }) {
            return freshest
        }
        return .placeholder
    }

    // MARK: - Pending OCR Bridge (Shortcuts -> App)

    static func savePendingOCR(_ payload: PendingOCRAmountPayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        for gid in discoveredChannels.appGroups {
            UserDefaults(suiteName: gid)?.set(data, forKey: pendingOCRKey)
        }
        UserDefaults.standard.set(data, forKey: pendingOCRKey)
    }

    static func consumePendingOCR() -> PendingOCRAmountPayload? {
        var found: Data? = UserDefaults.standard.data(forKey: pendingOCRKey)
        for gid in discoveredChannels.appGroups {
            if let d = UserDefaults(suiteName: gid)?.data(forKey: pendingOCRKey) {
                if found == nil { found = d }
                UserDefaults(suiteName: gid)?.removeObject(forKey: pendingOCRKey)
            }
        }
        UserDefaults.standard.removeObject(forKey: pendingOCRKey)
        guard let data = found,
              let payload = try? JSONDecoder().decode(PendingOCRAmountPayload.self, from: data) else {
            return nil
        }
        return payload
    }

    // MARK: - Low-Level Keychain Helpers (iOS 16+ & App Extension Safe)

    private static func writeKeychainData(_ data: Data, account: String, accessGroup: String?) {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }

        let updateAttrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
        if status == errSecItemNotFound {
            var insertQuery = query
            insertQuery[kSecValueData as String] = data
            insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(insertQuery as CFDictionary, nil)
        }
    }

    private static func readKeychainData(account: String, accessGroup: String?) -> Data? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }
}

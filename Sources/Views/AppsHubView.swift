import SwiftUI

enum AppHubRoute: Hashable {
    case assets
    case savings
    case anniversaries
    case memos
    case expiry
    case timeline
    case goodItems
}

struct AppsHubView: View {
    @EnvironmentObject var store: AppStore
    @Binding var path: [AppHubRoute]

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack(path: $path) {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("应用")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(p.textPrimary)
                            Text("实用小工具，记录生活的每一面")
                                .font(.system(size: 13))
                                .foregroundColor(p.textMuted)
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 6)

                        // 1. 我的资产 · 天青雾蓝
                        let assets = store.snapshot.ownedAssets
                        let totalAssetVal = assets.reduce(Int64(0)) { $0 + $1.totalValueCents }
                        let totalDaily = assets.filter { $0.status != "RETIRED" }.reduce(0.0) { $0 + $1.dailyYuan }
                        let assetStatus = assets.isEmpty
                            ? "暂未录入资产"
                            : "总价值 \(LuminaFormat.yuanCompact(totalAssetVal, hidden: store.hideAmounts)) · 日均 \(store.hideAmounts ? "****" : String(format: "¥%.1f", totalDaily))"
                        NavigationLink(value: AppHubRoute.assets) {
                            AppHubModuleCard(
                                title: "我的资产",
                                status: assetStatus,
                                symbol: "laptopcomputer",
                                accent: Color(hex: "#5A8BE8"),
                                iconBg: Color(hex: "#E7F1FF"),
                                cardBg: Color(hex: "#F3F8FF"),
                                borderColor: Color(hex: "#E1EDFD"),
                                rightPill: assets.isEmpty ? nil : "\(assets.count) 件"
                            )
                        }.buttonStyle(.plain)

                        // 2. 存钱计划 · 浅玉薄荷（底部 4pt 细进度条）
                        let plans = store.snapshot.savingsPlans
                        let activePlanIds = Set(plans.map { $0.id })
                        let totalSaved = store.snapshot.savingsRecords
                            .filter { activePlanIds.contains($0.planId) }
                            .reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
                        let totalTarget = plans.reduce(Int64(0)) { $0 + $1.targetCents }
                        let hasTarget = totalTarget > 0
                        let savProg = hasTarget ? min(1.0, max(0.0, Double(totalSaved) / Double(totalTarget))) : 0.0
                        let savStatus = hasTarget
                            ? "已存 \(LuminaFormat.yuanCompact(totalSaved, hidden: store.hideAmounts)) · 进度 \(Int((savProg * 100).rounded()))%"
                            : "已存 \(LuminaFormat.yuanCompact(totalSaved, hidden: store.hideAmounts)) · \(plans.count) 个计划"
                        NavigationLink(value: AppHubRoute.savings) {
                            AppHubModuleCard(
                                title: "存钱计划",
                                status: savStatus,
                                symbol: "banknote",
                                accent: Color(hex: "#2FA37E"),
                                iconBg: Color(hex: "#E4F6EE"),
                                cardBg: Color(hex: "#F2FBF7"),
                                borderColor: Color(hex: "#DDF2E8"),
                                rightPill: hasTarget ? "\(Int((savProg * 100).rounded()))%" : "\(plans.count) 个",
                                progressValue: hasTarget ? savProg : nil
                            )
                        }.buttonStyle(.plain)

                        // 3. 纪念日 · 柔雾樱粉
                        let nearestAnn = store.snapshot.anniversaries
                            .map { ($0, LunarCalendarHelper.computeCountdown(for: $0)) }
                            .filter { $0.1.daysUntil >= 0 }
                            .min { $0.1.daysUntil < $1.1.daysUntil }
                        NavigationLink(value: AppHubRoute.anniversaries) {
                            AppHubModuleCard(
                                title: "纪念日",
                                status: nearestAnn?.0.title ?? "暂无纪念日",
                                symbol: "birthday.cake",
                                accent: Color(hex: "#DC6E94"),
                                iconBg: Color(hex: "#FDEBF1"),
                                cardBg: Color(hex: "#FFF5F8"),
                                borderColor: Color(hex: "#FBE3EC"),
                                rightPill: nearestAnn?.1.badgeText ?? "去添加",
                                emphasizePill: nearestAnn != nil
                            )
                        }.buttonStyle(.plain)

                        // 4. 备忘录 · 暖杏米黄
                        let latestMemo = store.snapshot.memos.first
                        let memoTitle = latestMemo.map { m in
                            let first = m.title.isEmpty ? (m.content.components(separatedBy: "\n").first ?? "") : m.title
                            return first.isEmpty ? "未命名备忘" : first
                        } ?? "暂无备忘"
                        NavigationLink(value: AppHubRoute.memos) {
                            AppHubModuleCard(
                                title: "备忘录",
                                status: memoTitle,
                                symbol: "note.text",
                                accent: Color(hex: "#D49046"),
                                iconBg: Color(hex: "#FEF3DC"),
                                cardBg: Color(hex: "#FFFBF1"),
                                borderColor: Color(hex: "#F6EAD0"),
                                rightPill: latestMemo?.tag ?? "\(store.snapshot.memos.count) 条"
                            )
                        }.buttonStyle(.plain)

                        // 5. 会员与保质期 · 丁香藤紫
                        let nearestExp = store.snapshot.expiryItems.min { $0.daysRemaining < $1.daysRemaining }
                        let expPill: String = {
                            guard let ex = nearestExp else { return "去添加" }
                            if ex.daysRemaining < 0 { return "已过期" }
                            if ex.daysRemaining == 0 { return "今天到期" }
                            return "剩 \(ex.daysRemaining) 天"
                        }()
                        NavigationLink(value: AppHubRoute.expiry) {
                            AppHubModuleCard(
                                title: "会员与保质期",
                                status: nearestExp?.name ?? "暂无会员或商品记录",
                                symbol: "crown",
                                accent: Color(hex: "#7D6EE7"),
                                iconBg: Color(hex: "#EEEAFE"),
                                cardBg: Color(hex: "#F6F4FF"),
                                borderColor: Color(hex: "#E7E2FC"),
                                rightPill: expPill,
                                emphasizePill: nearestExp != nil && (nearestExp?.daysRemaining ?? 99) <= 7
                            )
                        }.buttonStyle(.plain)

                        // 6. 时间线 · 青靛松石
                        let todayStr = LuminaFormat.todayYmd()
                        let todayEvCnt = store.snapshot.timelineEvents.filter { $0.eventDate == todayStr }.count
                        let pendingTodoCnt = store.snapshot.todoTasks.filter { !$0.completed }.count
                        let tlStatus = (todayEvCnt == 0 && pendingTodoCnt == 0)
                            ? "记录每日轨迹与待办清单"
                            : "今日 \(todayEvCnt) 条轨迹 · \(pendingTodoCnt) 项待办"
                        NavigationLink(value: AppHubRoute.timeline) {
                            AppHubModuleCard(
                                title: "时间线",
                                status: tlStatus,
                                symbol: "clock.arrow.circlepath",
                                accent: Color(hex: "#2F9EB2"),
                                iconBg: Color(hex: "#E3F5F8"),
                                cardBg: Color(hex: "#F1FAFC"),
                                borderColor: Color(hex: "#D9EFF3"),
                                rightPill: pendingTodoCnt > 0 ? "待办 \(pendingTodoCnt)" : "今日 \(todayEvCnt)",
                                emphasizePill: pendingTodoCnt > 0
                            )
                        }.buttonStyle(.plain)

                        // 7. 好物清单 · 暖陶珊瑚
                        let goodItems = store.snapshot.goodItems
                        let fiveStarCnt = goodItems.filter { $0.rating >= 5 }.count
                        let goodStatus = goodItems.isEmpty
                            ? "收藏生活中高性价比与好用物品"
                            : "共 \(goodItems.count) 件 · \(fiveStarCnt) 件五星必囤"
                        NavigationLink(value: AppHubRoute.goodItems) {
                            AppHubModuleCard(
                                title: "好物清单",
                                status: goodStatus,
                                symbol: "sparkles",
                                accent: Color(hex: "#D97559"),
                                iconBg: Color(hex: "#FDECE6"),
                                cardBg: Color(hex: "#FFF6F3"),
                                borderColor: Color(hex: "#F9E0D7"),
                                rightPill: goodItems.isEmpty ? "去记录" : "\(goodItems.count) 件"
                            )
                        }.buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 108)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppHubRoute.self) { route in
                switch route {
                case .assets: AssetsView()
                case .savings: SavingsPlanView()
                case .anniversaries: AnniversariesView()
                case .memos: MemosView()
                case .expiry: ExpiryTrackerView()
                case .timeline: LuminaTimelineView()
                case .goodItems: GoodItemsView()
                }
            }
        }
    }
}

private struct AppHubModuleCard: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let status: String
    let symbol: String
    let accent: Color
    let iconBg: Color
    let cardBg: Color
    let borderColor: Color
    var rightPill: String? = nil
    var emphasizePill: Bool = false
    var progressValue: Double? = nil

    var body: some View {
        let p = store.themeStyle.palette
        let alpha: Double = store.customBgPath != nil ? 0.88 : 1.0
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(iconBg)
                    Image(systemName: symbol)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(accent)
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Text(status)
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundColor(p.textSecondary)
                        .lineLimit(1)
                }
                Spacer()

                if let pill = rightPill, !pill.isEmpty {
                    Text(pill)
                        .font(.system(size: 12, weight: emphasizePill ? .bold : .semibold).monospacedDigit())
                        .foregroundColor(accent)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(emphasizePill ? accent.opacity(0.14) : iconBg)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(accent.opacity(emphasizePill ? 0.34 : 0.16), lineWidth: 0.8))
                }
            }

            if let prog = progressValue {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(iconBg)
                        Capsule()
                            .fill(LinearGradient(colors: [accent.opacity(0.68), accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(6, geo.size.width * CGFloat(prog)))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(alpha), cardBg.opacity(0.76 * alpha), cardBg.opacity(alpha)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(borderColor, lineWidth: 0.9))
        .shadow(color: accent.opacity(0.08), radius: 10, y: 5)
    }
}

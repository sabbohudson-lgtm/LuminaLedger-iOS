import SwiftUI

enum AppHubRoute: Hashable {
    case assets
    case savings
    case anniversaries
    case memos
    case expiry
    case timeline
    case goodItems
    case counting
}

struct AppsHubView: View {
    @EnvironmentObject var store: AppStore
    @Binding var path: [AppHubRoute]
    @State private var showHiddenSection = false

    var body: some View {
        let p = store.themeStyle.palette
        let visibleModules = store.appHubLayout.orderedVisibleModules
        let hiddenModules = store.appHubLayout.hiddenModules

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

                        if visibleModules.isEmpty {
                            LuminaCard(cornerRadius: 20, padding: 24) {
                                Text("全部应用已折叠隐藏，可点下方展开或前往「我的 → 通用设置 → 应用页面管理」调整")
                                    .font(.system(size: 13))
                                    .foregroundColor(p.textMuted)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .multilineTextAlignment(.center)
                            }
                        } else {
                            ForEach(visibleModules) { module in
                                moduleLink(for: module, isPinned: store.appHubLayout.isPinned(module))
                            }
                        }

                        if !hiddenModules.isEmpty {
                            hiddenFoldSection(hiddenModules: hiddenModules, palette: p)
                        }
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
                case .counting: EasyCountingView()
                }
            }
        }
    }

    private func hiddenFoldSection(hiddenModules: [AppHubModuleId], palette p: LuminaPalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                withAnimation(.easeOut(duration: 0.22)) {
                    showHiddenSection.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(p.textMuted)
                    Text("已折叠隐藏的应用（\(hiddenModules.count)）")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.textSecondary)
                    Spacer()
                    Text(showHiddenSection ? "收起" : "展开")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(p.textMuted)
                    Image(systemName: showHiddenSection ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(p.textMuted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(p.surface.opacity(store.customBgPath != nil ? 0.86 : 0.96))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.cardBorder, lineWidth: 0.8))
            }
            .buttonStyle(.plain)

            if showHiddenSection {
                ForEach(hiddenModules) { module in
                    moduleLink(for: module, isPinned: false)
                        .opacity(0.92)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func moduleLink(for module: AppHubModuleId, isPinned: Bool) -> some View {
        switch module {
        case .assets:
            assetsCardLink(isPinned: isPinned)
        case .savings:
            savingsCardLink(isPinned: isPinned)
        case .anniversaries:
            anniversariesCardLink(isPinned: isPinned)
        case .memos:
            memosCardLink(isPinned: isPinned)
        case .expiry:
            expiryCardLink(isPinned: isPinned)
        case .timeline:
            timelineCardLink(isPinned: isPinned)
        case .goodItems:
            goodItemsCardLink(isPinned: isPinned)
        case .counting:
            countingCardLink(isPinned: isPinned)
        }
    }

    // 1. 我的资产 · 天青雾蓝
    private func assetsCardLink(isPinned: Bool) -> some View {
        let assets = store.snapshot.ownedAssets
        let totalAssetVal = assets.reduce(Int64(0)) { $0 + $1.totalValueCents }
        let totalDaily = assets.filter { $0.status != "RETIRED" }.reduce(0.0) { $0 + $1.dailyYuan }
        let assetStatus = assets.isEmpty
            ? "暂未录入资产"
            : "总价值 \(LuminaFormat.yuanCompact(totalAssetVal, hidden: store.hideAmounts)) · 日均 \(store.hideAmounts ? "****" : String(format: "¥%.1f", totalDaily))"
        return NavigationLink(value: AppHubRoute.assets) {
            AppHubModuleCard(
                title: "我的资产",
                status: assetStatus,
                symbol: "laptopcomputer",
                accent: Color(hex: "#5A8BE8"),
                iconBg: Color(hex: "#E7F1FF"),
                cardBg: Color(hex: "#F3F8FF"),
                borderColor: Color(hex: "#E1EDFD"),
                rightPill: assets.isEmpty ? nil : "\(assets.count) 件",
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 2. 存钱计划 · 浅玉薄荷（底部 4pt 细进度条）
    private func savingsCardLink(isPinned: Bool) -> some View {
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
        return NavigationLink(value: AppHubRoute.savings) {
            AppHubModuleCard(
                title: "存钱计划",
                status: savStatus,
                symbol: "banknote",
                accent: Color(hex: "#2FA37E"),
                iconBg: Color(hex: "#E4F6EE"),
                cardBg: Color(hex: "#F2FBF7"),
                borderColor: Color(hex: "#DDF2E8"),
                rightPill: hasTarget ? "\(Int((savProg * 100).rounded()))%" : "\(plans.count) 个",
                progressValue: hasTarget ? savProg : nil,
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 3. 纪念日 · 柔雾樱粉
    private func anniversariesCardLink(isPinned: Bool) -> some View {
        let nearestAnn = store.snapshot.anniversaries
            .map { ($0, LunarCalendarHelper.computeCountdown(for: $0)) }
            .filter { $0.1.daysUntil >= 0 }
            .min { $0.1.daysUntil < $1.1.daysUntil }
        return NavigationLink(value: AppHubRoute.anniversaries) {
            AppHubModuleCard(
                title: "纪念日",
                status: nearestAnn?.0.title ?? "暂无纪念日",
                symbol: "birthday.cake",
                accent: Color(hex: "#DC6E94"),
                iconBg: Color(hex: "#FDEBF1"),
                cardBg: Color(hex: "#FFF5F8"),
                borderColor: Color(hex: "#FBE3EC"),
                rightPill: nearestAnn?.1.badgeText ?? "去添加",
                emphasizePill: nearestAnn != nil,
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 4. 备忘录 · 暖杏米黄
    private func memosCardLink(isPinned: Bool) -> some View {
        let latestMemo = store.snapshot.memos.first
        let memoTitle = latestMemo.map { m in
            let first = m.title.isEmpty ? (m.content.components(separatedBy: "\n").first ?? "") : m.title
            return first.isEmpty ? "未命名备忘" : first
        } ?? "暂无备忘"
        return NavigationLink(value: AppHubRoute.memos) {
            AppHubModuleCard(
                title: "备忘录",
                status: memoTitle,
                symbol: "note.text",
                accent: Color(hex: "#D49046"),
                iconBg: Color(hex: "#FEF3DC"),
                cardBg: Color(hex: "#FFFBF1"),
                borderColor: Color(hex: "#F6EAD0"),
                rightPill: latestMemo?.tag ?? "\(store.snapshot.memos.count) 条",
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 5. 会员与保质期 · 丁香藤紫
    private func expiryCardLink(isPinned: Bool) -> some View {
        let nearestExp = store.snapshot.expiryItems.min { $0.daysRemaining < $1.daysRemaining }
        let expPill: String = {
            guard let ex = nearestExp else { return "去添加" }
            if ex.daysRemaining < 0 { return "已过期" }
            if ex.daysRemaining == 0 { return "今天到期" }
            return "剩 \(ex.daysRemaining) 天"
        }()
        return NavigationLink(value: AppHubRoute.expiry) {
            AppHubModuleCard(
                title: "会员与保质期",
                status: nearestExp?.name ?? "暂无会员或商品记录",
                symbol: "crown",
                accent: Color(hex: "#7D6EE7"),
                iconBg: Color(hex: "#EEEAFE"),
                cardBg: Color(hex: "#F6F4FF"),
                borderColor: Color(hex: "#E7E2FC"),
                rightPill: expPill,
                emphasizePill: nearestExp != nil && (nearestExp?.daysRemaining ?? 99) <= 7,
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 6. 时间线 · 青靛松石
    private func timelineCardLink(isPinned: Bool) -> some View {
        let todayStr = LuminaFormat.todayYmd()
        let todayEvCnt = store.snapshot.timelineEvents.filter { $0.eventDate == todayStr }.count
        let pendingTodoCnt = store.snapshot.todoTasks.filter { !$0.completed }.count
        let tlStatus = (todayEvCnt == 0 && pendingTodoCnt == 0)
            ? "记录每日轨迹与待办清单"
            : "今日 \(todayEvCnt) 条轨迹 · \(pendingTodoCnt) 项待办"
        return NavigationLink(value: AppHubRoute.timeline) {
            AppHubModuleCard(
                title: "时间线",
                status: tlStatus,
                symbol: "clock.arrow.circlepath",
                accent: Color(hex: "#2F9EB2"),
                iconBg: Color(hex: "#E3F5F8"),
                cardBg: Color(hex: "#F1FAFC"),
                borderColor: Color(hex: "#D9EFF3"),
                rightPill: pendingTodoCnt > 0 ? "待办 \(pendingTodoCnt)" : "今日 \(todayEvCnt)",
                emphasizePill: pendingTodoCnt > 0,
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 7. 好物清单 · 暖陶珊瑚
    private func goodItemsCardLink(isPinned: Bool) -> some View {
        let goodItems = store.snapshot.goodItems
        let fiveStarCnt = goodItems.filter { $0.rating >= 5 }.count
        let goodStatus = goodItems.isEmpty
            ? "收藏生活中高性价比与好用物品"
            : "共 \(goodItems.count) 件 · \(fiveStarCnt) 件五星必囤"
        return NavigationLink(value: AppHubRoute.goodItems) {
            AppHubModuleCard(
                title: "好物清单",
                status: goodStatus,
                symbol: "sparkles",
                accent: Color(hex: "#D97559"),
                iconBg: Color(hex: "#FDECE6"),
                cardBg: Color(hex: "#FFF6F3"),
                borderColor: Color(hex: "#F9E0D7"),
                rightPill: goodItems.isEmpty ? "去记录" : "\(goodItems.count) 件",
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
    }

    // 8. 轻松计数 · 橄榄青柠
    private func countingCardLink(isPinned: Bool) -> some View {
        let sessions = store.snapshot.countingSessions
        let activeSessions = sessions.filter { !$0.isFinished }
        let latest = activeSessions.first ?? sessions.first
        let statusText: String = {
            guard let s = latest else { return "多人计分、计费与自由计数" }
            if !s.isFinished {
                return "进行中 · \(s.title)（\(s.totalPeople)人 · \(s.totalQuantity)项）"
            }
            return "共 \(sessions.count) 场 · 最近 \(s.title)"
        }()
        let pillText: String = {
            guard let s = latest else { return "去计数" }
            switch s.modeEnum {
            case .score:
                return CountingMode.formatScore(s.totalCents, showPlus: false)
            case .currency:
                return s.totalCents != 0 ? LuminaFormat.yuanCompact(s.totalCents, hidden: store.hideAmounts) : "\(s.totalQuantity) 份"
            case .count:
                return "\(s.totalQuantity) 次"
            }
        }()
        return NavigationLink(value: AppHubRoute.counting) {
            AppHubModuleCard(
                title: "轻松计数",
                status: statusText,
                symbol: "plus.forwardslash.minus",
                accent: Color(hex: "#6D9C3B"),
                iconBg: Color(hex: "#ECF6E1"),
                cardBg: Color(hex: "#F6FBF0"),
                borderColor: Color(hex: "#E1EED3"),
                rightPill: pillText,
                emphasizePill: !activeSessions.isEmpty,
                isPinned: isPinned
            )
        }.buttonStyle(.plain)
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
    var isPinned: Bool = false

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
                    HStack(spacing: 5) {
                        Text(title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(p.textPrimary)
                        if isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(accent.opacity(0.82))
                        }
                    }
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

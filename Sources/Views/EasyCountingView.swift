import SwiftUI

// MARK: - 轻松计数：场次列表页（简洁无场景局限，支持计分 / 计费 / 纯计数）

struct EasyCountingView: View {
    @EnvironmentObject var store: AppStore

    @State private var editorBox: EditorBox<CountingSession>? = nil
    @State private var pendingDeleteSession: CountingSession? = nil
    @State private var pushedSessionId: String? = nil

    private let accent = Color(hex: "#6D9C3B")
    private let accentSoft = Color(hex: "#ECF6E1")

    private var sessions: [CountingSession] {
        store.snapshot.countingSessions
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if sessions.isEmpty {
                        emptyCard(palette: p)
                    } else {
                        ForEach(sessions) { session in
                            sessionRowCard(session, palette: p)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 48)
            }
        }
        .navigationTitle("轻松计数")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    editorBox = EditorBox(item: nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .navigationDestination(isPresented: Binding(
            get: { pushedSessionId != nil },
            set: { if !$0 { pushedSessionId = nil } }
        )) {
            if let sid = pushedSessionId {
                CountingSessionDetailView(sessionId: sid)
            }
        }
        .sheet(item: $editorBox) { box in
            CountingSessionEditorSheet(editing: box.item) { createdId in
                if box.item == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        pushedSessionId = createdId
                    }
                }
            }
        }
        .alert("确认删除该计数场次？", isPresented: Binding(
            get: { pendingDeleteSession != nil },
            set: { if !$0 { pendingDeleteSession = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteSession = nil }
            Button("确认删除", role: .destructive) {
                if let s = pendingDeleteSession {
                    store.deleteCountingSession(s.id)
                }
                pendingDeleteSession = nil
            }
        } message: {
            Text("删除后该场次内所有人员的计数明细将一并移除。")
        }
    }

    private func emptyCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 22, padding: 28) {
            VStack(spacing: 12) {
                Image(systemName: "plus.forwardslash.minus")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(accent)
                    .frame(width: 60, height: 60)
                    .background(accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("还没有计数场次")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(p.textPrimary)
                Text("支持游戏计分、门店点单、纯计数与云端自由模板，随时新建一场开始。")
                    .font(.system(size: 12.5))
                    .foregroundColor(p.textMuted)
                    .multilineTextAlignment(.center)
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    editorBox = EditorBox(item: nil)
                } label: {
                    Text("+ 新建计数场次")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(accent)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func sessionRowCard(_ session: CountingSession, palette p: LuminaPalette) -> some View {
        let mode = session.modeEnum
        let actions = [
            SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                editorBox = EditorBox(item: session)
            },
            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteSession = session
            }
        ]
        let valueDisplay: String = {
            switch mode {
            case .score:
                if let top = session.participants.max(by: { $0.totalCents < $1.totalCents }) {
                    return "\(top.name) \(CountingMode.formatScore(top.totalCents, showPlus: true))"
                }
                return "0分"
            case .currency:
                return session.totalCents != 0 ? LuminaFormat.yuan(session.totalCents, hidden: store.hideAmounts) : "¥0.00"
            case .count:
                return "\(session.totalQuantity) 次"
            }
        }()

        return SwipeActionCard(actions: actions, onTap: {
            pushedSessionId = session.id
        }) {
            LuminaCard(cornerRadius: 20, padding: 15) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text(session.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(p.textPrimary)
                            .lineLimit(1)
                        Text(mode.shortLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(mode == .score ? p.primary : (mode == .currency ? accent : Color(hex: "#2F9EB2")))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(mode == .score ? p.primarySoft : (mode == .currency ? accentSoft : Color(hex: "#E3F5F8")))
                            .clipShape(Capsule())
                        Text(session.isFinished ? "已结束" : "进行中")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(session.isFinished ? p.textMuted : accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(session.isFinished ? p.surfaceElevated : accentSoft)
                            .clipShape(Capsule())
                        if session.isSharedWithFriends {
                            Text("好友同步")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Color(hex: "#5A8BE8"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(hex: "#E7F1FF"))
                                .clipShape(Capsule())
                        }
                        Spacer()
                        Text(session.sessionDate.replacingOccurrences(of: "-", with: "."))
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundColor(p.textMuted)
                    }

                    HStack(alignment: .firstTextBaseline) {
                        HStack(spacing: 12) {
                            Label("\(session.totalPeople) 人", systemImage: "person.2")
                            Label("\(session.totalQuantity) 次", systemImage: "number")
                        }
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundColor(p.textSecondary)

                        Spacer()

                        Text(valueDisplay)
                            .font(.system(size: 16.5, weight: .bold).monospacedDigit())
                            .foregroundColor(accent)
                    }

                    if session.hasCostTarget {
                        let cost = session.totalCostCents
                        let diff = session.totalCents - cost
                        HStack {
                            Text("成本 \(LuminaFormat.yuanCompact(cost, hidden: store.hideAmounts)) · 预回本 \(LuminaFormat.yuanCompact(session.totalCents, hidden: store.hideAmounts))")
                                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                .foregroundColor(p.textSecondary)
                            Spacer()
                            Text(diff >= 0 ? "已回本 +\(LuminaFormat.yuanCompact(diff, hidden: store.hideAmounts))" : "还差 \(LuminaFormat.yuanCompact(-diff, hidden: store.hideAmounts))")
                                .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                                .foregroundColor(diff >= 0 ? Color(hex: "#16A37A") : Color(hex: "#D49046"))
                        }
                    }

                    if !session.note.isEmpty {
                        Text(session.note)
                            .font(.system(size: 12))
                            .foregroundColor(p.textMuted)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

// MARK: - 场次内：单页上下按人分组独立计数（支持分类快捷加项 + 三模式）

private struct CountingParticipantEditorTarget: Identifiable {
    let id = UUID()
    let participant: CountingParticipant?
}

private struct CountingItemEditorTarget: Identifiable {
    let id = UUID()
    let participantId: String
    let participantName: String
    let editingItem: CountingItem?
}

private struct CountingSessionDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let sessionId: String

    @State private var collapsedParticipantIds: Set<String> = []
    @State private var selectedPresetCategoryByPerson: [String: String] = [:]
    @State private var participantTarget: CountingParticipantEditorTarget? = nil
    @State private var itemTarget: CountingItemEditorTarget? = nil
    @State private var showPresetsManager: Bool = false
    @State private var showSummarySheet: Bool = false
    @State private var sessionEditorBox: EditorBox<CountingSession>? = nil
    @State private var pendingDeleteParticipant: CountingParticipant? = nil

    private let accent = Color(hex: "#6D9C3B")
    private let accentSoft = Color(hex: "#ECF6E1")
    private let avatarColors = ["#6D9C3B", "#5A8BE8", "#DC6E94", "#D49046", "#7D6EE7", "#2F9EB2", "#D97559", "#2FA37E"]

    private var session: CountingSession? {
        store.snapshot.countingSessions.first(where: { $0.id == sessionId })
    }

    private func presetCategories(from presets: [CountingPreset]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for pr in presets {
            let clean = pr.category.trimmingCharacters(in: .whitespaces)
            if !clean.isEmpty && seen.insert(clean).inserted {
                out.append(clean)
            }
        }
        return out
    }

    var body: some View {
        let p = store.themeStyle.palette
        if let cur = session {
            let mode = cur.modeEnum
            let participants = cur.orderedParticipants(currentUserId: store.currentUser?.id)
            let presets = cur.presets
            let categories = presetCategories(from: presets)
            let existingUserIds = Set(cur.participants.compactMap { ($0.userId ?? "").isEmpty ? nil : $0.userId })

            LuminaBackdrop {
                ZStack(alignment: .bottom) {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 14) {
                            topTotalsCard(cur, mode: mode, palette: p)
                            quickActionToolbar(cur, presetsCount: presets.count, palette: p)

                            if participants.isEmpty {
                                emptyParticipantsCard(palette: p)
                            } else {
                                ForEach(Array(participants.enumerated()), id: \.element.id) { idx, person in
                                    participantGroupCard(
                                        session: cur,
                                        mode: mode,
                                        person: person,
                                        index: idx,
                                        presets: presets,
                                        categories: categories,
                                        palette: p
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 108)
                    }

                    bottomSummaryBar(cur, mode: mode, palette: p)
                }
            }
            .navigationTitle(cur.title)
            .navigationBarTitleDisplayMode(.inline)
            .task(id: "\(cur.id)_\(cur.isSharedWithFriends)_\(cur.isFinished)") {
                await store.refreshFriends()
                guard cur.isSharedWithFriends && !cur.isFinished else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 4_500_000_000)
                    guard !Task.isCancelled else { break }
                    await store.syncNow(forceFullPull: false, silent: true)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sessionEditorBox = EditorBox(item: cur)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(item: $sessionEditorBox) { box in
                CountingSessionEditorSheet(editing: box.item) { _ in }
            }
            .sheet(item: $participantTarget) { target in
                ParticipantNameSheet(
                    editing: target.participant,
                    existingFriendUserIds: existingUserIds
                ) { name, friendUserId in
                    if let existing = target.participant {
                        renameParticipant(in: cur, participantId: existing.id, newName: name)
                    } else {
                        addParticipant(in: cur, name: name, userId: friendUserId)
                    }
                }
            }
            .sheet(item: $itemTarget) { target in
                CountingItemEditorSheet(
                    mode: mode,
                    participantName: target.participantName,
                    editingItem: target.editingItem,
                    tableDishes: cur.tableDishCatalog,
                    presets: presets,
                    categories: categories,
                    onSave: { name, unitPriceCents, qty, category in
                        saveItem(
                            in: cur,
                            participantId: target.participantId,
                            editingItemId: target.editingItem?.id,
                            name: name,
                            unitPriceCents: unitPriceCents,
                            quantity: qty,
                            category: category
                        )
                    },
                    onDelete: target.editingItem.map { item in
                        { removeItem(in: cur, participantId: target.participantId, itemId: item.id) }
                    }
                )
            }
            .sheet(isPresented: $showPresetsManager) {
                CountingPresetsManagerSheet(mode: mode, initialPresets: presets) { updated in
                    var next = cur
                    next.presetsJson = CountingSession.encodePresets(updated)
                    store.saveCountingSession(next, silent: true)
                }
            }
            .sheet(isPresented: $showSummarySheet) {
                CountingSummarySheet(
                    session: cur,
                    onToggleFinished: { finish in
                        var next = cur
                        next.status = finish ? "FINISHED" : "ACTIVE"
                        store.saveCountingSession(next, silent: false)
                    }
                )
            }
            .alert("确认移除成员「\(pendingDeleteParticipant?.name ?? "")」？", isPresented: Binding(
                get: { pendingDeleteParticipant != nil },
                set: { if !$0 { pendingDeleteParticipant = nil } }
            )) {
                Button("取消", role: .cancel) { pendingDeleteParticipant = nil }
                Button("确认移除", role: .destructive) {
                    if let person = pendingDeleteParticipant {
                        deleteParticipant(in: cur, participantId: person.id)
                    }
                    pendingDeleteParticipant = nil
                }
            } message: {
                Text("移除后该成员名下的独立计数记录也会一起清除。")
            }
        } else {
            LuminaBackdrop {
                VStack(spacing: 10) {
                    Text("该计数场次不存在或已被删除")
                        .font(.system(size: 14))
                        .foregroundColor(p.textMuted)
                    Button("返回") { dismiss() }
                }
            }
        }
    }

    // MARK: - Top Overview & Toolbar

    private func topTotalsCard(_ cur: CountingSession, mode: CountingMode, palette p: LuminaPalette) -> some View {
        let thirdTitle: String = {
            switch mode {
            case .score: return "当前领先"
            case .currency: return "实时合计"
            case .count: return "人均次数"
            }
        }()
        let thirdValue: String = {
            switch mode {
            case .score:
                if let top = cur.participants.max(by: { $0.totalCents < $1.totalCents }) {
                    return "\(top.name) \(CountingMode.formatScore(top.totalCents, showPlus: true))"
                }
                return "0分"
            case .currency:
                return LuminaFormat.yuan(cur.totalCents, hidden: store.hideAmounts)
            case .count:
                let avg = cur.totalPeople > 0 ? Double(cur.totalQuantity) / Double(cur.totalPeople) : 0
                return String(format: "%.1f 次", avg)
            }
        }()

        return LuminaCard(cornerRadius: 22, padding: 16) {
            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    statColumn(title: "参与人数", value: "\(cur.totalPeople) 人", color: p.textPrimary, palette: p)
                    Divider().frame(height: 36)
                    statColumn(title: "总记录", value: "\(cur.totalQuantity) 次", color: p.textPrimary, palette: p)
                    Divider().frame(height: 36)
                    statColumn(title: thirdTitle, value: thirdValue, color: accent, palette: p)
                }

                if cur.hasCostTarget {
                    buffetCostBanner(
                        title: "整桌成本 \(LuminaFormat.yuanCompact(cur.totalCostCents, hidden: store.hideAmounts))",
                        currentCents: cur.totalCents,
                        targetCents: cur.totalCostCents,
                        palette: p
                    )
                } else if mode == .currency && cur.totalPeople > 1 && cur.totalCents > 0 {
                    HStack {
                        Text(cur.isFinished ? "本场已结束归档" : "模式：\(mode.label)")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.textMuted)
                        Spacer()
                        Text("AA 人均 \(LuminaFormat.yuan(cur.averagePerPersonCents, hidden: store.hideAmounts))")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(accent)
                    }
                    .padding(.top, 2)
                }

                if cur.isSharedWithFriends {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.wave.2.fill")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "#5A8BE8"))
                        Text("好友共享同步中 · 您已优先置顶在第 1 位")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color(hex: "#5A8BE8"))
                        Spacer()
                    }
                }
            }
        }
    }

    private func buffetCostBanner(title: String, currentCents: Int64, targetCents: Int64, palette p: LuminaPalette) -> some View {
        let ratio = targetCents > 0 ? min(1.0, max(0.0, Double(currentCents) / Double(targetCents))) : 0.0
        let pct = targetCents > 0 ? Int((Double(currentCents) / Double(targetCents) * 100.0).rounded()) : 0
        let diff = currentCents - targetCents
        let isDone = diff >= 0
        let barColor = isDone ? Color(hex: "#16A37A") : Color(hex: "#D49046")

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(title) · 预回本 \(LuminaFormat.yuanCompact(currentCents, hidden: store.hideAmounts))")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(p.textSecondary)
                Spacer()
                Text(isDone ? "已回本 +\(LuminaFormat.yuanCompact(diff, hidden: store.hideAmounts)) (\(pct)%)" : "还差 \(LuminaFormat.yuanCompact(-diff, hidden: store.hideAmounts)) (\(pct)%)")
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundColor(barColor)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(barColor.opacity(0.16))
                    Capsule().fill(barColor).frame(width: max(4, geo.size.width * ratio))
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(barColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func statColumn(title: String, value: String, color: Color, palette p: LuminaPalette) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundColor(p.textMuted)
            Text(value)
                .font(.system(size: 16.5, weight: .bold).monospacedDigit())
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity)
    }

    private func quickActionToolbar(_ cur: CountingSession, presetsCount: Int, palette p: LuminaPalette) -> some View {
        HStack(spacing: 10) {
            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                participantTarget = CountingParticipantEditorTarget(participant: nil)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "person.badge.plus").font(.system(size: 13, weight: .semibold))
                    Text("添加成员").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                showPresetsManager = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 13, weight: .semibold))
                    Text(presetsCount > 0 ? "本场快捷项 (\(presetsCount))" : "配置快捷项目")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(p.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(p.primarySoft)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func emptyParticipantsCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 24) {
            VStack(spacing: 8) {
                Text("还没有参与成员")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(p.textPrimary)
                Button {
                    participantTarget = CountingParticipantEditorTarget(participant: nil)
                } label: {
                    Text("+ 添加第一位成员")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(accent)
                        .clipShape(Capsule())
                }.buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Per-Person Independent Group Card

    private func participantGroupCard(
        session cur: CountingSession,
        mode: CountingMode,
        person: CountingParticipant,
        index: Int,
        presets: [CountingPreset],
        categories: [String],
        palette p: LuminaPalette
    ) -> some View {
        let isCollapsed = collapsedParticipantIds.contains(person.id)
        let personColor = Color(hex: avatarColors[index % avatarColors.count])

        return LuminaCard(cornerRadius: 22, padding: 15) {
            VStack(alignment: .leading, spacing: 11) {
                participantHeader(
                    cur: cur,
                    mode: mode,
                    person: person,
                    personColor: personColor,
                    isCollapsed: isCollapsed,
                    palette: p
                )

                if !isCollapsed {
                    if cur.hasCostTarget {
                        buffetCostBanner(
                            title: "个人成本 \(LuminaFormat.yuanCompact(cur.costPerPersonCents, hidden: store.hideAmounts))",
                            currentCents: person.totalCents,
                            targetCents: cur.costPerPersonCents,
                            palette: p
                        )
                    }

                    if !presets.isEmpty {
                        participantQuickPresetSection(
                            cur: cur,
                            mode: mode,
                            person: person,
                            presets: presets,
                            categories: categories,
                            palette: p
                        )
                    }

                    if person.items.isEmpty {
                        Text(presets.isEmpty ? "暂未记录项目，点下方「+ 添加项目」开始计数" : "点上方快捷按钮从 0 直接 +1，或点下方自定义添加")
                            .font(.system(size: 12))
                            .foregroundColor(p.textMuted)
                            .padding(.vertical, 4)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(person.items) { item in
                                countingItemRow(
                                    cur: cur,
                                    mode: mode,
                                    person: person,
                                    item: item,
                                    accentColor: personColor,
                                    palette: p
                                )
                            }
                        }
                    }

                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        itemTarget = CountingItemEditorTarget(
                            participantId: person.id,
                            participantName: person.name,
                            editingItem: nil
                        )
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text("为「\(person.name)」添加项目")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .foregroundColor(personColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(personColor.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func participantHeader(
        cur: CountingSession,
        mode: CountingMode,
        person: CountingParticipant,
        personColor: Color,
        isCollapsed: Bool,
        palette p: LuminaPalette
    ) -> some View {
        let subText: String = {
            switch mode {
            case .score:
                return "共 \(person.totalQuantity) 次 · \(CountingMode.formatScore(person.totalCents, showPlus: true))"
            case .currency:
                return "共 \(person.totalQuantity) 份 · \(LuminaFormat.yuan(person.totalCents, hidden: store.hideAmounts))"
            case .count:
                return "累计 \(person.totalQuantity) 次"
            }
        }()
        let subColor: Color = {
            if mode == .score {
                if person.totalCents > 0 { return Color(hex: "#16A37A") }
                if person.totalCents < 0 { return p.expense }
                return p.textMuted
            }
            return person.totalCents > 0 ? personColor : p.textMuted
        }()

        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(personColor.opacity(0.15))
                Text(String(person.name.prefix(1)))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(personColor)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(person.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    if let uid = store.currentUser?.id, !uid.isEmpty, person.userId == uid {
                        Text("我")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(accentSoft)
                            .clipShape(Capsule())
                    } else if !(person.userId ?? "").isEmpty {
                        Text("好友")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(hex: "#5A8BE8"))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color(hex: "#E7F1FF"))
                            .clipShape(Capsule())
                    }
                    Button {
                        participantTarget = CountingParticipantEditorTarget(participant: person)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(p.textMuted)
                            .padding(4)
                    }.buttonStyle(.plain)
                }
                Text(subText)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(subColor)
            }

            Spacer()

            if cur.participants.count > 1 {
                Button {
                    pendingDeleteParticipant = person
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12.5))
                        .foregroundColor(p.textMuted.opacity(0.75))
                        .padding(6)
                }.buttonStyle(.plain)
            }

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    if isCollapsed {
                        collapsedParticipantIds.remove(person.id)
                    } else {
                        collapsedParticipantIds.insert(person.id)
                    }
                }
            } label: {
                Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(p.textMuted)
                    .frame(width: 28, height: 28)
                    .background(p.surfaceElevated)
                    .clipShape(Circle())
            }.buttonStyle(.plain)
        }
    }

    private func participantQuickPresetSection(
        cur: CountingSession,
        mode: CountingMode,
        person: CountingParticipant,
        presets: [CountingPreset],
        categories: [String],
        palette p: LuminaPalette
    ) -> some View {
        let activeCat = selectedPresetCategoryByPerson[person.id] ?? "全部"
        let filtered = activeCat == "全部" ? presets : presets.filter { $0.category == activeCat }

        return VStack(alignment: .leading, spacing: 7) {
            if categories.count >= 2 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(["全部"] + categories, id: \.self) { cat in
                            let sel = activeCat == cat
                            Button {
                                selectedPresetCategoryByPerson[person.id] = cat
                            } label: {
                                Text(cat)
                                    .font(.system(size: 11, weight: sel ? .bold : .medium))
                                    .foregroundColor(sel ? .white : p.textSecondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(sel ? accent : p.surfaceElevated)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(filtered) { pr in
                        let prColor = Color(hex: pr.colorHex)
                        let valSuffix: String = {
                            switch mode {
                            case .score: return " \(CountingMode.formatScore(pr.unitPriceCents, showPlus: true))"
                            case .currency: return pr.unitPriceCents != 0 ? " \(LuminaFormat.yuanCompact(pr.unitPriceCents))" : ""
                            case .count: return ""
                            }
                        }()
                        let curQty = person.items.first(where: { $0.name == pr.name && $0.unitPriceCents == pr.unitPriceCents })?.quantity ?? 0

                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            quickAddPreset(in: cur, participantId: person.id, preset: pr)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                Text("\(pr.name)\(valSuffix)")
                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                if curQty > 0 {
                                    Text("×\(curQty)")
                                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(prColor)
                                        .clipShape(Capsule())
                                }
                            }
                            .foregroundColor(prColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(prColor.opacity(0.11))
                            .overlay(Capsule().stroke(prColor.opacity(0.28), lineWidth: 0.8))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func countingItemRow(
        cur: CountingSession,
        mode: CountingMode,
        person: CountingParticipant,
        item: CountingItem,
        accentColor: Color,
        palette p: LuminaPalette
    ) -> some View {
        let unitLabel: String = {
            switch mode {
            case .score: return "\(CountingMode.formatScore(item.unitPriceCents, showPlus: true))/次"
            case .currency: return item.unitPriceCents != 0 ? "\(LuminaFormat.yuan(item.unitPriceCents))/份" : "¥0"
            case .count: return "纯计数"
            }
        }()
        let subtotalLabel: String? = {
            switch mode {
            case .score: return "小计 \(CountingMode.formatScore(item.subtotalCents, showPlus: true))"
            case .currency: return item.unitPriceCents != 0 ? "小计 \(LuminaFormat.yuan(item.subtotalCents, hidden: store.hideAmounts))" : nil
            case .count: return nil
            }
        }()
        let subColor: Color = {
            if mode == .score {
                if item.subtotalCents > 0 { return Color(hex: "#16A37A") }
                if item.subtotalCents < 0 { return p.expense }
                return p.textMuted
            }
            return accentColor
        }()

        return HStack(spacing: 10) {
            Button {
                itemTarget = CountingItemEditorTarget(
                    participantId: person.id,
                    participantName: person.name,
                    editingItem: item
                )
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(item.name)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundColor(p.textPrimary)
                            .lineLimit(1)
                        if !item.category.isEmpty {
                            Text(item.category)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(p.textMuted)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(p.surface)
                                .clipShape(Capsule())
                        }
                    }
                    HStack(spacing: 6) {
                        Text(unitLabel)
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundColor(p.textMuted)
                        if let sub = subtotalLabel {
                            Text(sub)
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(subColor)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 0) {
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    adjustItemQuantity(in: cur, participantId: person.id, itemId: item.id, delta: -1)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(item.quantity > 0 ? p.textPrimary : p.textMuted.opacity(0.4))
                        .frame(width: 34, height: 32)
                        .background(p.surfaceElevated)
                        .clipShape(Circle())
                }
                .disabled(item.quantity <= 0)
                .buttonStyle(.plain)

                Text("\(item.quantity)")
                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                    .foregroundColor(p.textPrimary)
                    .frame(minWidth: 34)
                    .multilineTextAlignment(.center)

                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    adjustItemQuantity(in: cur, participantId: person.id, itemId: item.id, delta: 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 32)
                        .background(accentColor)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(p.surfaceElevated.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func bottomSummaryBar(_ cur: CountingSession, mode: CountingMode, palette p: LuminaPalette) -> some View {
        let leftTitle: String = {
            switch mode {
            case .score: return "当前最高（共 \(cur.totalQuantity) 次）"
            case .currency:
                if cur.hasCostTarget {
                    return "总成本 \(LuminaFormat.yuanCompact(cur.totalCostCents, hidden: store.hideAmounts)) · 预回本"
                }
                return "合计（共 \(cur.totalQuantity) 份）"
            case .count: return "累计总计数"
            }
        }()
        let leftVal: String = {
            switch mode {
            case .score:
                if let top = cur.participants.max(by: { $0.totalCents < $1.totalCents }) {
                    return "\(top.name) \(CountingMode.formatScore(top.totalCents, showPlus: true))"
                }
                return "0分"
            case .currency:
                return LuminaFormat.yuan(cur.totalCents, hidden: store.hideAmounts)
            case .count:
                return "\(cur.totalQuantity) 次"
            }
        }()

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(leftTitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(p.textMuted)
                Text(leftVal)
                    .font(.system(size: 19, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer()
            Button {
                HapticManager.confirm(enabled: store.hapticEnabled)
                showSummarySheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: cur.isFinished ? "doc.text.magnifyingglass" : "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(cur.isFinished ? "查看合计" : "结束并合计")
                        .font(.system(size: 14.5, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(accent)
                .clipShape(Capsule())
                .shadow(color: accent.opacity(0.28), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(p.surface.opacity(0.96))
        .overlay(Rectangle().frame(height: 0.6).foregroundColor(p.cardBorder), alignment: .top)
    }

    // MARK: - Independent State Mutators

    private func commitParticipants(in cur: CountingSession, _ list: [CountingParticipant]) {
        var next = cur
        next.participantsJson = CountingSession.encodeParticipants(list)
        store.saveCountingSession(next, silent: true)
    }

    private func addParticipant(in cur: CountingSession, name: String, userId: String? = nil) {
        var list = cur.participants
        let clean = name.trimmingCharacters(in: .whitespaces)
        let finalName = clean.isEmpty ? "成员\(list.count + 1)" : clean
        list.append(CountingParticipant(id: LuminaFormat.genId("cp"), name: finalName, userId: userId, updatedAt: Date.nowMs, items: []))
        commitParticipants(in: cur, list)
    }

    private func renameParticipant(in cur: CountingSession, participantId: String, newName: String) {
        var list = cur.participants
        guard let idx = list.firstIndex(where: { $0.id == participantId }) else { return }
        let clean = newName.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        list[idx].name = clean
        list[idx].updatedAt = Date.nowMs
        commitParticipants(in: cur, list)
    }

    private func deleteParticipant(in cur: CountingSession, participantId: String) {
        var list = cur.participants
        list.removeAll { $0.id == participantId }
        commitParticipants(in: cur, list)
    }

    private func quickAddPreset(in cur: CountingSession, participantId: String, preset: CountingPreset) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }) else { return }
        if let iIdx = list[pIdx].items.firstIndex(where: { $0.name == preset.name && $0.unitPriceCents == preset.unitPriceCents }) {
            list[pIdx].items[iIdx].quantity += 1
        } else {
            list[pIdx].items.append(
                CountingItem(
                    id: LuminaFormat.genId("ci"),
                    name: preset.name,
                    unitPriceCents: preset.unitPriceCents,
                    quantity: 1,
                    category: preset.category
                )
            )
        }
        list[pIdx].updatedAt = Date.nowMs
        commitParticipants(in: cur, list)
    }

    private func adjustItemQuantity(in cur: CountingSession, participantId: String, itemId: String, delta: Int) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }),
              let iIdx = list[pIdx].items.firstIndex(where: { $0.id == itemId }) else { return }
        list[pIdx].items[iIdx].quantity = max(0, list[pIdx].items[iIdx].quantity + delta)
        list[pIdx].updatedAt = Date.nowMs
        commitParticipants(in: cur, list)
    }

    private func saveItem(
        in cur: CountingSession,
        participantId: String,
        editingItemId: String?,
        name: String,
        unitPriceCents: Int64,
        quantity: Int,
        category: String
    ) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }) else { return }
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        guard !cleanName.isEmpty else { return }
        let finalUnit = cur.modeEnum == .count ? 0 : (cur.modeEnum == .currency ? max(0, unitPriceCents) : unitPriceCents)

        if let eid = editingItemId, let iIdx = list[pIdx].items.firstIndex(where: { $0.id == eid }) {
            list[pIdx].items[iIdx].name = cleanName
            list[pIdx].items[iIdx].unitPriceCents = finalUnit
            list[pIdx].items[iIdx].quantity = max(0, quantity)
            list[pIdx].items[iIdx].category = category.trimmingCharacters(in: .whitespaces)
        } else {
            list[pIdx].items.append(
                CountingItem(
                    id: LuminaFormat.genId("ci"),
                    name: cleanName,
                    unitPriceCents: finalUnit,
                    quantity: max(0, quantity),
                    category: category.trimmingCharacters(in: .whitespaces)
                )
            )
        }
        list[pIdx].updatedAt = Date.nowMs
        commitParticipants(in: cur, list)
    }

    private func removeItem(in cur: CountingSession, participantId: String, itemId: String) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }) else { return }
        list[pIdx].items.removeAll { $0.id == itemId }
        list[pIdx].updatedAt = Date.nowMs
        commitParticipants(in: cur, list)
    }
}

// MARK: - 新建 / 编辑计数场次 Sheet（直接内置云端自定义模板选择与编辑）

private struct DraftCountingMember: Identifiable {
    let id = UUID()
    var name: String
    var userId: String? = nil
}

private struct CountingSessionEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let editing: CountingSession?
    let onSaved: (String) -> Void

    @State private var title: String = ""
    @State private var date: Date = Date()
    @State private var mode: CountingMode = .score
    @State private var costPerPersonText: String = ""
    @State private var note: String = ""
    @State private var peopleCount: Int = 3
    @State private var draftMembers: [DraftCountingMember] = []
    @State private var selectedTemplateId: String? = nil
    @State private var preloadItemsAtZero: Bool = false
    @State private var templateEditorBox: EditorBox<CountingTemplate>? = nil

    private let accent = Color(hex: "#6D9C3B")

    private var templates: [CountingTemplate] {
        store.snapshot.countingTemplates
    }

    private var selectedTemplate: CountingTemplate? {
        guard let tid = selectedTemplateId else { return nil }
        return templates.first(where: { $0.id == tid })
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("场次信息") {
                    TextField("场次名称（如：斗地主 / XX自助餐 / 羽毛球）", text: $title)
                    Picker("计数模式", selection: $mode) {
                        ForEach(CountingMode.allCases) { m in
                            Text(m.shortLabel).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    if mode == .currency {
                        HStack {
                            Text("每人成本（元）")
                                .foregroundColor(p.textSecondary)
                            Spacer()
                            TextField("选填，如自助餐 128", text: $costPerPersonText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("备注（选填）", text: $note)
                }

                if editing == nil {
                    Section {
                        templateNoneRow(palette: p)
                        ForEach(templates) { tpl in
                            templateOptionRow(tpl, palette: p)
                        }
                        if selectedTemplate != nil {
                            Toggle("将模板全部项目预填入每人列表（计数从 0 开始）", isOn: $preloadItemsAtZero)
                                .tint(accent)
                        }
                    } header: {
                        HStack {
                            Text("云端模板（可自定义并跨端同步）")
                            Spacer()
                            Button("+ 新建自由模板") {
                                HapticManager.keyTap(enabled: store.hapticEnabled)
                                templateEditorBox = EditorBox(item: nil)
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(accent)
                        }
                    } footer: {
                        HStack {
                            Text("点模板右侧「编辑」可自定义类别、成本、权重与菜品价格，修改自动同步云端。")
                            Spacer()
                            Button("恢复内置") {
                                store.resetBuiltInCountingTemplates()
                            }
                            .font(.system(size: 11.5))
                        }
                    }

                    Section {
                        if !store.friendsState.friends.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("从好友拉取（好友之间实时同步计数，各自页面优先置顶自己）")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(p.textMuted)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(store.friendsState.friends) { fr in
                                            let picked = draftMembers.contains(where: { $0.userId == fr.userId })
                                            Button {
                                                HapticManager.keyTap(enabled: store.hapticEnabled)
                                                toggleFriendInDraft(fr)
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Image(systemName: picked ? "checkmark.circle.fill" : "person.badge.plus")
                                                        .font(.system(size: 11.5, weight: .semibold))
                                                    Text(fr.displayName.isEmpty ? fr.username : fr.displayName)
                                                        .font(.system(size: 12, weight: .semibold))
                                                }
                                                .foregroundColor(picked ? .white : Color(hex: "#5A8BE8"))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(picked ? Color(hex: "#5A8BE8") : Color(hex: "#E7F1FF"))
                                                .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }

                        Stepper("参与人数：\(peopleCount) 人", value: $peopleCount, in: 1...20)
                            .onChange(of: peopleCount) { newCount in
                                syncDraftMembers(to: newCount)
                            }
                        ForEach(0..<draftMembers.count, id: \.self) { idx in
                            let m = draftMembers[idx]
                            HStack {
                                Text(m.userId == store.currentUser?.id ? "我" : (m.userId != nil ? "好友" : "成员 \(idx + 1)"))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(m.userId != nil ? Color(hex: "#5A8BE8") : p.textMuted)
                                    .frame(width: 56, alignment: .leading)
                                TextField("输入昵称", text: Binding(
                                    get: { idx < draftMembers.count ? draftMembers[idx].name : "" },
                                    set: { if idx < draftMembers.count { draftMembers[idx].name = $0 } }
                                ))
                            }
                        }
                    } header: {
                        Text("参与人数与好友（每人独立计数）")
                    }
                }
            }
            .navigationTitle(editing == nil ? "新建计数场次" : "编辑场次信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { save() }.fontWeight(.bold)
                }
            }
            .sheet(item: $templateEditorBox) { box in
                CountingTemplateEditorSheet(editing: box.item) { savedId in
                    if let sid = savedId, let hit = store.snapshot.countingTemplates.first(where: { $0.id == sid }) {
                        selectTemplate(hit)
                    }
                }
            }
            .task {
                await store.refreshFriends()
            }
            .onAppear {
                if let ed = editing {
                    title = ed.title
                    date = LuminaFormat.date(fromYmd: ed.sessionDate)
                    mode = ed.modeEnum
                    costPerPersonText = ed.costPerPersonCents > 0 ? CountingMode.formatSignedInput(ed.costPerPersonCents) : ""
                    note = ed.note
                } else if draftMembers.isEmpty {
                    let myName = store.currentUser?.displayName.trimmingCharacters(in: .whitespaces)
                    let firstName = (myName?.isEmpty == false ? myName! : "我")
                    draftMembers = [
                        DraftCountingMember(name: firstName, userId: store.currentUser?.id),
                        DraftCountingMember(name: "成员2"),
                        DraftCountingMember(name: "成员3")
                    ]
                    peopleCount = draftMembers.count
                }
            }
        }
    }

    private func templateNoneRow(palette p: LuminaPalette) -> some View {
        let sel = selectedTemplateId == nil
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            selectedTemplateId = nil
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("空白场次（不使用模板）")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                    Text("进入后自由添加任意项目")
                        .font(.system(size: 12))
                        .foregroundColor(p.textMuted)
                }
                Spacer()
                Image(systemName: sel ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(sel ? accent : p.textMuted.opacity(0.4))
            }
        }
        .buttonStyle(.plain)
    }

    private func templateOptionRow(_ tpl: CountingTemplate, palette p: LuminaPalette) -> some View {
        let sel = selectedTemplateId == tpl.id
        let cats = tpl.categories
        let preview = tpl.items.prefix(4).map { it -> String in
            switch tpl.modeEnum {
            case .score: return "\(it.name)\(CountingMode.formatScore(it.unitPriceCents, showPlus: true))"
            case .currency: return it.unitPriceCents != 0 ? "\(it.name)\(LuminaFormat.yuanCompact(it.unitPriceCents))" : it.name
            case .count: return it.name
            }
        }.joined(separator: " · ")

        return HStack(spacing: 8) {
            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                selectTemplate(tpl)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: sel ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(sel ? accent : p.textMuted.opacity(0.4))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(tpl.name)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundColor(p.textPrimary)
                            Text(tpl.modeEnum.shortLabel)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color(hex: "#ECF6E1"))
                                .clipShape(Capsule())
                            if !cats.isEmpty {
                                Text("\(cats.count)类")
                                    .font(.system(size: 10))
                                    .foregroundColor(p.textMuted)
                            }
                        }
                        Text(preview.isEmpty ? "\(tpl.defaultPeople)人 · 暂无预置项" : preview)
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundColor(p.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button("编辑") {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                templateEditorBox = EditorBox(item: tpl)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(p.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(p.primarySoft)
            .clipShape(Capsule())
            .buttonStyle(.plain)
        }
    }

    private func selectTemplate(_ tpl: CountingTemplate) {
        selectedTemplateId = tpl.id
        mode = tpl.modeEnum
        costPerPersonText = tpl.costPerPersonCents > 0 ? CountingMode.formatSignedInput(tpl.costPerPersonCents) : ""
        if title.trimmingCharacters(in: .whitespaces).isEmpty || templates.contains(where: { $0.name == title }) {
            title = tpl.name
        }
        peopleCount = max(1, min(20, tpl.defaultPeople))
        syncDraftMembers(to: peopleCount)
    }

    private func toggleFriendInDraft(_ friend: FriendInfo) {
        if let idx = draftMembers.firstIndex(where: { $0.userId == friend.userId }) {
            draftMembers.remove(at: idx)
            peopleCount = max(1, draftMembers.count)
            syncDraftMembers(to: peopleCount)
            return
        }
        let friendName = friend.displayName.trimmingCharacters(in: .whitespaces).isEmpty ? friend.username : friend.displayName
        // Replace an unlinked placeholder slot ("成员X") if available, otherwise append
        if let emptyIdx = draftMembers.firstIndex(where: { $0.userId == nil && ($0.name.hasPrefix("成员") || $0.name.hasPrefix("玩家") || $0.name.isEmpty) }) {
            draftMembers[emptyIdx] = DraftCountingMember(name: friendName, userId: friend.userId)
        } else if draftMembers.count < 20 {
            draftMembers.append(DraftCountingMember(name: friendName, userId: friend.userId))
            peopleCount = draftMembers.count
        }
    }

    private func syncDraftMembers(to count: Int) {
        if draftMembers.count < count {
            for i in draftMembers.count..<count {
                if i == 0 {
                    let myName = store.currentUser?.displayName.trimmingCharacters(in: .whitespaces)
                    draftMembers.append(DraftCountingMember(name: (myName?.isEmpty == false ? myName! : "我"), userId: store.currentUser?.id))
                } else {
                    draftMembers.append(DraftCountingMember(name: "成员\(i + 1)"))
                }
            }
        } else if draftMembers.count > count {
            draftMembers = Array(draftMembers.prefix(count))
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        let finalTitle = cleanTitle.isEmpty ? (selectedTemplate?.name ?? "轻松计数") : cleanTitle
        let ymd = LuminaFormat.ymd(from: date)
        let parsedCostCents: Int64 = mode == .currency
            ? max(0, Int64(((Double(costPerPersonText.trimmingCharacters(in: .whitespaces)) ?? 0) * 100.0).rounded()))
            : 0

        if var existing = editing {
            existing.title = finalTitle
            existing.sessionDate = ymd
            existing.mode = mode.rawValue
            existing.costPerPersonCents = parsedCostCents
            existing.note = note
            store.saveCountingSession(existing)
            onSaved(existing.id)
            dismiss()
            return
        }

        let newId = LuminaFormat.genId("cnt")
        let presets = selectedTemplate?.items ?? []
        let now = Date.nowMs
        let participants = draftMembers.enumerated().map { idx, m in
            let clean = m.name.trimmingCharacters(in: .whitespaces)
            let fallback = idx == 0 ? "我" : "成员\(idx + 1)"
            let initialItems: [CountingItem] = preloadItemsAtZero ? presets.map { pr in
                CountingItem(
                    id: LuminaFormat.genId("ci"),
                    name: pr.name,
                    unitPriceCents: mode == .count ? 0 : pr.unitPriceCents,
                    quantity: 0,
                    category: pr.category
                )
            } : []
            return CountingParticipant(
                id: LuminaFormat.genId("cp"),
                name: clean.isEmpty ? fallback : clean,
                userId: m.userId,
                updatedAt: now,
                items: initialItems
            )
        }

        let row = CountingSession(
            id: newId,
            userId: store.currentUser?.id ?? "",
            title: finalTitle,
            sessionDate: ymd,
            mode: mode.rawValue,
            costPerPersonCents: parsedCostCents,
            status: "ACTIVE",
            participantsJson: CountingSession.encodeParticipants(participants),
            presetsJson: CountingSession.encodePresets(presets),
            note: note
        )
        store.saveCountingSession(row)
        onSaved(newId)
        dismiss()
    }
}

// MARK: - 高度自由自定义模板编辑器（支持自定义类别、正负权重/价格、云端多端同步）

private struct CountingTemplateEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let editing: CountingTemplate?
    let onSaved: (String?) -> Void

    @State private var name: String = ""
    @State private var mode: CountingMode = .score
    @State private var defaultPeople: Int = 3
    @State private var costPerPersonText: String = ""
    @State private var categories: [String] = []
    @State private var newCategoryText: String = ""
    @State private var items: [CountingPreset] = []

    @State private var draftItemName: String = ""
    @State private var draftItemCategory: String = ""
    @State private var draftItemValueText: String = ""
    @State private var draftItemIsNegative: Bool = false
    @State private var draftItemColorHex: String = "#6D9C3B"
    @State private var editingItemId: String? = nil
    @State private var showDeleteConfirm = false

    private let accent = Color(hex: "#6D9C3B")
    private let colorChoices = ["#6D9C3B", "#DC6E94", "#5A8BE8", "#D49046", "#7D6EE7", "#2F9EB2", "#D97559", "#64748B"]

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("模板基础信息（保存后自动云端同步）") {
                    TextField("模板名称（如：斗地主 / XX火锅店 / 羽毛球）", text: $name)
                    Picker("计数模式", selection: $mode) {
                        ForEach(CountingMode.allCases) { m in
                            Text(m.shortLabel).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    Stepper("默认人数：\(defaultPeople) 人", value: $defaultPeople, in: 1...20)
                    if mode == .currency {
                        HStack {
                            Text("每人成本（元）")
                            Spacer()
                            TextField("选填，如自助餐 128", text: $costPerPersonText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }

                Section("自定义模板类别（如：菜品 / 饮品 / 地主 / 农民）") {
                    HStack(spacing: 8) {
                        TextField("输入新类别名称", text: $newCategoryText)
                        Button("添加") {
                            let clean = newCategoryText.trimmingCharacters(in: .whitespaces)
                            guard !clean.isEmpty else { return }
                            if !categories.contains(clean) {
                                categories.append(clean)
                            }
                            draftItemCategory = clean
                            newCategoryText = ""
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(accent)
                        .disabled(newCategoryText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if !categories.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(categories, id: \.self) { cat in
                                    HStack(spacing: 4) {
                                        Text(cat)
                                            .font(.system(size: 12, weight: .semibold))
                                        Button {
                                            categories.removeAll { $0 == cat }
                                            if draftItemCategory == cat { draftItemCategory = "" }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 11))
                                                .foregroundColor(p.textMuted)
                                        }.buttonStyle(.plain)
                                    }
                                    .foregroundColor(draftItemCategory == cat ? .white : p.textPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(draftItemCategory == cat ? accent : p.surfaceElevated)
                                    .clipShape(Capsule())
                                    .onTapGesture {
                                        draftItemCategory = (draftItemCategory == cat) ? "" : cat
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section(editingItemId == nil ? "添加模板项目（计数从 0 开始）" : "编辑当前项目") {
                    TextField(mode == .score ? "项目名（如：地主胜 / 炸弹）" : "项目名（如：肥牛卷 / 可乐）", text: $draftItemName)

                    if !categories.isEmpty {
                        Picker("所属类别", selection: $draftItemCategory) {
                            Text("未分类").tag("")
                            ForEach(categories, id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                    }

                    if mode == .score {
                        HStack(spacing: 10) {
                            Picker("", selection: $draftItemIsNegative) {
                                Text("加分 (+)").tag(false)
                                Text("扣分 (−)").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                            TextField("权重分值（如 6 或 3）", text: $draftItemValueText)
                                .keyboardType(.decimalPad)
                        }
                    } else if mode == .currency {
                        TextField("单价（元，如 38 或 12.5）", text: $draftItemValueText)
                            .keyboardType(.decimalPad)
                    }

                    HStack(spacing: 10) {
                        ForEach(colorChoices, id: \.self) { hex in
                            Button {
                                draftItemColorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.white, lineWidth: draftItemColorHex == hex ? 2.5 : 0))
                                    .overlay(Circle().stroke(Color(hex: hex), lineWidth: draftItemColorHex == hex ? 1.5 : 0).padding(-2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)

                    HStack {
                        Button {
                            commitDraftItem()
                        } label: {
                            Label(editingItemId == nil ? "添加到模板" : "更新该项目", systemImage: "plus.circle.fill")
                                .foregroundColor(accent)
                                .fontWeight(.semibold)
                        }
                        .disabled(draftItemName.trimmingCharacters(in: .whitespaces).isEmpty)

                        if editingItemId != nil {
                            Spacer()
                            Button("取消编辑") {
                                resetDraftItem()
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    }
                }

                Section("模板内已有项目（\(items.count)）") {
                    if items.isEmpty {
                        Text("暂未添加项目，可在上方自由添加").foregroundColor(p.textMuted)
                    } else {
                        ForEach(items) { it in
                            HStack(spacing: 8) {
                                Circle().fill(Color(hex: it.colorHex)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(it.name).font(.system(size: 14, weight: .semibold))
                                    if !it.category.isEmpty {
                                        Text(it.category).font(.caption2).foregroundColor(p.textMuted)
                                    }
                                }
                                Spacer()
                                Text(formatItemValue(it))
                                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                    .foregroundColor(mode == .score && it.unitPriceCents < 0 ? p.expense : p.textSecondary)
                                Button {
                                    loadIntoDraft(it)
                                } label: {
                                    Image(systemName: "pencil").font(.caption).foregroundColor(p.primary)
                                }.buttonStyle(.plain)
                                Button {
                                    items.removeAll { $0.id == it.id }
                                    if editingItemId == it.id { resetDraftItem() }
                                } label: {
                                    Image(systemName: "minus.circle.fill").foregroundColor(p.expense)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }

                if editing != nil {
                    Section {
                        Button("删除该模板", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "新建自由模板" : "编辑模板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存到云端") { saveTemplate() }
                        .fontWeight(.bold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let ed = editing {
                    name = ed.name
                    mode = ed.modeEnum
                    defaultPeople = ed.defaultPeople
                    costPerPersonText = ed.costPerPersonCents > 0 ? CountingMode.formatSignedInput(ed.costPerPersonCents) : ""
                    items = ed.items
                    categories = ed.categories
                }
            }
            .alert("确认删除模板「\(name)」？", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认删除", role: .destructive) {
                    if let ed = editing {
                        store.deleteCountingTemplate(ed.id)
                    }
                    onSaved(nil)
                    dismiss()
                }
            } message: {
                Text("删除操作将同步到云端，内置模板可随时点「恢复内置」找回。")
            }
        }
    }

    private func formatItemValue(_ it: CountingPreset) -> String {
        switch mode {
        case .score: return CountingMode.formatScore(it.unitPriceCents, showPlus: true)
        case .currency: return it.unitPriceCents != 0 ? LuminaFormat.yuan(it.unitPriceCents) : "¥0"
        case .count: return "纯计数"
        }
    }

    private func commitDraftItem() {
        let clean = draftItemName.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        let rawVal = abs(Double(draftItemValueText.trimmingCharacters(in: .whitespaces)) ?? 0)
        var scaled = Int64((rawVal * 100.0).rounded())
        if mode == .count {
            scaled = 0
        } else if mode == .score && draftItemIsNegative {
            scaled = -scaled
        }
        let cat = draftItemCategory.trimmingCharacters(in: .whitespaces)
        if !cat.isEmpty && !categories.contains(cat) {
            categories.append(cat)
        }

        if let eid = editingItemId, let idx = items.firstIndex(where: { $0.id == eid }) {
            items[idx] = CountingPreset(id: eid, name: clean, unitPriceCents: scaled, colorHex: draftItemColorHex, category: cat)
        } else {
            items.append(CountingPreset(id: LuminaFormat.genId("pr"), name: clean, unitPriceCents: scaled, colorHex: draftItemColorHex, category: cat))
        }
        resetDraftItem()
    }

    private func loadIntoDraft(_ it: CountingPreset) {
        editingItemId = it.id
        draftItemName = it.name
        draftItemCategory = it.category
        draftItemColorHex = it.colorHex
        draftItemIsNegative = it.unitPriceCents < 0
        draftItemValueText = CountingMode.formatSignedInput(abs(it.unitPriceCents))
    }

    private func resetDraftItem() {
        editingItemId = nil
        draftItemName = ""
        draftItemValueText = ""
        draftItemIsNegative = false
    }

    private func saveTemplate() {
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        guard !cleanName.isEmpty else { return }
        let targetId = editing?.id ?? LuminaFormat.genId("ctpl")
        let parsedCost: Int64 = mode == .currency
            ? max(0, Int64(((Double(costPerPersonText.trimmingCharacters(in: .whitespaces)) ?? 0) * 100.0).rounded()))
            : 0
        let row = CountingTemplate(
            id: targetId,
            userId: store.currentUser?.id ?? "",
            name: cleanName,
            mode: mode.rawValue,
            defaultPeople: defaultPeople,
            costPerPersonCents: parsedCost,
            itemsJson: CountingSession.encodePresets(items),
            sortOrder: editing?.sortOrder ?? (store.snapshot.countingTemplates.count + 1)
        )
        store.saveCountingTemplate(row)
        onSaved(targetId)
        dismiss()
    }
}

// MARK: - 添加 / 重命名成员 Sheet

private struct ParticipantNameSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: CountingParticipant?
    let existingFriendUserIds: Set<String>
    let onConfirm: (String, String?) -> Void

    @State private var name: String = ""

    private var availableFriends: [FriendInfo] {
        store.friendsState.friends.filter { !existingFriendUserIds.contains($0.userId) }
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil && !availableFriends.isEmpty {
                    Section("从好友拉取（自动共享同步计数）") {
                        ForEach(availableFriends) { fr in
                            Button {
                                HapticManager.keyTap(enabled: store.hapticEnabled)
                                let disp = fr.displayName.trimmingCharacters(in: .whitespaces).isEmpty ? fr.username : fr.displayName
                                onConfirm(disp, fr.userId)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "person.badge.plus")
                                        .foregroundColor(Color(hex: "#5A8BE8"))
                                    Text(fr.displayName.isEmpty ? fr.username : fr.displayName)
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text("拉入同步")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color(hex: "#5A8BE8"))
                                }
                            }
                        }
                    }
                }
                Section(editing == nil ? "手动添加本地成员" : "修改成员昵称") {
                    TextField("请输入昵称（如：小明 / 玩家1）", text: $name)
                }
            }
            .navigationTitle(editing == nil ? "添加成员" : "编辑成员")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确定") {
                        onConfirm(name, editing?.userId)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear { name = editing?.name ?? "" }
            .task { await store.refreshFriends() }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 为个人添加 / 编辑项目 Sheet（支持复用同场项目 + 快捷模板 + 正负权重）

private struct CountingItemEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let mode: CountingMode
    let participantName: String
    let editingItem: CountingItem?
    let tableDishes: [(name: String, unitPriceCents: Int64)]
    let presets: [CountingPreset]
    let categories: [String]
    let onSave: (String, Int64, Int, String) -> Void
    let onDelete: (() -> Void)?

    @State private var name: String = ""
    @State private var category: String = ""
    @State private var unitPriceText: String = ""
    @State private var isNegative: Bool = false
    @State private var quantity: Int = 1
    @State private var showDeleteConfirm = false

    private let accent = Color(hex: "#6D9C3B")

    private var parsedUnitCents: Int64 {
        if mode == .count { return 0 }
        let trimmed = unitPriceText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        let rawVal = abs(Double(trimmed) ?? 0)
        let scaled = Int64((rawVal * 100.0).rounded())
        return (mode == .score && isNegative) ? -scaled : scaled
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                if editingItem == nil && !tableDishes.isEmpty {
                    Section("一键复用同场已有项目（每人数据独立）") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(tableDishes.enumerated()), id: \.offset) { _, dish in
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        name = dish.name
                                        isNegative = dish.unitPriceCents < 0
                                        unitPriceText = CountingMode.formatSignedInput(abs(dish.unitPriceCents))
                                    } label: {
                                        let suffix: String = {
                                            switch mode {
                                            case .score: return " \(CountingMode.formatScore(dish.unitPriceCents, showPlus: true))"
                                            case .currency: return dish.unitPriceCents != 0 ? " \(LuminaFormat.yuanCompact(dish.unitPriceCents))" : ""
                                            case .count: return ""
                                            }
                                        }()
                                        Text("\(dish.name)\(suffix)")
                                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                                            .foregroundColor(accent)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .background(Color(hex: "#ECF6E1"))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                if editingItem == nil && !presets.isEmpty {
                    Section("从本场模板选择") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets) { pr in
                                    let c = Color(hex: pr.colorHex)
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        name = pr.name
                                        category = pr.category
                                        isNegative = pr.unitPriceCents < 0
                                        unitPriceText = CountingMode.formatSignedInput(abs(pr.unitPriceCents))
                                    } label: {
                                        let suffix: String = {
                                            switch mode {
                                            case .score: return " \(CountingMode.formatScore(pr.unitPriceCents, showPlus: true))"
                                            case .currency: return pr.unitPriceCents != 0 ? " \(LuminaFormat.yuanCompact(pr.unitPriceCents))" : ""
                                            case .count: return ""
                                            }
                                        }()
                                        Text("\(pr.name)\(suffix)")
                                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                                            .foregroundColor(c)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .background(c.opacity(0.12))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("项目信息（\(participantName)）") {
                    TextField("名称（如：地主胜 / 肥牛卷 / 投篮）", text: $name)
                    TextField("类别（选填，如：菜品 / 地主）", text: $category)
                    if mode == .score {
                        HStack(spacing: 10) {
                            Picker("", selection: $isNegative) {
                                Text("加分 (+)").tag(false)
                                Text("扣分 (−)").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                            TextField("单次权重分值", text: $unitPriceText)
                                .keyboardType(.decimalPad)
                        }
                    } else if mode == .currency {
                        TextField("单价（元，0 为免费）", text: $unitPriceText)
                            .keyboardType(.decimalPad)
                    }
                    Stepper("数量：\(quantity) \(mode == .currency ? "份" : "次")", value: $quantity, in: 0...999)
                    if mode != .count {
                        HStack {
                            Text("当前小计").foregroundColor(p.textMuted)
                            Spacer()
                            let sub = parsedUnitCents * Int64(quantity)
                            Text(mode == .score ? CountingMode.formatScore(sub, showPlus: true) : LuminaFormat.yuan(sub))
                                .font(.system(size: 16, weight: .bold).monospacedDigit())
                                .foregroundColor(mode == .score && sub < 0 ? p.expense : accent)
                        }
                    }
                }

                if editingItem != nil, onDelete != nil {
                    Section {
                        Button("删除该项目", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(editingItem == nil ? "添加项目" : "编辑项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let clean = name.trimmingCharacters(in: .whitespaces)
                        guard !clean.isEmpty else { return }
                        onSave(clean, parsedUnitCents, quantity, category)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let ed = editingItem {
                    name = ed.name
                    category = ed.category
                    isNegative = ed.unitPriceCents < 0
                    unitPriceText = CountingMode.formatSignedInput(abs(ed.unitPriceCents))
                    quantity = ed.quantity
                }
            }
            .alert("确认删除这条项目？", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认删除", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            }
        }
    }
}

// MARK: - 本场快捷项目调整 Sheet（支持从云端模板套用或自定义）

private struct CountingPresetsManagerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let mode: CountingMode
    let initialPresets: [CountingPreset]
    let onSave: ([CountingPreset]) -> Void

    @State private var presets: [CountingPreset] = []
    @State private var newName: String = ""
    @State private var newCategory: String = ""
    @State private var newPriceText: String = ""
    @State private var newIsNegative: Bool = false
    @State private var newColorHex: String = "#DC6E94"

    private let colorChoices = ["#DC6E94", "#D49046", "#5A8BE8", "#7D6EE7", "#6D9C3B", "#2F9EB2", "#D97559"]

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("一键套用我的云端模板") {
                    ForEach(store.snapshot.countingTemplates) { tpl in
                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            presets = tpl.items
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tpl.name).font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                                    Text("\(tpl.modeEnum.shortLabel) · \(tpl.items.count) 项").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Text("套用").font(.system(size: 12.5, weight: .bold)).foregroundColor(Color(hex: "#6D9C3B"))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("新增本场快捷按钮") {
                    TextField("名称", text: $newName)
                    TextField("类别（选填）", text: $newCategory)
                    if mode == .score {
                        HStack(spacing: 10) {
                            Picker("", selection: $newIsNegative) {
                                Text("加分 (+)").tag(false)
                                Text("扣分 (−)").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                            TextField("权重分值", text: $newPriceText)
                                .keyboardType(.decimalPad)
                        }
                    } else if mode == .currency {
                        TextField("单价（元）", text: $newPriceText)
                            .keyboardType(.decimalPad)
                    }
                    HStack(spacing: 10) {
                        ForEach(colorChoices, id: \.self) { hex in
                            Button { newColorHex = hex } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 24, height: 24)
                                    .overlay(Circle().stroke(Color.white, lineWidth: newColorHex == hex ? 2.5 : 0))
                                    .overlay(Circle().stroke(Color(hex: hex), lineWidth: newColorHex == hex ? 1.5 : 0).padding(-2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    Button {
                        let clean = newName.trimmingCharacters(in: .whitespaces)
                        guard !clean.isEmpty else { return }
                        let rawVal = abs(Double(newPriceText) ?? 0)
                        var scaled = Int64((rawVal * 100.0).rounded())
                        if mode == .count { scaled = 0 }
                        else if mode == .score && newIsNegative { scaled = -scaled }
                        presets.append(CountingPreset(id: LuminaFormat.genId("pr"), name: clean, unitPriceCents: scaled, colorHex: newColorHex, category: newCategory.trimmingCharacters(in: .whitespaces)))
                        newName = ""
                        newPriceText = ""
                        newIsNegative = false
                    } label: {
                        Label("添加到本场快捷栏", systemImage: "plus.circle.fill")
                            .foregroundColor(Color(hex: "#6D9C3B"))
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section("当前快捷按钮（\(presets.count)）") {
                    if presets.isEmpty {
                        Text("暂无快捷按钮").foregroundColor(p.textMuted)
                    } else {
                        ForEach(presets) { pr in
                            HStack {
                                Circle().fill(Color(hex: pr.colorHex)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(pr.name).font(.system(size: 14.5, weight: .semibold))
                                    if !pr.category.isEmpty {
                                        Text(pr.category).font(.caption2).foregroundColor(p.textMuted)
                                    }
                                }
                                Spacer()
                                Text(mode == .score ? CountingMode.formatScore(pr.unitPriceCents, showPlus: true) : (mode == .currency ? LuminaFormat.yuan(pr.unitPriceCents) : "纯计数"))
                                    .font(.system(size: 13).monospacedDigit())
                                    .foregroundColor(p.textSecondary)
                                Button {
                                    presets.removeAll { $0.id == pr.id }
                                } label: {
                                    Image(systemName: "minus.circle.fill").foregroundColor(p.expense)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle("本场快捷项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        onSave(presets)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear { presets = initialPresets }
        }
    }
}

// MARK: - 结束并合计汇总 Sheet（计分自动排名 / 计费总计与人均 / 纯计数统计）

private struct CountingSummarySheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CountingSession
    let onToggleFinished: (Bool) -> Void

    private let accent = Color(hex: "#6D9C3B")
    private let accentSoft = Color(hex: "#ECF6E1")

    private var mode: CountingMode { session.modeEnum }

    private var rankedParticipants: [CountingParticipant] {
        if mode == .score {
            return session.participants.sorted { ($0.totalCents, $0.totalQuantity) > ($1.totalCents, $1.totalQuantity) }
        }
        return session.participants
    }

    private var mergedItems: [(name: String, unitPriceCents: Int64, totalQty: Int, totalCents: Int64)] {
        var order: [String] = []
        var map: [String: (name: String, unitPriceCents: Int64, totalQty: Int, totalCents: Int64)] = [:]
        for person in session.participants {
            for item in person.items where item.quantity > 0 {
                let key = "\(item.name)|\(item.unitPriceCents)"
                if var existing = map[key] {
                    existing.totalQty += item.quantity
                    existing.totalCents += item.subtotalCents
                    map[key] = existing
                } else {
                    order.append(key)
                    map[key] = (item.name, item.unitPriceCents, item.quantity, item.subtotalCents)
                }
            }
        }
        return order.compactMap { map[$0] }
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        grandTotalCard(palette: p)
                        perPersonBreakdownCard(palette: p)
                        if !mergedItems.isEmpty {
                            mergedItemsSummaryCard(palette: p)
                        }
                        actionFooter(palette: p)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("计数合计清单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    private func grandTotalCard(palette p: LuminaPalette) -> some View {
        let heroText: String = {
            switch mode {
            case .score:
                if let winner = rankedParticipants.first {
                    return "\(winner.name) \(CountingMode.formatScore(winner.totalCents, showPlus: true))"
                }
                return "0分"
            case .currency:
                return LuminaFormat.yuan(session.totalCents, hidden: store.hideAmounts)
            case .count:
                return "\(session.totalQuantity) 次"
            }
        }()

        return LuminaCard(cornerRadius: 22, padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(session.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Text(mode.shortLabel)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(accentSoft)
                        .clipShape(Capsule())
                    Spacer()
                    Text(session.sessionDate.replacingOccurrences(of: "-", with: "."))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(p.textMuted)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(heroText)
                        .font(.system(size: mode == .score ? 26 : 30, weight: .bold).monospacedDigit())
                        .foregroundColor(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(session.totalPeople) 人 · 共 \(session.totalQuantity) 次")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundColor(p.textSecondary)
                        if mode == .currency && session.hasCostTarget {
                            let diff = session.totalCents - session.totalCostCents
                            Text("总成本 \(LuminaFormat.yuanCompact(session.totalCostCents, hidden: store.hideAmounts)) · \(diff >= 0 ? "已回本 +\(LuminaFormat.yuanCompact(diff, hidden: store.hideAmounts))" : "还差 \(LuminaFormat.yuanCompact(-diff, hidden: store.hideAmounts))")")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(diff >= 0 ? Color(hex: "#16A37A") : Color(hex: "#D49046"))
                        } else if mode == .currency && session.totalPeople > 1 && session.totalCents > 0 {
                            Text("AA 人均 \(LuminaFormat.yuan(session.averagePerPersonCents, hidden: store.hideAmounts))")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(accent)
                        } else if mode == .score {
                            Text("第 1 名领先")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(accent)
                        }
                    }
                }
            }
        }
    }

    private func perPersonBreakdownCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(mode == .score ? "排名与个人得分明细" : "分人独立明细")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(p.textPrimary)

                ForEach(Array(rankedParticipants.enumerated()), id: \.element.id) { idx, person in
                    let rankLabel: String = {
                        if mode != .score { return "" }
                        switch idx {
                        case 0: return "第1名"
                        case 1: return "第2名"
                        case 2: return "第3名"
                        default: return "第\(idx + 1)名"
                        }
                    }()
                    let totalDisplay: String = {
                        switch mode {
                        case .score: return CountingMode.formatScore(person.totalCents, showPlus: true)
                        case .currency: return LuminaFormat.yuan(person.totalCents, hidden: store.hideAmounts)
                        case .count: return "\(person.totalQuantity) 次"
                        }
                    }()
                    let totalColor: Color = {
                        if mode == .score {
                            if person.totalCents > 0 { return Color(hex: "#16A37A") }
                            if person.totalCents < 0 { return p.expense }
                            return p.textSecondary
                        }
                        return accent
                    }()

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            if !rankLabel.isEmpty {
                                Text(rankLabel)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(idx == 0 ? .white : accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(idx == 0 ? accent : accentSoft)
                                    .clipShape(Capsule())
                            }
                            Text(person.name)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(p.textPrimary)
                            Text("\(person.totalQuantity) 次")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundColor(p.textMuted)
                            Spacer()
                            Text(totalDisplay)
                                .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                                .foregroundColor(totalColor)
                        }

                        if session.hasCostTarget {
                            let pDiff = person.totalCents - session.costPerPersonCents
                            Text("成本 \(LuminaFormat.yuanCompact(session.costPerPersonCents, hidden: store.hideAmounts)) · 预回本 \(LuminaFormat.yuanCompact(person.totalCents, hidden: store.hideAmounts)) · \(pDiff >= 0 ? "已回本 +\(LuminaFormat.yuanCompact(pDiff, hidden: store.hideAmounts))" : "还差 \(LuminaFormat.yuanCompact(-pDiff, hidden: store.hideAmounts))")")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(pDiff >= 0 ? Color(hex: "#16A37A") : Color(hex: "#D49046"))
                        }

                        let nonZero = person.items.filter { $0.quantity > 0 }
                        if nonZero.isEmpty {
                            Text("暂无计入项目")
                                .font(.system(size: 12))
                                .foregroundColor(p.textMuted)
                        } else {
                            ForEach(nonZero) { item in
                                HStack {
                                    Text("· \(item.name) × \(item.quantity)")
                                        .font(.system(size: 12.5).monospacedDigit())
                                        .foregroundColor(p.textSecondary)
                                    Spacer()
                                    if mode == .score {
                                        Text(CountingMode.formatScore(item.subtotalCents, showPlus: true))
                                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                                            .foregroundColor(item.subtotalCents < 0 ? p.expense : Color(hex: "#16A37A"))
                                    } else if mode == .currency {
                                        Text(item.unitPriceCents != 0 ? LuminaFormat.yuan(item.subtotalCents, hidden: store.hideAmounts) : "¥0")
                                            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                                            .foregroundColor(p.textMuted)
                                    }
                                }
                            }
                        }
                    }
                    if idx < rankedParticipants.count - 1 {
                        Divider().overlay(p.cardBorder)
                    }
                }
            }
        }
    }

    private func mergedItemsSummaryCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("全场项目合并统计")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(p.textPrimary)

                ForEach(Array(mergedItems.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.name)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(p.textPrimary)
                        if mode == .score {
                            Text("(\(CountingMode.formatScore(row.unitPriceCents, showPlus: true)))")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.textMuted)
                        } else if mode == .currency && row.unitPriceCents != 0 {
                            Text("(\(LuminaFormat.yuanCompact(row.unitPriceCents)))")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.textMuted)
                        }
                        Spacer()
                        Text("× \(row.totalQty)")
                            .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textSecondary)
                        if mode == .score {
                            Text(CountingMode.formatScore(row.totalCents, showPlus: true))
                                .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                .foregroundColor(row.totalCents < 0 ? p.expense : Color(hex: "#16A37A"))
                                .frame(minWidth: 64, alignment: .trailing)
                        } else if mode == .currency && row.totalCents != 0 {
                            Text(LuminaFormat.yuan(row.totalCents, hidden: store.hideAmounts))
                                .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                .foregroundColor(accent)
                                .frame(minWidth: 68, alignment: .trailing)
                        }
                    }
                    if idx < mergedItems.count - 1 {
                        Divider().overlay(p.cardBorder)
                    }
                }
            }
        }
    }

    private func actionFooter(palette p: LuminaPalette) -> some View {
        VStack(spacing: 10) {
            if !session.isFinished {
                Button {
                    HapticManager.confirm(enabled: store.hapticEnabled)
                    onToggleFinished(true)
                    dismiss()
                } label: {
                    Text("确认结束本场计数")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(accent)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    onToggleFinished(false)
                    dismiss()
                } label: {
                    Text("重新开启本场继续计数")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(accentSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

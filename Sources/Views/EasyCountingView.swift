import SwiftUI

// MARK: - 轻松计数：场次列表页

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

    private var activeCount: Int {
        sessions.filter { !$0.isFinished }.count
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    overviewBanner(palette: p)

                    if sessions.isEmpty {
                        emptyCard(palette: p)
                    } else {
                        ForEach(sessions) { session in
                            sessionRowCard(session, palette: p)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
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

    private func overviewBanner(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 22, padding: 16) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accentSoft)
                    Image(systemName: "plus.forwardslash.minus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(accent)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text("聚餐 · 自助餐多人独立计数")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Text(sessions.isEmpty ? "记录人数、每人独立加减份数与实时合计" : "共 \(sessions.count) 场记录 · 进行中 \(activeCount) 场")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(p.textMuted)
                }
                Spacer()

                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    editorBox = EditorBox(item: nil)
                } label: {
                    Text("开一场")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(accent)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func emptyCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 26) {
            VStack(spacing: 10) {
                Image(systemName: "fork.knife.circle")
                    .font(.system(size: 36))
                    .foregroundColor(accent.opacity(0.65))
                Text("还没有计数场次")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(p.textPrimary)
                Text("适合回转寿司数盘、烧烤撸串、火锅加菜或多人聚餐，每人独立 +1 / -1 并自动核算费用。")
                    .font(.system(size: 12.5))
                    .foregroundColor(p.textMuted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func sessionRowCard(_ session: CountingSession, palette p: LuminaPalette) -> some View {
        let actions = [
            SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                editorBox = EditorBox(item: session)
            },
            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteSession = session
            }
        ]
        return SwipeActionCard(actions: actions, onTap: {
            pushedSessionId = session.id
        }) {
            LuminaCard(cornerRadius: 20, padding: 15) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(session.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(p.textPrimary)
                            .lineLimit(1)
                        Text(session.isFinished ? "已结束" : "进行中")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(session.isFinished ? p.textMuted : accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(session.isFinished ? p.surfaceElevated : accentSoft)
                            .clipShape(Capsule())
                        Spacer()
                        Text(session.sessionDate.replacingOccurrences(of: "-", with: "."))
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundColor(p.textMuted)
                    }

                    HStack(alignment: .firstTextBaseline) {
                        HStack(spacing: 12) {
                            Label("\(session.totalPeople) 人", systemImage: "person.2")
                            Label("\(session.totalQuantity) 份", systemImage: "tray.full")
                        }
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundColor(p.textSecondary)

                        Spacer()

                        if session.totalCents > 0 {
                            Text(LuminaFormat.yuan(session.totalCents, hidden: store.hideAmounts))
                                .font(.system(size: 18, weight: .bold).monospacedDigit())
                                .foregroundColor(accent)
                        } else {
                            Text("纯计件")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(p.textMuted)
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

// MARK: - 场次内：单页上下按人分组独立计数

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

    var body: some View {
        let p = store.themeStyle.palette
        if let cur = session {
            let participants = cur.participants
            let presets = cur.presets

            LuminaBackdrop {
                ZStack(alignment: .bottom) {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 14) {
                            topTotalsCard(cur, palette: p)
                            quickActionToolbar(cur, presetsCount: presets.count, palette: p)

                            if !presets.isEmpty {
                                presetInfoStrip(presets: presets, palette: p)
                            }

                            if participants.isEmpty {
                                LuminaCard(cornerRadius: 20, padding: 24) {
                                    VStack(spacing: 8) {
                                        Text("还没有用餐成员")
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
                            } else {
                                ForEach(Array(participants.enumerated()), id: \.element.id) { idx, person in
                                    participantGroupCard(
                                        session: cur,
                                        person: person,
                                        index: idx,
                                        presets: presets,
                                        palette: p
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 108)
                    }

                    bottomSummaryBar(cur, palette: p)
                }
            }
            .navigationTitle(cur.title)
            .navigationBarTitleDisplayMode(.inline)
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
                ParticipantNameSheet(editing: target.participant) { name in
                    if let existing = target.participant {
                        renameParticipant(in: cur, participantId: existing.id, newName: name)
                    } else {
                        addParticipant(in: cur, name: name)
                    }
                }
            }
            .sheet(item: $itemTarget) { target in
                CountingItemEditorSheet(
                    participantName: target.participantName,
                    editingItem: target.editingItem,
                    tableDishes: cur.tableDishCatalog,
                    presets: presets,
                    onSave: { name, unitPriceCents, qty in
                        saveItem(
                            in: cur,
                            participantId: target.participantId,
                            editingItemId: target.editingItem?.id,
                            name: name,
                            unitPriceCents: unitPriceCents,
                            quantity: qty
                        )
                    },
                    onDelete: target.editingItem.map { item in
                        {
                            removeItem(in: cur, participantId: target.participantId, itemId: item.id)
                        }
                    }
                )
            }
            .sheet(isPresented: $showPresetsManager) {
                CountingPresetsManagerSheet(initialPresets: presets) { updated in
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

    private func topTotalsCard(_ cur: CountingSession, palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 22, padding: 16) {
            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    statColumn(title: "用餐人数", value: "\(cur.totalPeople) 人", color: p.textPrimary, palette: p)
                    Divider().frame(height: 36)
                    statColumn(title: "总计数", value: "\(cur.totalQuantity) 份", color: p.textPrimary, palette: p)
                    Divider().frame(height: 36)
                    statColumn(
                        title: "实时合计",
                        value: LuminaFormat.yuan(cur.totalCents, hidden: store.hideAmounts),
                        color: accent,
                        palette: p
                    )
                }

                if cur.totalPeople > 1 && cur.totalCents > 0 {
                    HStack {
                        Text(cur.isFinished ? "本场已结束归档" : "点击下方每人卡片的 + / − 实时计费")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.textMuted)
                        Spacer()
                        Text("AA 人均 \(LuminaFormat.yuan(cur.averagePerPersonCents, hidden: store.hideAmounts))")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(accent)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func statColumn(title: String, value: String, color: Color, palette p: LuminaPalette) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundColor(p.textMuted)
            Text(value)
                .font(.system(size: 17.5, weight: .bold).monospacedDigit())
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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
                    Text(presetsCount > 0 ? "盘价模板 (\(presetsCount))" : "设置盘价/串价模板")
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

    private func presetInfoStrip(presets: [CountingPreset], palette p: LuminaPalette) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 11))
                .foregroundColor(accent)
            Text("已在每人卡片内开启一键盘价/串价快捷 +1，点右上「盘价模板」可自定义。")
                .font(.system(size: 11.5))
                .foregroundColor(p.textMuted)
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Per-Person Independent Group Card

    private func participantGroupCard(
        session cur: CountingSession,
        person: CountingParticipant,
        index: Int,
        presets: [CountingPreset],
        palette p: LuminaPalette
    ) -> some View {
        let isCollapsed = collapsedParticipantIds.contains(person.id)
        let personColor = Color(hex: avatarColors[index % avatarColors.count])

        return LuminaCard(cornerRadius: 22, padding: 15) {
            VStack(alignment: .leading, spacing: 12) {
                participantHeader(
                    cur: cur,
                    person: person,
                    personColor: personColor,
                    isCollapsed: isCollapsed,
                    palette: p
                )

                if !isCollapsed {
                    if !presets.isEmpty {
                        participantQuickPresetBar(cur: cur, person: person, presets: presets, palette: p)
                    }

                    if person.items.isEmpty {
                        Text("暂未记录餐品，点下方「+ 添加餐品」或上方盘价一键 +1")
                            .font(.system(size: 12.5))
                            .foregroundColor(p.textMuted)
                            .padding(.vertical, 6)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(person.items) { item in
                                countingItemRow(
                                    cur: cur,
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
                            Text("为「\(person.name)」添加餐品 / 复用同桌菜品")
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
        person: CountingParticipant,
        personColor: Color,
        isCollapsed: Bool,
        palette p: LuminaPalette
    ) -> some View {
        HStack(spacing: 10) {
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
                    Button {
                        participantTarget = CountingParticipantEditorTarget(participant: person)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(p.textMuted)
                            .padding(4)
                    }.buttonStyle(.plain)
                }
                Text("共 \(person.totalQuantity) 份 · \(person.totalCents > 0 ? LuminaFormat.yuan(person.totalCents, hidden: store.hideAmounts) : "¥0.00")")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(person.totalCents > 0 ? personColor : p.textMuted)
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

    private func participantQuickPresetBar(
        cur: CountingSession,
        person: CountingParticipant,
        presets: [CountingPreset],
        palette p: LuminaPalette
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(presets) { pr in
                    let prColor = Color(hex: pr.colorHex)
                    let priceLabel = pr.unitPriceCents > 0 ? " \(LuminaFormat.yuanCompact(pr.unitPriceCents))" : ""
                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        quickAddPreset(in: cur, participantId: person.id, preset: pr)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text("\(pr.name)\(priceLabel)")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        }
                        .foregroundColor(prColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(prColor.opacity(0.11))
                        .overlay(Capsule().stroke(prColor.opacity(0.25), lineWidth: 0.8))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func countingItemRow(
        cur: CountingSession,
        person: CountingParticipant,
        item: CountingItem,
        accentColor: Color,
        palette p: LuminaPalette
    ) -> some View {
        HStack(spacing: 10) {
            Button {
                itemTarget = CountingItemEditorTarget(
                    participantId: person.id,
                    participantName: person.name,
                    editingItem: item
                )
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(item.unitPriceCents > 0 ? "\(LuminaFormat.yuan(item.unitPriceCents))/份" : "纯计件")
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundColor(p.textMuted)
                        if item.unitPriceCents > 0 {
                            Text("小计 \(LuminaFormat.yuan(item.subtotalCents, hidden: store.hideAmounts))")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(accentColor)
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

    private func bottomSummaryBar(_ cur: CountingSession, palette p: LuminaPalette) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("整桌合计（\(cur.totalQuantity) 份）")
                    .font(.system(size: 11.5))
                    .foregroundColor(p.textMuted)
                Text(LuminaFormat.yuan(cur.totalCents, hidden: store.hideAmounts))
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
            }
            Spacer()
            Button {
                HapticManager.confirm(enabled: store.hapticEnabled)
                showSummarySheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: cur.isFinished ? "doc.text.magnifyingglass" : "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(cur.isFinished ? "查看合计单" : "结束并合计")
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

    private func addParticipant(in cur: CountingSession, name: String) {
        var list = cur.participants
        let clean = name.trimmingCharacters(in: .whitespaces)
        let finalName = clean.isEmpty ? "成员\(list.count + 1)" : clean
        list.append(CountingParticipant(id: LuminaFormat.genId("cp"), name: finalName, items: []))
        commitParticipants(in: cur, list)
    }

    private func renameParticipant(in cur: CountingSession, participantId: String, newName: String) {
        var list = cur.participants
        guard let idx = list.firstIndex(where: { $0.id == participantId }) else { return }
        let clean = newName.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        list[idx].name = clean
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
                CountingItem(id: LuminaFormat.genId("ci"), name: preset.name, unitPriceCents: preset.unitPriceCents, quantity: 1)
            )
        }
        commitParticipants(in: cur, list)
    }

    private func adjustItemQuantity(in cur: CountingSession, participantId: String, itemId: String, delta: Int) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }),
              let iIdx = list[pIdx].items.firstIndex(where: { $0.id == itemId }) else { return }
        list[pIdx].items[iIdx].quantity = max(0, list[pIdx].items[iIdx].quantity + delta)
        commitParticipants(in: cur, list)
    }

    private func saveItem(
        in cur: CountingSession,
        participantId: String,
        editingItemId: String?,
        name: String,
        unitPriceCents: Int64,
        quantity: Int
    ) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }) else { return }
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        guard !cleanName.isEmpty else { return }

        if let eid = editingItemId, let iIdx = list[pIdx].items.firstIndex(where: { $0.id == eid }) {
            list[pIdx].items[iIdx].name = cleanName
            list[pIdx].items[iIdx].unitPriceCents = max(0, unitPriceCents)
            list[pIdx].items[iIdx].quantity = max(0, quantity)
        } else {
            list[pIdx].items.append(
                CountingItem(
                    id: LuminaFormat.genId("ci"),
                    name: cleanName,
                    unitPriceCents: max(0, unitPriceCents),
                    quantity: max(0, quantity)
                )
            )
        }
        commitParticipants(in: cur, list)
    }

    private func removeItem(in cur: CountingSession, participantId: String, itemId: String) {
        var list = cur.participants
        guard let pIdx = list.firstIndex(where: { $0.id == participantId }) else { return }
        list[pIdx].items.removeAll { $0.id == itemId }
        commitParticipants(in: cur, list)
    }
}

// MARK: - 新建 / 编辑计数场次 Sheet

private struct CountingSessionEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let editing: CountingSession?
    let onSaved: (String) -> Void

    @State private var title: String = ""
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var peopleCount: Int = 2
    @State private var memberNames: [String] = ["我", "朋友1"]
    @State private var selectedPackIndex: Int = -1 // -1 = none

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("场次信息") {
                    TextField("场次名称（如：周末火锅自助 / 回转寿司）", text: $title)
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("备注（选填，如店名/桌号）", text: $note)
                }

                if editing == nil {
                    Section("用餐人数与昵称（每人独立计数）") {
                        Stepper("用餐人数：\(peopleCount) 人", value: $peopleCount, in: 1...20)
                            .onChange(of: peopleCount) { newCount in
                                syncMemberNames(to: newCount)
                            }
                        ForEach(0..<memberNames.count, id: \.self) { idx in
                            HStack {
                                Text("成员 \(idx + 1)")
                                    .font(.system(size: 13))
                                    .foregroundColor(p.textMuted)
                                    .frame(width: 56, alignment: .leading)
                                TextField("输入昵称", text: Binding(
                                    get: { idx < memberNames.count ? memberNames[idx] : "" },
                                    set: { if idx < memberNames.count { memberNames[idx] = $0 } }
                                ))
                            }
                        }
                    }

                    Section("预设盘价 / 串价一键模板（可随时自定义）") {
                        packOptionRow(index: -1, title: "暂不使用模板", subtitle: "稍后手动添加各人餐品", palette: p)
                        ForEach(Array(CountingPreset.builtInPacks.enumerated()), id: \.offset) { idx, pack in
                            packOptionRow(index: idx, title: pack.title, subtitle: pack.subtitle, palette: p)
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "新建计数场次" : "编辑场次信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { save() }.fontWeight(.bold)
                }
            }
            .onAppear {
                if let ed = editing {
                    title = ed.title
                    date = LuminaFormat.date(fromYmd: ed.sessionDate)
                    note = ed.note
                }
            }
        }
    }

    private func packOptionRow(index: Int, title: String, subtitle: String, palette p: LuminaPalette) -> some View {
        let sel = selectedPackIndex == index
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            selectedPackIndex = index
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
                    Text(subtitle).font(.system(size: 12)).foregroundColor(p.textMuted)
                }
                Spacer()
                Image(systemName: sel ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(sel ? Color(hex: "#6D9C3B") : p.textMuted.opacity(0.4))
            }
        }
        .buttonStyle(.plain)
    }

    private func syncMemberNames(to count: Int) {
        if memberNames.count < count {
            for i in memberNames.count..<count {
                memberNames.append(i == 0 ? "我" : "朋友\(i)")
            }
        } else if memberNames.count > count {
            memberNames = Array(memberNames.prefix(count))
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        let finalTitle = cleanTitle.isEmpty ? "聚餐计数" : cleanTitle
        let ymd = LuminaFormat.ymd(from: date)

        if var existing = editing {
            existing.title = finalTitle
            existing.sessionDate = ymd
            existing.note = note
            store.saveCountingSession(existing)
            onSaved(existing.id)
            dismiss()
            return
        }

        let newId = LuminaFormat.genId("cnt")
        let participants = memberNames.enumerated().map { idx, raw in
            let clean = raw.trimmingCharacters(in: .whitespaces)
            let fallback = idx == 0 ? "我" : "朋友\(idx)"
            return CountingParticipant(id: LuminaFormat.genId("cp"), name: clean.isEmpty ? fallback : clean, items: [])
        }
        let presets: [CountingPreset] = (selectedPackIndex >= 0 && selectedPackIndex < CountingPreset.builtInPacks.count)
            ? CountingPreset.builtInPacks[selectedPackIndex].presets
            : []

        let row = CountingSession(
            id: newId,
            userId: store.currentUser?.id ?? "",
            title: finalTitle,
            sessionDate: ymd,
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

// MARK: - 添加 / 重命名成员 Sheet

private struct ParticipantNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let editing: CountingParticipant?
    let onConfirm: (String) -> Void

    @State private var name: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(editing == nil ? "新增成员" : "修改成员昵称") {
                    TextField("请输入昵称（如：小明）", text: $name)
                }
            }
            .navigationTitle(editing == nil ? "添加成员" : "编辑成员")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确定") {
                        onConfirm(name)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                name = editing?.name ?? ""
            }
        }
        .presentationDetents([.height(230)])
    }
}

// MARK: - 为个人添加 / 编辑餐品 Sheet（支持同桌菜品快捷复用 + 盘价模板）

private struct CountingItemEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let participantName: String
    let editingItem: CountingItem?
    let tableDishes: [(name: String, unitPriceCents: Int64)]
    let presets: [CountingPreset]
    let onSave: (String, Int64, Int) -> Void
    let onDelete: (() -> Void)?

    @State private var name: String = ""
    @State private var unitPriceText: String = ""
    @State private var quantity: Int = 1
    @State private var showDeleteConfirm = false

    private let accent = Color(hex: "#6D9C3B")

    private var parsedUnitCents: Int64 {
        let trimmed = unitPriceText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        return max(0, Int64(((Double(trimmed) ?? 0) * 100.0).rounded()))
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                if editingItem == nil && !tableDishes.isEmpty {
                    Section("一键复用同桌已点菜品（每人数量费用独立）") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(tableDishes.enumerated()), id: \.offset) { _, dish in
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        name = dish.name
                                        unitPriceText = dish.unitPriceCents > 0 ? LuminaFormat.centsToInput(dish.unitPriceCents) : ""
                                    } label: {
                                        let priceTxt = dish.unitPriceCents > 0 ? " \(LuminaFormat.yuanCompact(dish.unitPriceCents))" : " 计件"
                                        Text("\(dish.name)\(priceTxt)")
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
                    Section("从盘价 / 串价模板选择") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets) { pr in
                                    let c = Color(hex: pr.colorHex)
                                    Button {
                                        HapticManager.keyTap(enabled: store.hapticEnabled)
                                        name = pr.name
                                        unitPriceText = pr.unitPriceCents > 0 ? LuminaFormat.centsToInput(pr.unitPriceCents) : ""
                                    } label: {
                                        let priceTxt = pr.unitPriceCents > 0 ? " \(LuminaFormat.yuanCompact(pr.unitPriceCents))" : ""
                                        Text("\(pr.name)\(priceTxt)")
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

                Section("餐品与费用（\(participantName)）") {
                    TextField("餐品名称（如：肥牛卷 / 红盘寿司）", text: $name)
                    TextField("单价（元，留空或填 0 为纯计件）", text: $unitPriceText)
                        .keyboardType(.decimalPad)
                    Stepper("数量：\(quantity) 份", value: $quantity, in: 0...999)
                    HStack {
                        Text("当前费用小计")
                            .foregroundColor(p.textMuted)
                        Spacer()
                        Text(LuminaFormat.yuan(parsedUnitCents * Int64(quantity)))
                            .font(.system(size: 16, weight: .bold).monospacedDigit())
                            .foregroundColor(accent)
                    }
                }

                if editingItem != nil, onDelete != nil {
                    Section {
                        Button("删除该餐品", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(editingItem == nil ? "添加餐品" : "编辑餐品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let clean = name.trimmingCharacters(in: .whitespaces)
                        guard !clean.isEmpty else { return }
                        onSave(clean, parsedUnitCents, quantity)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let ed = editingItem {
                    name = ed.name
                    unitPriceText = ed.unitPriceCents > 0 ? LuminaFormat.centsToInput(ed.unitPriceCents) : ""
                    quantity = ed.quantity
                }
            }
            .alert("确认删除这条餐品？", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认删除", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            }
        }
    }
}

// MARK: - 盘价 / 串价快捷模板管理 Sheet

private struct CountingPresetsManagerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let initialPresets: [CountingPreset]
    let onSave: ([CountingPreset]) -> Void

    @State private var presets: [CountingPreset] = []
    @State private var newName: String = ""
    @State private var newPriceText: String = ""
    @State private var newColorHex: String = "#DC6E94"

    private let colorChoices = ["#DC6E94", "#D49046", "#5A8BE8", "#7D6EE7", "#6D9C3B", "#2F9EB2", "#D97559"]

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("一键套用场景模板") {
                    ForEach(Array(CountingPreset.builtInPacks.enumerated()), id: \.offset) { _, pack in
                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            presets = pack.presets
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pack.title).font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                                    Text(pack.subtitle).font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Text("套用").font(.system(size: 12.5, weight: .bold)).foregroundColor(Color(hex: "#6D9C3B"))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("新增自定义盘价 / 串价按钮") {
                    TextField("名称（如：黑盘 / 羊肉串）", text: $newName)
                    TextField("单价（元，0 或留空为纯计件）", text: $newPriceText)
                        .keyboardType(.decimalPad)
                    HStack(spacing: 10) {
                        ForEach(colorChoices, id: \.self) { hex in
                            Button {
                                newColorHex = hex
                            } label: {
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
                        let cents = max(0, Int64(((Double(newPriceText) ?? 0) * 100.0).rounded()))
                        presets.append(CountingPreset(id: LuminaFormat.genId("pr"), name: clean, unitPriceCents: cents, colorHex: newColorHex))
                        newName = ""
                        newPriceText = ""
                    } label: {
                        Label("添加到快捷模板", systemImage: "plus.circle.fill")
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
                                Text(pr.name).font(.system(size: 14.5, weight: .semibold))
                                Spacer()
                                Text(pr.unitPriceCents > 0 ? LuminaFormat.yuan(pr.unitPriceCents) : "纯计件")
                                    .font(.system(size: 13).monospacedDigit())
                                    .foregroundColor(p.textSecondary)
                                Button {
                                    presets.removeAll { $0.id == pr.id }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundColor(p.expense)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle("盘价 / 串价模板")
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
            .onAppear {
                presets = initialPresets
            }
        }
    }
}

// MARK: - 结束并合计汇总 Sheet

private struct CountingSummarySheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CountingSession
    let onToggleFinished: (Bool) -> Void

    private let accent = Color(hex: "#6D9C3B")
    private let accentSoft = Color(hex: "#ECF6E1")

    private var mergedDishes: [(name: String, unitPriceCents: Int64, totalQty: Int, totalCents: Int64)] {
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
                        if !mergedDishes.isEmpty {
                            mergedDishSummaryCard(palette: p)
                        }
                        actionFooter(palette: p)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("计数合计清单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func grandTotalCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 22, padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(session.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Spacer()
                    Text(session.sessionDate.replacingOccurrences(of: "-", with: "."))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(p.textMuted)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(LuminaFormat.yuan(session.totalCents, hidden: store.hideAmounts))
                        .font(.system(size: 32, weight: .bold).monospacedDigit())
                        .foregroundColor(accent)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(session.totalPeople) 人 · 共 \(session.totalQuantity) 份")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundColor(p.textSecondary)
                        if session.totalPeople > 1 && session.totalCents > 0 {
                            Text("AA 人均 \(LuminaFormat.yuan(session.averagePerPersonCents, hidden: store.hideAmounts))")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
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
                Text("分人独立明细")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(p.textPrimary)

                ForEach(Array(session.participants.enumerated()), id: \.element.id) { idx, person in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(person.name)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(p.textPrimary)
                            Text("\(person.totalQuantity) 份")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundColor(p.textMuted)
                            Spacer()
                            Text(LuminaFormat.yuan(person.totalCents, hidden: store.hideAmounts))
                                .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                                .foregroundColor(accent)
                        }

                        let nonZero = person.items.filter { $0.quantity > 0 }
                        if nonZero.isEmpty {
                            Text("暂无计入菜品")
                                .font(.system(size: 12))
                                .foregroundColor(p.textMuted)
                        } else {
                            ForEach(nonZero) { item in
                                HStack {
                                    Text("· \(item.name) × \(item.quantity)")
                                        .font(.system(size: 12.5).monospacedDigit())
                                        .foregroundColor(p.textSecondary)
                                    Spacer()
                                    Text(item.unitPriceCents > 0 ? LuminaFormat.yuan(item.subtotalCents, hidden: store.hideAmounts) : "计件")
                                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                                        .foregroundColor(p.textMuted)
                                }
                            }
                        }
                    }
                    if idx < session.participants.count - 1 {
                        Divider().overlay(p.cardBorder)
                    }
                }
            }
        }
    }

    private func mergedDishSummaryCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("整桌菜品合并核对（方便对账数盘）")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(p.textPrimary)

                ForEach(Array(mergedDishes.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.name)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(p.textPrimary)
                        if row.unitPriceCents > 0 {
                            Text("(\(LuminaFormat.yuanCompact(row.unitPriceCents)))")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.textMuted)
                        }
                        Spacer()
                        Text("× \(row.totalQty)")
                            .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                            .foregroundColor(p.textSecondary)
                        if row.totalCents > 0 {
                            Text(LuminaFormat.yuan(row.totalCents, hidden: store.hideAmounts))
                                .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                .foregroundColor(accent)
                                .frame(minWidth: 68, alignment: .trailing)
                        }
                    }
                    if idx < mergedDishes.count - 1 {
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

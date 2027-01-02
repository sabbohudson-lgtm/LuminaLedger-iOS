import SwiftUI

struct SavingsPlanView: View {
    @EnvironmentObject var store: AppStore
    @State private var planEditorBox: EditorBox<SavingsPlan>? = nil
    @State private var pendingDeletePlan: SavingsPlan? = nil
    @State private var pushedPlan: SavingsPlan? = nil
    @State private var pushDetail = false
    @State private var showLocMgr = false
    @State private var newLoc = ""

    private let palettes = ["#2FB895", "#7B7AF7", "#5A98F8", "#F06D97", "#EB9B54"]

    var body: some View {
        let p = store.themeStyle.palette
        let plans = store.snapshot.savingsPlans
        let activeIds = Set(plans.map { $0.id })
        let totalSaved = store.snapshot.savingsRecords
            .filter { activeIds.contains($0.planId) }
            .reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
        let totalTarget = plans.reduce(Int64(0)) { $0 + $1.targetCents }
        let pct = totalTarget > 0 ? min(100, max(0, Int((Double(totalSaved) / Double(totalTarget) * 100.0).rounded()))) : 0

        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Hero Overview
                    LuminaCard(cornerRadius: 24, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("累计已存").font(.system(size: 13)).foregroundColor(p.textSecondary)
                                Spacer()
                                Text("达成 \(pct)%")
                                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                                    .foregroundColor(p.primary)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(p.primarySoft)
                                    .clipShape(Capsule())
                            }
                            Text(LuminaFormat.yuan(totalSaved, hidden: store.hideAmounts))
                                .font(.system(size: 30, weight: .bold).monospacedDigit())
                                .foregroundColor(p.textPrimary)

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.surfaceElevated)
                                    Capsule()
                                        .fill(LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: geo.size.width * CGFloat(pct) / 100.0)
                                }
                            }.frame(height: 8)

                            HStack {
                                Text("总目标 \(LuminaFormat.yuan(totalTarget, hidden: store.hideAmounts))")
                                Spacer()
                                Text("还差 \(LuminaFormat.yuan(max(0, totalTarget - totalSaved), hidden: store.hideAmounts))")
                            }
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundColor(p.textMuted)
                        }
                    }

                    if plans.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            VStack(spacing: 8) {
                                Text("给未来的自己定一个小目标").font(.system(size: 15, weight: .bold)).foregroundColor(p.textPrimary)
                                Text("点右上角「+」创建旅行基金、应急备用金等存钱计划").font(.system(size: 12.5)).foregroundColor(p.textMuted)
                            }.frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(Array(plans.enumerated()), id: \.element.id) { idx, plan in
                            planRowCard(plan, idx: idx)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("存钱计划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("存钱位置") { showLocMgr = true }
                Button { planEditorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .navigationDestination(isPresented: $pushDetail) {
            if let plan = pushedPlan {
                SavingsPlanDetailView(plan: plan)
            }
        }
        .sheet(item: $planEditorBox) { box in SavingsPlanEditorSheet(editing: box.item) }
        .sheet(isPresented: $showLocMgr) { locMgrSheet }
        .alert("确认删除该存钱计划？", isPresented: Binding(
            get: { pendingDeletePlan != nil },
            set: { if !$0 { pendingDeletePlan = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeletePlan = nil }
            Button("确认删除", role: .destructive) {
                if let pl = pendingDeletePlan { store.deleteSavingsPlan(pl.id) }
                pendingDeletePlan = nil
            }
        } message: {
            Text("删除后该计划与存取进度将无法恢复。")
        }
    }

    private func planRowCard(_ plan: SavingsPlan, idx: Int) -> some View {
        let p = store.themeStyle.palette
        let recs = store.snapshot.savingsRecords.filter { $0.planId == plan.id }
        let saved = recs.reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
        let planPct = plan.targetCents > 0 ? min(100, max(0, Int((Double(saved) / Double(plan.targetCents) * 100.0).rounded()))) : 0
        let accent = Color(hex: plan.colorHex.isEmpty ? palettes[idx % palettes.count] : plan.colorHex)

        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    planEditorBox = EditorBox(item: plan)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeletePlan = plan
                }
            ],
            onTap: {
                pushedPlan = plan
                pushDetail = true
            }
        ) {
            LuminaCard(cornerRadius: 20, padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        CategoryIconBadge(iconKey: "savings", color: accent, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.name).font(.system(size: 16, weight: .bold)).foregroundColor(p.textPrimary)
                            Text("\(plan.defaultLocation) · \(recs.count) 笔记录")
                                .font(.system(size: 11.5)).foregroundColor(p.textMuted)
                        }
                        Spacer()
                        Text("\(planPct)%")
                            .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                            .foregroundColor(accent)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(accent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(LuminaFormat.yuan(saved, hidden: store.hideAmounts))
                            .font(.system(size: 18, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                        Text("/ \(LuminaFormat.yuan(plan.targetCents, hidden: store.hideAmounts))")
                            .font(.system(size: 12).monospacedDigit()).foregroundColor(p.textMuted)
                        Spacer()
                        Text("差 \(LuminaFormat.yuanCompact(max(0, plan.targetCents - saved), hidden: store.hideAmounts))")
                            .font(.system(size: 12).monospacedDigit()).foregroundColor(p.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(p.surfaceElevated)
                            Capsule().fill(accent).frame(width: geo.size.width * CGFloat(planPct) / 100.0)
                        }
                    }.frame(height: 6)
                }
            }
        }
    }

    private var locMgrSheet: some View {
        NavigationStack {
            List {
                HStack {
                    TextField("如：招行朝朝宝", text: $newLoc)
                    Button("添加") {
                        let clean = newLoc.trimmingCharacters(in: .whitespaces)
                        guard !clean.isEmpty else { return }
                        store.saveSavingsLocations(store.savingsLocations + [clean])
                        newLoc = ""
                    }
                }
                ForEach(store.savingsLocations, id: \.self) { loc in
                    HStack {
                        Text(loc)
                        Spacer()
                        if store.savingsLocations.count > 1 {
                            Button("删除", role: .destructive) {
                                store.saveSavingsLocations(store.savingsLocations.filter { $0 != loc })
                            }
                        }
                    }
                }
            }
            .navigationTitle("管理存钱位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { showLocMgr = false } } }
        }
        .presentationDetents([.medium])
    }
}

private struct SavingsPlanDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let plan: SavingsPlan

    @State private var recTypeBox: EditorBox<String>? = nil
    @State private var editPlanBox: EditorBox<SavingsPlan>? = nil
    @State private var pendingDeleteRec: SavingsRecord? = nil

    private var latestPlan: SavingsPlan {
        store.snapshot.savingsPlans.first(where: { $0.id == plan.id }) ?? plan
    }

    private var records: [SavingsRecord] {
        store.snapshot.savingsRecords.filter { $0.planId == plan.id }
    }

    var body: some View {
        let p = store.themeStyle.palette
        let saved = records.reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
        let pct = latestPlan.targetCents > 0 ? min(100, max(0, Int((Double(saved) / Double(latestPlan.targetCents) * 100.0).rounded()))) : 0
        let accent = Color(hex: latestPlan.colorHex)

        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    LuminaCard(cornerRadius: 22, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(LuminaFormat.yuan(saved, hidden: store.hideAmounts))
                                    .font(.system(size: 28, weight: .bold).monospacedDigit())
                                Spacer()
                                Text("\(pct)%").font(.system(size: 16, weight: .bold).monospacedDigit()).foregroundColor(accent)
                            }
                            Text("目标 \(LuminaFormat.yuan(latestPlan.targetCents, hidden: store.hideAmounts)) · 默认 \(latestPlan.defaultLocation)")
                                .font(.system(size: 12.5).monospacedDigit()).foregroundColor(p.textMuted)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.surfaceElevated)
                                    Capsule().fill(accent).frame(width: geo.size.width * CGFloat(pct) / 100.0)
                                }
                            }.frame(height: 8)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            recTypeBox = EditorBox(item: "DEPOSIT")
                        } label: {
                            Text("+ 存入一笔")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(p.income)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(p.incomeSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        Button {
                            recTypeBox = EditorBox(item: "WITHDRAW")
                        } label: {
                            Text("- 取出一笔")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(p.expense)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(p.expenseSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }

                    LuminaCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("存取明细 (\(records.count) 笔)").font(.system(size: 15.5, weight: .bold))
                            if records.isEmpty {
                                Text("暂无存取记录").font(.system(size: 13)).foregroundColor(p.textMuted).padding(.vertical, 10)
                            } else {
                                ForEach(records) { r in
                                    SwipeActionCard(
                                        actions: [
                                            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                                                pendingDeleteRec = r
                                            }
                                        ],
                                        onTap: {}
                                    ) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text("\(r.locationName)\(r.note.isEmpty ? "" : " · \(r.note)")")
                                                    .font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                                                Text(LuminaFormat.dotDateHour(fromMs: r.occurredAt))
                                                    .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                                            }
                                            Spacer()
                                            Text("\(r.type == "DEPOSIT" ? "+" : "-")\(LuminaFormat.yuan(r.amountCents, hidden: store.hideAmounts))")
                                                .font(.system(size: 15, weight: .bold).monospacedDigit())
                                                .foregroundColor(r.type == "DEPOSIT" ? p.income : p.expense)
                                        }
                                        .padding(.vertical, 6)
                                        .background(p.surface)
                                    }
                                }
                            }
                        }
                    }

                    LuminaCard(cornerRadius: 18, padding: 14) {
                        DetailActionFooter(
                            deleteTitle: "确认删除「\(latestPlan.name)」？",
                            deleteMessage: "删除后该存钱计划与存取统计将无法恢复。",
                            onDelete: {
                                store.deleteSavingsPlan(latestPlan.id)
                                dismiss()
                            },
                            onEdit: {
                                editPlanBox = EditorBox(item: latestPlan)
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(latestPlan.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editPlanBox) { box in SavingsPlanEditorSheet(editing: box.item) }
        .sheet(item: $recTypeBox) { box in SavingsRecordEditorSheet(plan: latestPlan, initialType: box.item ?? "DEPOSIT") }
        .alert("确认删除这笔存取记录？", isPresented: Binding(
            get: { pendingDeleteRec != nil },
            set: { if !$0 { pendingDeleteRec = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteRec = nil }
            Button("确认删除", role: .destructive) {
                if let r = pendingDeleteRec { store.deleteSavingsRecord(r.id) }
                pendingDeleteRec = nil
            }
        } message: {
            Text("删除后已存金额将重新计算。")
        }
    }
}

private struct SavingsPlanEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: SavingsPlan?

    @State private var name: String
    @State private var targetText: String
    @State private var location: String
    @State private var colorHex: String
    @State private var note: String

    private let colors = ["#2FB895", "#7B7AF7", "#5A98F8", "#F06D97", "#EB9B54"]

    init(editing: SavingsPlan?) {
        self.editing = editing
        if let e = editing {
            _name = State(initialValue: e.name)
            _targetText = State(initialValue: LuminaFormat.centsToInput(e.targetCents))
            _location = State(initialValue: e.defaultLocation)
            _colorHex = State(initialValue: e.colorHex)
            _note = State(initialValue: e.note)
        } else {
            _name = State(initialValue: "")
            _targetText = State(initialValue: "")
            _location = State(initialValue: "微信")
            _colorHex = State(initialValue: "#2FB895")
            _note = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("计划名称（如 年度旅行基金）", text: $name)
                TextField("目标金额（元）", text: $targetText).keyboardType(.decimalPad)
                Picker("默认存钱位置", selection: $location) {
                    ForEach(store.savingsLocations, id: \.self) { Text($0).tag($0) }
                }
                HStack(spacing: 14) {
                    Text("卡片风格")
                    Spacer()
                    ForEach(colors, id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(colorHex == hex ? Color.primary : .clear, lineWidth: 2))
                            .onTapGesture { colorHex = hex }
                    }
                }
                TextField("心愿备注（选填）", text: $note)
            }
            .navigationTitle(editing != nil ? "编辑存钱计划" : "新建存钱计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cents = Int64(((Double(targetText) ?? 0) * 100).rounded())
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, cents > 0 else { return }
                        let row = SavingsPlan(
                            id: editing?.id ?? "",
                            ledgerId: store.activeLedgerId,
                            name: name,
                            targetCents: cents,
                            defaultLocation: location,
                            targetDate: editing?.targetDate,
                            autoDepositEnabled: 0,
                            depositFrequency: "MONTHLY",
                            depositAmountCents: 0,
                            depositDayOfPeriod: 1,
                            nextDepositAt: 0,
                            colorHex: colorHex,
                            iconKey: "savings",
                            note: note,
                            createdBy: editing?.createdBy,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveSavingsPlan(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if editing == nil && !store.savingsLocations.contains(location) {
                    location = store.savingsLocations.first ?? "微信"
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct SavingsRecordEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let plan: SavingsPlan
    let initialType: String

    @State private var type: String
    @State private var amountText = ""
    @State private var location: String
    @State private var date = Date()
    @State private var note = ""

    init(plan: SavingsPlan, initialType: String) {
        self.plan = plan
        self.initialType = initialType
        _type = State(initialValue: initialType)
        _location = State(initialValue: plan.defaultLocation)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("类型", selection: $type) {
                    Text("存入").tag("DEPOSIT")
                    Text("取出").tag("WITHDRAW")
                }.pickerStyle(.segmented)
                TextField("金额（元）", text: $amountText).keyboardType(.decimalPad)
                Picker("存钱位置", selection: $location) {
                    ForEach(store.savingsLocations, id: \.self) { Text($0).tag($0) }
                }
                DatePicker("日期", selection: $date, displayedComponents: .date)
                TextField("备注（选填）", text: $note)
            }
            .navigationTitle(type == "DEPOSIT" ? "存入一笔" : "取出一笔")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cents = Int64(((Double(amountText) ?? 0) * 100).rounded())
                        guard cents > 0 else { return }
                        let row = SavingsRecord(
                            id: "",
                            planId: plan.id,
                            ledgerId: store.activeLedgerId,
                            type: type,
                            amountCents: cents,
                            locationName: location,
                            occurredAt: LuminaFormat.occurredAtMs(forDate: date),
                            isAuto: 0,
                            note: note,
                            createdBy: store.currentUser?.id,
                            createdAt: Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveSavingsRecord(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                type = initialType
                location = plan.defaultLocation
            }
        }
        .presentationDetents([.medium])
    }
}

import SwiftUI

struct SavingsPlanView: View {
    @EnvironmentObject var store: AppStore
    @State private var showPlanEditor = false
    @State private var editingPlan: SavingsPlan? = nil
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
                            let recs = store.snapshot.savingsRecords.filter { $0.planId == plan.id }
                            let saved = recs.reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
                            let planPct = plan.targetCents > 0 ? min(100, max(0, Int((Double(saved) / Double(plan.targetCents) * 100.0).rounded()))) : 0
                            let accent = Color(hex: plan.colorHex.isEmpty ? palettes[idx % palettes.count] : plan.colorHex)

                            NavigationLink { SavingsPlanDetailView(plan: plan) } label: {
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
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editingPlan = plan; showPlanEditor = true } label: { Label("编辑计划", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteSavingsPlan(plan.id) } label: { Label("删除计划", systemImage: "trash") }
                            }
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
                Button { editingPlan = nil; showPlanEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showPlanEditor) { SavingsPlanEditorSheet(editing: editingPlan) }
        .sheet(isPresented: $showLocMgr) { locMgrSheet }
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

    @State private var showRecSheet = false
    @State private var recType = "DEPOSIT"
    @State private var showEditPlan = false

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
                            recType = "DEPOSIT"; showRecSheet = true
                        } label: {
                            Text("+ 存入一笔")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(p.income)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(p.incomeSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        Button {
                            recType = "WITHDRAW"; showRecSheet = true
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
                                    .padding(.vertical, 4)
                                    .contextMenu {
                                        Button(role: .destructive) { store.deleteSavingsRecord(r.id) } label: { Label("删除记录", systemImage: "trash") }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(latestPlan.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("编辑") { showEditPlan = true }
                Button("删除", role: .destructive) {
                    store.deleteSavingsPlan(latestPlan.id)
                    dismiss()
                }
            }
        }
        .sheet(isPresented: $showEditPlan) { SavingsPlanEditorSheet(editing: latestPlan) }
        .sheet(isPresented: $showRecSheet) { SavingsRecordEditorSheet(plan: latestPlan, initialType: recType) }
    }
}

private struct SavingsPlanEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: SavingsPlan?

    @State private var name = ""
    @State private var targetText = ""
    @State private var location = "微信"
    @State private var colorHex = "#2FB895"
    @State private var note = ""

    private let colors = ["#2FB895", "#7B7AF7", "#5A98F8", "#F06D97", "#EB9B54"]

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
                if let e = editing {
                    name = e.name; targetText = LuminaFormat.centsToInput(e.targetCents)
                    location = e.defaultLocation; colorHex = e.colorHex; note = e.note
                } else {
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

    @State private var type = "DEPOSIT"
    @State private var amountText = ""
    @State private var location = "微信"
    @State private var date = Date()
    @State private var note = ""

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

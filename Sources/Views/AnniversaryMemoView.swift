import SwiftUI

// MARK: - 纪念日（公历 / 农历精准倒计时 + 定时本地通知提醒）

struct AnniversariesView: View {
    @EnvironmentObject var store: AppStore
    @State private var viewing: AnniversaryItem? = nil
    @State private var editing: AnniversaryItem? = nil
    @State private var showEditor = false

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if store.snapshot.anniversaries.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("还没有纪念日，点右上角「+」记录生日、纪念日与倒数日")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(store.snapshot.anniversaries) { item in
                            let cd = LunarCalendarHelper.computeCountdown(for: item)
                            let accent = Color(hex: item.colorHex)
                            Button { viewing = item } label: {
                                LuminaCard(cornerRadius: 20, padding: 15) {
                                    HStack(spacing: 12) {
                                        CategoryIconBadge(iconKey: "favorite", color: accent, size: 42)
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(item.title).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                                                if item.isPinned == 1 {
                                                    Text("置顶").font(.system(size: 10, weight: .semibold)).foregroundColor(accent)
                                                        .padding(.horizontal, 6).padding(.vertical, 2).background(accent.opacity(0.14)).clipShape(Capsule())
                                                }
                                            }
                                            Text("\(item.category) · \(cd.dateLabel)\(item.reminderAt != nil ? " · 已设提醒" : "")")
                                                .font(.system(size: 12)).foregroundColor(p.textMuted)
                                        }
                                        Spacer()
                                        Text(cd.badgeText)
                                            .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                                            .foregroundColor(accent)
                                            .padding(.horizontal, 11).padding(.vertical, 5)
                                            .background(accent.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editing = item; showEditor = true } label: { Label("编辑", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteAnniversary(item.id) } label: { Label("删除", systemImage: "trash") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("纪念日")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = nil; showEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { item in
            let cd = LunarCalendarHelper.computeCountdown(for: item)
            NavigationStack {
                List {
                    HStack { Text("类型"); Spacer(); Text(item.category) }
                    HStack { Text("日期"); Spacer(); Text(cd.dateLabel) }
                    HStack { Text("倒计时"); Spacer(); Text(cd.badgeText).fontWeight(.bold) }
                    if let rem = item.reminderAt {
                        HStack { Text("通知提醒"); Spacer(); Text(LuminaFormat.reminderDateTime(fromMs: rem)).monospacedDigit() }
                    }
                    if !item.note.isEmpty { HStack { Text("备注"); Spacer(); Text(item.note) } }
                }
                .navigationTitle(item.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("删除", role: .destructive) { viewing = nil; store.deleteAnniversary(item.id) }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("编辑") { viewing = nil; editing = item; showEditor = true }.fontWeight(.bold)
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showEditor) { AnniversaryEditorSheet(editing: editing) }
    }
}

private struct AnniversaryEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: AnniversaryItem?

    @State private var title = ""
    @State private var category = "纪念日"
    @State private var isLunar = false
    @State private var solarDate = Date()
    @State private var lunarYear = Calendar.current.component(.year, from: Date())
    @State private var lunarMonth = 1
    @State private var lunarDay = 1
    @State private var repeatYearly = true
    @State private var isPinned = false
    @State private var enableReminder = false
    @State private var reminderDate = Date().addingTimeInterval(3600)
    @State private var note = ""

    private let cats = ["生日", "纪念日", "节日", "倒数日"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("标题（如 妈妈生日、结婚纪念日）", text: $title)
                Picker("类型", selection: $category) {
                    ForEach(cats, id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)

                Toggle("按农历计算", isOn: $isLunar)
                if isLunar {
                    Picker("农历年", selection: $lunarYear) {
                        ForEach(1940...2050, id: \.self) { Text("\($0)年").tag($0) }
                    }
                    Picker("农历月", selection: $lunarMonth) {
                        ForEach(1...12, id: \.self) { m in Text(LunarCalendarHelper.monthNames[m - 1]).tag(m) }
                    }
                    Picker("农历日", selection: $lunarDay) {
                        ForEach(1...30, id: \.self) { d in Text(LunarCalendarHelper.dayNames[d - 1]).tag(d) }
                    }
                } else {
                    DatePicker("日期", selection: $solarDate, displayedComponents: .date)
                }

                Toggle("每年重复提醒", isOn: $repeatYearly)
                Toggle("置顶展示", isOn: $isPinned)
                Toggle("开启精准时间提醒", isOn: $enableReminder)
                if enableReminder {
                    DatePicker("提醒时间", selection: $reminderDate, displayedComponents: [.date, .hourAndMinute])
                }
                TextField("备注（选填）", text: $note)
            }
            .navigationTitle(editing != nil ? "编辑纪念日" : "新增纪念日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let cal = Calendar.current
                        let y = isLunar ? lunarYear : cal.component(.year, from: solarDate)
                        let m = isLunar ? lunarMonth : cal.component(.month, from: solarDate)
                        let d = isLunar ? lunarDay : cal.component(.day, from: solarDate)
                        let row = AnniversaryItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            category: category,
                            isLunar: isLunar ? 1 : 0,
                            year: y,
                            month: m,
                            day: d,
                            isLeapMonth: 0,
                            repeatYearly: repeatYearly ? 1 : 0,
                            isPinned: isPinned ? 1 : 0,
                            colorHex: editing?.colorHex ?? "#DC6E94",
                            note: note,
                            reminderAt: enableReminder ? reminderDate.ms : nil,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveAnniversary(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if let e = editing {
                    title = e.title; category = e.category; isLunar = e.isLunar == 1
                    lunarYear = e.year; lunarMonth = e.month; lunarDay = e.day
                    if let sd = Calendar.current.date(from: DateComponents(year: e.year, month: e.month, day: e.day)) { solarDate = sd }
                    repeatYearly = e.repeatYearly == 1; isPinned = e.isPinned == 1; note = e.note
                    if let r = e.reminderAt { enableReminder = true; reminderDate = Date(ms: r) }
                }
            }
        }
    }
}

// MARK: - 备忘录（标签筛选 + 置顶 + 精准提醒通知）

struct MemosView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedTag = "全部"
    @State private var viewing: MemoItem? = nil
    @State private var editing: MemoItem? = nil
    @State private var showEditor = false

    private let tags = ["全部", "随记", "待办", "灵感", "购物", "工作"]

    private var filteredMemos: [MemoItem] {
        store.snapshot.memos.filter { selectedTag == "全部" || $0.tag == selectedTag }
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tags, id: \.self) { t in
                                let active = selectedTag == t
                                Button { selectedTag = t } label: {
                                    Text(t)
                                        .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : p.textSecondary)
                                        .padding(.horizontal, 13).padding(.vertical, 6)
                                        .background(active ? p.primary : p.surface)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if filteredMemos.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("还没有备忘录，点击右上角「+」随时记下灵感与待办")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(filteredMemos) { memo in
                            Button { viewing = memo } label: {
                                LuminaCard(cornerRadius: 18, padding: 15) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(memo.title.isEmpty ? "未命名备忘" : memo.title)
                                                .font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(1)
                                            Spacer()
                                            Text(memo.tag)
                                                .font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: "#D49046"))
                                                .padding(.horizontal, 8).padding(.vertical, 3)
                                                .background(Color(hex: "#FEF3DC")).clipShape(Capsule())
                                        }
                                        if !memo.content.isEmpty {
                                            Text(memo.content)
                                                .font(.system(size: 13)).foregroundColor(p.textSecondary)
                                                .lineLimit(3)
                                        }
                                        HStack {
                                            Text(LuminaFormat.dotDateHour(fromMs: memo.updatedAt))
                                                .font(.system(size: 11).monospacedDigit()).foregroundColor(p.textMuted)
                                            if let rem = memo.reminderAt {
                                                Text("· 提醒 \(LuminaFormat.reminderDateTime(fromMs: rem))")
                                                    .font(.system(size: 11).monospacedDigit()).foregroundColor(p.primary)
                                            }
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editing = memo; showEditor = true } label: { Label("编辑", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteMemo(memo.id) } label: { Label("删除", systemImage: "trash") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("备忘录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = nil; showEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { m in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(m.tag).font(.system(size: 12, weight: .semibold)).foregroundColor(p.primary)
                                .padding(.horizontal, 10).padding(.vertical, 4).background(p.primarySoft).clipShape(Capsule())
                            Spacer()
                            Text(LuminaFormat.dotDateHour(fromMs: m.updatedAt)).font(.system(size: 12).monospacedDigit()).foregroundColor(p.textMuted)
                        }
                        Text(m.content.isEmpty ? "（无正文内容）" : m.content)
                            .font(.system(size: 15)).foregroundColor(p.textPrimary)
                    }
                    .padding(20)
                }
                .navigationTitle(m.title.isEmpty ? "备忘详情" : m.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("删除", role: .destructive) { viewing = nil; store.deleteMemo(m.id) }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("编辑") { viewing = nil; editing = m; showEditor = true }.fontWeight(.bold)
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showEditor) { MemoEditorSheet(editing: editing) }
    }
}

private struct MemoEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: MemoItem?

    @State private var title = ""
    @State private var content = ""
    @State private var tag = "随记"
    @State private var isPinned = false
    @State private var enableReminder = false
    @State private var reminderDate = Date().addingTimeInterval(3600)

    private let tags = ["随记", "待办", "灵感", "购物", "工作"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("标题（选填）", text: $title)
                Picker("标签", selection: $tag) {
                    ForEach(tags, id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                TextEditor(text: $content).frame(minHeight: 140)
                Toggle("置顶", isOn: $isPinned)
                Toggle("开启精准时间提醒", isOn: $enableReminder)
                if enableReminder {
                    DatePicker("提醒时间", selection: $reminderDate, displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(editing != nil ? "编辑备忘录" : "新建备忘录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        let row = MemoItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            content: content,
                            tag: tag,
                            colorHex: editing?.colorHex ?? "#FFFDF8",
                            isPinned: isPinned ? 1 : 0,
                            reminderAt: enableReminder ? reminderDate.ms : nil,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveMemo(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if let e = editing {
                    title = e.title; content = e.content; tag = e.tag; isPinned = e.isPinned == 1
                    if let r = e.reminderAt { enableReminder = true; reminderDate = Date(ms: r) }
                }
            }
        }
    }
}

import SwiftUI
import PhotosUI
import UIKit

// MARK: - iOS 专属 0：长按「+」0.5 秒时的悬浮按住说话波纹面板

struct VoiceHoldListeningOverlay: View {
    let transcript: String
    let audioLevel: Double
    let isCancelling: Bool
    let palette: LuminaPalette

    private let barSeeds: [Double] = [0.42, 0.72, 1.0, 0.85, 0.58, 0.92, 0.65, 0.38]

    var body: some View {
        let accent = isCancelling ? palette.expense : palette.primary
        ZStack {
            Color.black.opacity(0.26)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 16) {
                Spacer()

                VStack(spacing: 14) {
                    HStack(spacing: 5) {
                        ForEach(Array(barSeeds.enumerated()), id: \.offset) { _, seed in
                            let h = max(8.0, 10.0 + audioLevel * 32.0 * seed)
                            Capsule()
                                .fill(accent)
                                .frame(width: 4.5, height: CGFloat(h))
                        }
                    }
                    .frame(height: 44)
                    .animation(.easeOut(duration: 0.08), value: audioLevel)

                    Text(isCancelling ? "松开手指，取消语音记账" : (transcript.isEmpty ? "正在聆听，请直接说出账单..." : transcript))
                        .font(.system(size: transcript.isEmpty || isCancelling ? 15 : 17, weight: .bold))
                        .foregroundColor(isCancelling ? palette.expense : palette.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 8)

                    Text(isCancelling ? "已进入取消区域" : "例如：“吃饭花费二十元”“打车35.5待报销”")
                        .font(.system(size: 12))
                        .foregroundColor(palette.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
                .frame(maxWidth: 310)
                .background(Color.white.opacity(0.96))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(accent.opacity(0.28), lineWidth: 1.2)
                )
                .shadow(color: Color.black.opacity(0.14), radius: 22, y: 10)

                HStack(spacing: 6) {
                    Image(systemName: isCancelling ? "xmark.circle.fill" : "mic.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(isCancelling ? "松开取消" : "松开完成识别 · 上滑取消")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(accent)
                .clipShape(Capsule())
                .shadow(color: accent.opacity(0.32), radius: 10, y: 4)
                .padding(.bottom, 108)
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - iOS 专属 1：长按「+」0.5 秒语音识别 / 一句话智能记账确认面板

struct SmartTextBookkeepSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let initialText: String

    @State private var inputText: String = ""
    @State private var overrideType: TransactionType? = nil
    @State private var overrideCategoryId: String? = nil
    @State private var overrideAccountId: String? = nil
    @State private var overrideReimbursable: Bool? = nil
    @State private var overrideExclude: Bool? = nil
    @FocusState private var isFieldFocused: Bool

    @StateObject private var sheetVoice = VoiceSpeechRecognizer()
    @State private var isHoldingSheetVoice: Bool = false
    @GestureState private var isSheetVoiceTouchActive: Bool = false
    @State private var voiceNotice: String? = nil

    init(initialText: String = "") {
        self.initialText = initialText
    }

    private let examples = [
        "吃饭花费20",
        "喝霸王茶姬二十二元",
        "昨天打车35.5待报销",
        "发工资8500"
    ]

    private var parsed: ParsedSmartBookkeeping {
        SmartBookkeepingParser.parse(
            sentence: inputText,
            categories: store.snapshot.categories,
            accounts: store.snapshot.accounts
        )
    }

    private var effectiveType: TransactionType {
        overrideType ?? parsed.txType
    }

    private var availableCategories: [Category] {
        store.snapshot.categories.filter { $0.enabled && $0.kind == effectiveType.rawValue }
    }

    private var selectedCategory: Category? {
        if let cid = overrideCategoryId, let hit = availableCategories.first(where: { $0.id == cid }) {
            return hit
        }
        if let matched = parsed.matchedCategory, matched.kind == effectiveType.rawValue {
            return matched
        }
        return availableCategories.first
    }

    private var selectedAccount: Account? {
        if let aid = overrideAccountId, let hit = store.snapshot.accounts.first(where: { $0.id == aid }) {
            return hit
        }
        return parsed.matchedAccount ?? store.snapshot.accounts.first
    }

    private var isReimbursable: Bool { overrideReimbursable ?? parsed.isReimbursable }
    private var isExcluded: Bool { overrideExclude ?? parsed.excludeFromStats }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        inputCard(palette: p)
                        exampleChipsRow(palette: p)
                        parsedPreviewCard(palette: p)
                        categoryPickerRow(palette: p)
                        submitButton(palette: p)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("语音 / 一句话智能记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") {
                        sheetVoice.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear {
                let cleanInit = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanInit.isEmpty && inputText.isEmpty {
                    inputText = cleanInit
                } else if cleanInit.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        isFieldFocused = true
                    }
                }
            }
            .onDisappear {
                sheetVoice.cancel()
            }
            .onChange(of: sheetVoice.transcript) { text in
                let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    inputText = clean
                }
            }
            .onChange(of: inputText) { _ in
                overrideCategoryId = nil
                overrideType = nil
                overrideReimbursable = nil
                overrideExclude = nil
            }
        }
        .presentationDetents([.large])
    }

    private func inputCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(p.primary)
                    Text("语音识别文字（可编辑微调，或按住下方重说）")
                        .font(.system(size: 12))
                        .foregroundColor(p.textMuted)
                }
                TextField("如：吃饭花费20 / 吃饭花费二十元 / 昨天打车35待报销", text: $inputText, axis: .vertical)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(p.textPrimary)
                    .lineLimit(2...4)
                    .focused($isFieldFocused)
                    .padding(12)
                    .background(p.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                sheetHoldToSpeakBar(palette: p)

                if let msg = voiceNotice, !msg.isEmpty {
                    Text(msg)
                        .font(.system(size: 11.5))
                        .foregroundColor(p.expense)
                }
            }
        }
    }

    private func sheetHoldToSpeakBar(palette p: LuminaPalette) -> some View {
        let active = isHoldingSheetVoice || sheetVoice.isListening
        return HStack(spacing: 8) {
            Image(systemName: active ? "waveform" : "mic.fill")
                .font(.system(size: 14, weight: .bold))
            Text(active ? "正在聆听，松开结束识别..." : "按住说话（自动转文字并解析）")
                .font(.system(size: 13.5, weight: .semibold))
        }
        .foregroundColor(active ? .white : p.primary)
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .background(active ? p.primary : p.primarySoft)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isSheetVoiceTouchActive) { _, state, _ in
                    state = true
                }
                .onChanged { _ in
                    guard !isHoldingSheetVoice else { return }
                    isFieldFocused = false
                    isHoldingSheetVoice = true
                    voiceNotice = nil
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    sheetVoice.startHoldToTalk { outcome in
                        switch outcome {
                        case .started:
                            break
                        case .requestedPermission:
                            isHoldingSheetVoice = false
                            voiceNotice = "语音权限已开启，请再次按住说话"
                        case .denied(let msg), .failed(let msg):
                            isHoldingSheetVoice = false
                            voiceNotice = msg
                        }
                    }
                }
                .onEnded { _ in
                    guard isHoldingSheetVoice else { return }
                    isHoldingSheetVoice = false
                    sheetVoice.stopAndFinalize { finalText in
                        if !finalText.isEmpty {
                            inputText = finalText
                        }
                    }
                }
        )
        .onChange(of: isSheetVoiceTouchActive) { active in
            if !active {
                DispatchQueue.main.async {
                    if isHoldingSheetVoice {
                        isHoldingSheetVoice = false
                        sheetVoice.cancel()
                    }
                }
            }
        }
    }

    private func exampleChipsRow(palette p: LuminaPalette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(examples, id: \.self) { ex in
                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        inputText = ex
                    } label: {
                        Text(ex)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(p.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(p.surface)
                            .overlay(Capsule().stroke(p.cardBorder, lineWidth: 0.8))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func parsedPreviewCard(palette p: LuminaPalette) -> some View {
        let amtColor = effectiveType == .income ? p.income : p.expense
        return LuminaCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("实时解析结果")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(p.textMuted)
                    Spacer()
                    HStack(spacing: 6) {
                        typeTogglePill("支出", type: .expense, palette: p)
                        typeTogglePill("收入", type: .income, palette: p)
                    }
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(parsed.amountCents > 0 ? LuminaFormat.yuan(parsed.amountCents) : "¥0.00")
                        .font(.system(size: 30, weight: .bold).monospacedDigit())
                        .foregroundColor(parsed.amountCents > 0 ? amtColor : p.textMuted)
                    Spacer()
                    if let cat = selectedCategory {
                        HStack(spacing: 6) {
                            CategoryIconBadge(iconKey: cat.iconKey, color: Color(hex: cat.colorHex), size: 30)
                            Text(cat.name)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.textPrimary)
                        }
                    }
                }

                Divider().overlay(p.cardBorder)

                HStack(spacing: 8) {
                    miniTag(parsed.dateLabel, fg: p.primary, bg: p.primarySoft)
                    if let acc = selectedAccount {
                        miniTag(acc.name, fg: p.textSecondary, bg: p.surfaceElevated)
                    }
                    Spacer()
                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        overrideReimbursable = !isReimbursable
                    } label: {
                        miniTag(isReimbursable ? "待报销 ✓" : "报销", fg: isReimbursable ? Color(hex: "#D97706") : p.textMuted, bg: isReimbursable ? Color(hex: "#FEF3C7") : p.surfaceElevated)
                    }.buttonStyle(.plain)

                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        overrideExclude = !isExcluded
                    } label: {
                        miniTag(isExcluded ? "不入账 ✓" : "不入账", fg: isExcluded ? Color(hex: "#475569") : p.textMuted, bg: isExcluded ? Color(hex: "#E2E8F0") : p.surfaceElevated)
                    }.buttonStyle(.plain)
                }

                if !parsed.note.isEmpty {
                    Text("备注：\(parsed.note)")
                        .font(.system(size: 12.5))
                        .foregroundColor(p.textSecondary)
                        .lineLimit(2)
                }
            }
        }
    }

    private func categoryPickerRow(palette p: LuminaPalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("自动匹配你的分类（可点选微调）")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(p.textMuted)
                .padding(.horizontal, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableCategories) { cat in
                        let isSel = selectedCategory?.id == cat.id
                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            overrideCategoryId = cat.id
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: CategoryIconLibrary.symbol(for: cat.iconKey))
                                    .font(.system(size: 12, weight: .semibold))
                                Text(cat.name)
                                    .font(.system(size: 12.5, weight: isSel ? .bold : .medium))
                            }
                            .foregroundColor(isSel ? .white : p.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(isSel ? p.primary : p.surface)
                            .overlay(Capsule().stroke(isSel ? p.primary : p.cardBorder, lineWidth: 0.8))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func submitButton(palette p: LuminaPalette) -> some View {
        let canSave = parsed.amountCents > 0 && selectedAccount != nil
        return Button {
            guard let acc = selectedAccount, parsed.amountCents > 0 else { return }
            HapticManager.confirm(enabled: store.hapticEnabled)
            let tx = LedgerTransaction(
                id: "",
                ledgerId: store.activeLedgerId,
                type: effectiveType.rawValue,
                amountCents: parsed.amountCents,
                feeCents: 0,
                categoryId: selectedCategory?.id,
                accountId: acc.id,
                targetAccountId: nil,
                occurredAt: parsed.occurredAtMs,
                note: parsed.note,
                recurringRuleId: nil,
                isReimbursable: isReimbursable ? 1 : 0,
                excludeFromStats: isExcluded ? 1 : 0
            )
            store.saveTransaction(tx)
            dismiss()
        } label: {
            Text(canSave ? "一键记入\(effectiveType.label) \(LuminaFormat.yuan(parsed.amountCents))" : "请输入包含金额的句子")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(canSave ? p.primary : p.textMuted.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .disabled(!canSave)
        .buttonStyle(.plain)
    }

    private func typeTogglePill(_ title: String, type: TransactionType, palette p: LuminaPalette) -> some View {
        let active = effectiveType == type
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            overrideType = type
            overrideCategoryId = nil
        } label: {
            Text(title)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : p.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(active ? (type == .income ? p.income : p.expense) : p.surfaceElevated)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func miniTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(bg)
            .clipShape(Capsule())
    }
}

// MARK: - iOS 专属 2：截屏识别屏幕数字一键记账弹窗（配合轻点背面 / 付款自动化）

struct ScreenshotOCRBookkeepSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let initialPayload: PendingOCRAmountPayload?

    @State private var candidates: [Double] = []
    @State private var selectedAmountText: String = ""
    @State private var txType: TransactionType = .expense
    @State private var selectedCategoryId: String = ""
    @State private var selectedAccountId: String = ""
    @State private var noteText: String = ""
    @State private var isReimbursable: Bool = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var isRecognizing: Bool = false

    private var availableCategories: [Category] {
        store.snapshot.categories.filter { $0.enabled && $0.kind == txType.rawValue }
    }

    private var amountCents: Int64 {
        LuminaFormat.parseExpressionToCents(selectedAmountText)
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        ocrCandidatesCard(palette: p)
                        typeAndNoteCard(palette: p)
                        categoryGridCard(palette: p)
                        confirmSaveButton(palette: p)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("截屏识数一键记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭") { dismiss() } }
            }
            .onAppear { applyInitialPayload() }
            .onChange(of: pickerItem) { item in
                guard let item else { return }
                Task {
                    isRecognizing = true
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let result = await ScreenshotAmountOCR.recognize(imageData: data)
                        applyOCRResult(result)
                    }
                    isRecognizing = false
                }
            }
        }
    }

    private func applyInitialPayload() {
        if selectedAccountId.isEmpty {
            selectedAccountId = store.snapshot.accounts.first?.id ?? ""
        }
        if let payload = initialPayload {
            applyOCRResult(payload)
        } else {
            ensureDefaultCategory()
        }
    }

    private func applyOCRResult(_ payload: PendingOCRAmountPayload) {
        candidates = payload.candidates
        if let first = payload.candidates.first {
            selectedAmountText = formatDoubleAmount(first)
        }
        if !payload.suggestedNote.isEmpty {
            noteText = payload.suggestedNote
            let parsed = SmartBookkeepingParser.parse(
                sentence: payload.suggestedNote,
                categories: store.snapshot.categories,
                accounts: store.snapshot.accounts
            )
            txType = parsed.txType
            if let catId = parsed.matchedCategory?.id {
                selectedCategoryId = catId
            }
        }
        ensureDefaultCategory()
    }

    private func ensureDefaultCategory() {
        if availableCategories.first(where: { $0.id == selectedCategoryId }) == nil {
            selectedCategoryId = availableCategories.first?.id ?? ""
        }
    }

    private func formatDoubleAmount(_ val: Double) -> String {
        if val.truncatingRemainder(dividingBy: 1.0) == 0 {
            return String(format: "%.0f", val)
        }
        return String(format: "%.2f", val)
    }

    private func ocrCandidatesCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 15) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("1. 点选截屏识别出的数字")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Spacer()
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 12))
                            Text(isRecognizing ? "识别中..." : "选截图识别").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(p.primary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(p.primarySoft)
                        .clipShape(Capsule())
                    }
                }

                if isRecognizing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在本地识别截图中的金额数字...").font(.system(size: 12.5)).foregroundColor(p.textMuted)
                    }
                    .padding(.vertical, 6)
                } else if candidates.isEmpty {
                    Text("暂未收到截屏数字，可点右上角「选截图识别」或直接输入金额，也支持通过快捷指令自动截屏传入。")
                        .font(.system(size: 12))
                        .foregroundColor(p.textMuted)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(candidates, id: \.self) { val in
                                let txt = formatDoubleAmount(val)
                                let sel = selectedAmountText == txt
                                Button {
                                    HapticManager.keyTap(enabled: store.hapticEnabled)
                                    selectedAmountText = txt
                                } label: {
                                    Text("¥\(txt)")
                                        .font(.system(size: 16, weight: .bold).monospacedDigit())
                                        .foregroundColor(sel ? .white : p.textPrimary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(sel ? p.primary : p.surfaceElevated)
                                        .overlay(Capsule().stroke(sel ? p.primary : p.cardBorder, lineWidth: 1))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Text("¥").font(.system(size: 22, weight: .bold)).foregroundColor(p.primary)
                    TextField("或手动微调金额", text: $selectedAmountText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 24, weight: .bold).monospacedDigit())
                        .foregroundColor(p.textPrimary)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(p.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func typeAndNoteCard(palette p: LuminaPalette) -> some View {
        LuminaCard(cornerRadius: 20, padding: 15) {
            VStack(alignment: .leading, spacing: 11) {
                Text("2. 选择支出 / 收入与备注")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(p.textPrimary)

                HStack(spacing: 10) {
                    typeButton("支出", target: .expense, color: p.expense, palette: p)
                    typeButton("收入", target: .income, color: p.income, palette: p)
                }

                HStack(spacing: 8) {
                    TextField("备注（如商户名/商品）", text: $noteText)
                        .font(.system(size: 14))
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(p.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        isReimbursable.toggle()
                    } label: {
                        Text(isReimbursable ? "待报销 ✓" : "报销")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(isReimbursable ? Color(hex: "#D97706") : p.textSecondary)
                            .padding(.horizontal, 11).padding(.vertical, 9)
                            .background(isReimbursable ? Color(hex: "#FEF3C7") : p.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                if store.snapshot.accounts.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.snapshot.accounts) { acc in
                                let sel = selectedAccountId == acc.id
                                Button { selectedAccountId = acc.id } label: {
                                    Text(acc.name)
                                        .font(.system(size: 12, weight: sel ? .bold : .medium))
                                        .foregroundColor(sel ? p.primary : p.textSecondary)
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(sel ? p.primarySoft : p.surfaceElevated)
                                        .clipShape(Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func categoryGridCard(palette p: LuminaPalette) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        return LuminaCard(cornerRadius: 20, padding: 15) {
            VStack(alignment: .leading, spacing: 11) {
                Text("3. 选择类别一键记账")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(p.textPrimary)

                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(availableCategories) { cat in
                        let sel = selectedCategoryId == cat.id
                        Button {
                            HapticManager.keyTap(enabled: store.hapticEnabled)
                            selectedCategoryId = cat.id
                        } label: {
                            VStack(spacing: 5) {
                                CategoryIconBadge(
                                    iconKey: cat.iconKey,
                                    color: sel ? p.primary : Color(hex: cat.colorHex),
                                    size: 38
                                )
                                Text(cat.name)
                                    .font(.system(size: 11.5, weight: sel ? .bold : .medium))
                                    .foregroundColor(sel ? p.primary : p.textPrimary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(sel ? p.primarySoft : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func confirmSaveButton(palette p: LuminaPalette) -> some View {
        let canSave = amountCents > 0 && !selectedAccountId.isEmpty
        return Button {
            guard canSave else { return }
            HapticManager.confirm(enabled: store.hapticEnabled)
            let tx = LedgerTransaction(
                id: "",
                ledgerId: store.activeLedgerId,
                type: txType.rawValue,
                amountCents: amountCents,
                feeCents: 0,
                categoryId: selectedCategoryId.nilIfBlank,
                accountId: selectedAccountId,
                targetAccountId: nil,
                occurredAt: Date.nowMs,
                note: noteText.trimmingCharacters(in: .whitespaces),
                recurringRuleId: nil,
                isReimbursable: isReimbursable ? 1 : 0,
                excludeFromStats: 0
            )
            store.saveTransaction(tx)
            dismiss()
        } label: {
            Text(canSave ? "一键记入\(txType.label) \(LuminaFormat.yuan(amountCents))" : "请先选择或输入金额")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(canSave ? p.primary : p.textMuted.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .disabled(!canSave)
        .buttonStyle(.plain)
    }

    private func typeButton(_ title: String, target: TransactionType, color: Color, palette p: LuminaPalette) -> some View {
        let active = txType == target
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            txType = target
            ensureDefaultCategory()
        } label: {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(active ? .white : p.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(active ? color : p.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - iOS 专属 3：快捷指令、轻点背面 & 桌面小组件配置指引

struct ShortcutsGuideSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onTrySmartText: () -> Void
    let onTryScreenshotOCR: () -> Void

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            LuminaBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        guideCard(
                            symbol: "mic.fill",
                            tint: p.primary,
                            title: "长按底部「+」0.5 秒 · 语音智能记账",
                            steps: [
                                "单击「+」保持原有手动记账；按住底部「+」按钮 0.5 秒直接进入按住说话模式。",
                                "直接说出消费内容，如「吃饭花费二十元」「昨天打车35.5待报销」。",
                                "松开手指自动将语音转为文字，并解析金额、收支类型与你的自定义分类，一键入账。"
                            ]
                        )

                        guideCard(
                            symbol: "hand.tap.fill",
                            tint: Color(hex: "#16A37A"),
                            title: "轻点背面两下 → 截屏识别金额一键记账",
                            steps: [
                                "打开 iPhone「快捷指令」App，点右上角「+」新建快捷指令。",
                                "添加操作 1：搜索并添加「截取屏幕」。",
                                "添加操作 2：搜索 Heynote → 选择「截屏识别金额记账」，输入选「截屏」。",
                                "打开系统「设置 → 辅助功能 → 触控 → 轻点背面 → 轻点两下」，选择刚建好的快捷指令即可。"
                            ]
                        )

                        guideCard(
                            symbol: "bolt.circle.fill",
                            tint: Color(hex: "#D97706"),
                            title: "付款后自动弹窗记账（自动化）",
                            steps: [
                                "在「快捷指令」底部切到「自动化」→ 新建个人自动化 → 选择「App」。",
                                "勾选微信 / 支付宝，选择「已关闭」或「已打开」并选「立即运行」。",
                                "动作选择「截取屏幕」+「Heynote 截屏识别金额记账」，付完款自动弹窗选数字记账。"
                            ]
                        )

                        guideCard(
                            symbol: "square.grid.2x2.fill",
                            tint: Color(hex: "#5A8BE8"),
                            title: "桌面 & 锁屏小组件（WidgetKit）",
                            steps: [
                                "长按主屏幕空白处点左上角「+」，搜索「Heynote」添加小号/中号收支与预算组件。",
                                "锁屏界面自定义也可添加圆形/矩形小组件，实时查看本月支出、预算剩余与置顶纪念日倒计时。"
                            ]
                        )

                        HStack(spacing: 10) {
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { onTrySmartText() }
                            } label: {
                                Text("体验一句话记账")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(p.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(p.primarySoft)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }.buttonStyle(.plain)

                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { onTryScreenshotOCR() }
                            } label: {
                                Text("体验截屏识数记账")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(p.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("iOS 快捷记账与小组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }

    private func guideCard(symbol: String, tint: Color, title: String, steps: [String]) -> some View {
        let p = store.themeStyle.palette
        return LuminaCard(cornerRadius: 20, padding: 15) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(tint)
                        .frame(width: 28, height: 28)
                        .background(tint.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text(title)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(p.textPrimary)
                }
                ForEach(Array(steps.enumerated()), id: \.offset) { idx, line in
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(idx + 1).")
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundColor(tint)
                        Text(line)
                            .font(.system(size: 12.5))
                            .foregroundColor(p.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

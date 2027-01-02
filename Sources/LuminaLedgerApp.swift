import SwiftUI

enum MainTabItem: Int, CaseIterable {
    case home = 0
    case stats = 1
    case apps = 2
    case mine = 3

    var title: String {
        switch self {
        case .home: return "首页"
        case .stats: return "统计"
        case .apps: return "应用"
        case .mine: return "我的"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .stats: return "chart.bar.fill"
        case .apps: return "square.grid.2x2.fill"
        case .mine: return "person.fill"
        }
    }
}

private struct QuickAddTarget: Identifiable {
    let id = UUID()
    let editingTx: LedgerTransaction?
    let initialType: TransactionType
    let initialDate: Date?
    let preferMilkTea: Bool
}

private struct SmartTextTarget: Identifiable {
    let id = UUID()
    let initialText: String
}

private struct ScreenshotOCRTarget: Identifiable {
    let id = UUID()
    let payload: PendingOCRAmountPayload?
}

@main
struct LuminaLedgerApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(store)
                .preferredColorScheme(.light)
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        store.onAppForeground()
                    }
                }
        }
    }
}

private struct RootContainerView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSplash = true
    @State private var currentTab: MainTabItem = .home
    @State private var appsPath: [AppHubRoute] = []

    @State private var quickAddTarget: QuickAddTarget? = nil
    @State private var showLedgersSheet = false
    @State private var smartTextTarget: SmartTextTarget? = nil
    @State private var screenshotOCRTarget: ScreenshotOCRTarget? = nil
    @Environment(\.scenePhase) private var scenePhase

    // Center "+" button press state: short tap (<0.5s) -> Manual QuickAdd, hold >=0.5s -> Hold-to-Talk Voice Bookkeeping
    @StateObject private var voiceRecognizer = VoiceSpeechRecognizer()
    @State private var isPressingPlus = false
    @State private var didEnterVoiceHold = false
    @State private var voiceCancelZone = false
    @State private var plusPressStartY: CGFloat = 0
    @State private var plusHoldTimer: Task<Void, Never>? = nil
    @GestureState private var isPlusTouchActive = false

    private var shouldHideBottomDock: Bool {
        currentTab == .apps && !appsPath.isEmpty
    }

    var body: some View {
        let p = store.themeStyle.palette
        ZStack {
            if !store.isLoggedIn {
                AuthView()
            } else {
                ZStack(alignment: .bottom) {
                    tabContent

                    // Bottom 5-Slot Floating Dock: 进入应用子页面时自动隐藏，避免误触
                    if !shouldHideBottomDock {
                        floatingBottomDock
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.2), value: shouldHideBottomDock)
                .fullScreenCover(isPresented: $showLedgersSheet) {
                    LedgersAndFriendsView(initialTab: 0)
                }
                .sheet(item: $quickAddTarget) { target in
                    QuickAddTransactionView(
                        editingTx: target.editingTx,
                        initialType: target.initialType,
                        initialDate: target.initialDate,
                        preferMilkTeaCategory: target.preferMilkTea
                    )
                }
                .sheet(item: $smartTextTarget) { target in
                    SmartTextBookkeepSheet(initialText: target.initialText)
                }
                .sheet(item: $screenshotOCRTarget) { target in
                    ScreenshotOCRBookkeepSheet(initialPayload: target.payload)
                }
            }

            if didEnterVoiceHold {
                VoiceHoldListeningOverlay(
                    transcript: voiceRecognizer.transcript,
                    audioLevel: voiceRecognizer.audioLevel,
                    isCancelling: voiceCancelZone,
                    palette: p
                )
                .zIndex(85)
            }

            if let milestone = store.savingsMilestoneEvent {
                SavingsMilestoneConfettiOverlay(
                    event: milestone,
                    hapticEnabled: store.hapticEnabled,
                    palette: p,
                    onDismiss: { store.clearSavingsMilestone() }
                )
                .zIndex(90)
            }

            if store.isSyncing {
                VStack {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(p.primary)
                    Spacer()
                }
                .ignoresSafeArea(edges: .horizontal)
            }

            if let toast = store.banner {
                toastOverlay(toast)
            }

            if showSplash {
                splashOverlay
                    .transition(.opacity)
                    .zIndex(99)
            }
        }
        .animation(.easeOut(duration: 0.25), value: store.banner)
        .animation(.easeOut(duration: 0.35), value: showSplash)
        .task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            showSplash = false
            checkPendingScreenshotOCR()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                checkPendingScreenshotOCR()
            } else if didEnterVoiceHold || isPressingPlus {
                abortVoiceHold()
            }
        }
        .onChange(of: isPlusTouchActive) { active in
            if !active {
                DispatchQueue.main.async {
                    if isPressingPlus || didEnterVoiceHold {
                        finishPlusTouch(cancelledBySystem: true)
                    }
                }
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    private func checkPendingScreenshotOCR() {
        guard store.isLoggedIn else { return }
        if let pending = WidgetSharedBridge.consumePendingOCR() {
            screenshotOCRTarget = ScreenshotOCRTarget(payload: pending)
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard store.isLoggedIn, url.scheme?.lowercased() == "heynote" else { return }
        switch url.host?.lowercased() ?? "" {
        case "quickadd":
            quickAddTarget = QuickAddTarget(editingTx: nil, initialType: .expense, initialDate: nil, preferMilkTea: false)
        case "smart-text":
            smartTextTarget = SmartTextTarget(initialText: "")
        case "screenshot-ocr":
            screenshotOCRTarget = ScreenshotOCRTarget(payload: WidgetSharedBridge.consumePendingOCR())
        default:
            break
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch currentTab {
        case .home:
            HomeView(
                onEditTransaction: { tx in
                    quickAddTarget = QuickAddTarget(editingTx: tx, initialType: tx.txType, initialDate: nil, preferMilkTea: false)
                },
                onNavigateToStats: { currentTab = .stats },
                onOpenLedgersManager: { showLedgersSheet = true }
            )
        case .stats:
            PlanningView(
                onEditTransaction: { tx in
                    quickAddTarget = QuickAddTarget(editingTx: tx, initialType: tx.txType, initialDate: nil, preferMilkTea: false)
                }
            )
        case .apps:
            AppsHubView(path: $appsPath)
        case .mine:
            MineView(
                onQuickAdd: { date, isMilkTea in
                    quickAddTarget = QuickAddTarget(editingTx: nil, initialType: .expense, initialDate: date, preferMilkTea: isMilkTea)
                },
                onEditTransaction: { tx in
                    quickAddTarget = QuickAddTarget(editingTx: tx, initialType: tx.txType, initialDate: nil, preferMilkTea: false)
                },
                onNavigateToBudgets: { currentTab = .stats },
                onOpenSmartText: { smartTextTarget = SmartTextTarget(initialText: "") },
                onOpenScreenshotOCR: {
                    screenshotOCRTarget = ScreenshotOCRTarget(payload: nil)
                }
            )
        }
    }

    private func toastOverlay(_ toast: ToastBannerItem) -> some View {
        let p = store.themeStyle.palette
        return VStack {
            HStack(spacing: 8) {
                Image(systemName: toast.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundColor(toast.isError ? p.expense : p.primary)
                Text(toast.message)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(p.textPrimary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.96))
            .clipShape(Capsule())
            .overlay(Capsule().stroke((toast.isError ? p.expense : p.primary).opacity(0.25), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.10), radius: 12, y: 6)
            .padding(.top, 10)
            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var splashOverlay: some View {
        let p = store.themeStyle.palette
        return LuminaBackdrop {
            VStack(spacing: 16) {
                Image("AppLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 108, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: p.primary.opacity(0.24), radius: 18, y: 10)
                Text("Heynote").font(.system(size: 26, weight: .bold)).foregroundColor(p.textPrimary)
                Text("随手一记，记录生活").font(.system(size: 13.5)).foregroundColor(p.textMuted)
            }
        }
    }

    private var floatingBottomDock: some View {
        let p = store.themeStyle.palette
        return HStack(spacing: 0) {
            dockButton(.home)
            dockButton(.stats)

            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: didEnterVoiceHold
                                ? (voiceCancelZone ? [p.expense, p.expense] : [p.primary, p.primaryLight])
                                : [p.primaryLight, p.primary],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .shadow(color: (voiceCancelZone ? p.expense : p.primary).opacity(0.32), radius: 10, y: 5)
                Image(systemName: didEnterVoiceHold ? (voiceCancelZone ? "xmark" : "mic.fill") : "plus")
                    .font(.system(size: didEnterVoiceHold ? 21 : 23, weight: .bold))
                    .foregroundColor(.white)
            }
            .scaleEffect(didEnterVoiceHold ? 1.12 : (isPressingPlus ? 0.93 : 1.0))
            .animation(.easeOut(duration: 0.14), value: isPressingPlus)
            .animation(.easeOut(duration: 0.14), value: didEnterVoiceHold)
            .offset(y: -8)
            .contentShape(Circle())
            .gesture(plusButtonGesture)
            .frame(maxWidth: .infinity)

            dockButton(.apps)
            dockButton(.mine)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(
            p.surface.opacity(0.95)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(p.cardBorder, lineWidth: 0.9))
                .shadow(color: p.cardShadow.opacity(0.12), radius: 16, y: 6)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private var plusButtonGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isPlusTouchActive) { _, state, _ in
                state = true
            }
            .onChanged { value in
                if !isPressingPlus {
                    isPressingPlus = true
                    didEnterVoiceHold = false
                    voiceCancelZone = false
                    plusPressStartY = value.startLocation.y
                    plusHoldTimer?.cancel()
                    plusHoldTimer = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        guard !Task.isCancelled, isPressingPlus, !didEnterVoiceHold else { return }
                        beginVoiceHold()
                    }
                } else if didEnterVoiceHold {
                    let dragUp = plusPressStartY - value.location.y
                    let inCancel = dragUp > 70
                    if inCancel != voiceCancelZone {
                        voiceCancelZone = inCancel
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                    }
                } else {
                    let dist = hypot(value.translation.width, value.translation.height)
                    if dist > 48 {
                        plusHoldTimer?.cancel()
                        plusHoldTimer = nil
                    }
                }
            }
            .onEnded { value in
                let dist = hypot(value.translation.width, value.translation.height)
                finishPlusTouch(cancelledBySystem: false, releaseDistance: dist)
            }
    }

    private func beginVoiceHold() {
        didEnterVoiceHold = true
        voiceCancelZone = false
        HapticManager.confirm(enabled: store.hapticEnabled)
        voiceRecognizer.startHoldToTalk { outcome in
            switch outcome {
            case .started:
                break
            case .requestedPermission:
                abortVoiceHold()
                store.showToast("语音权限已授权，请再次长按「+」0.5秒开始说话")
            case .denied(let msg):
                abortVoiceHold()
                store.showToast(msg, isError: true)
            case .failed(let msg):
                abortVoiceHold()
                store.showToast(msg, isError: true)
            }
        }
    }

    private func abortVoiceHold() {
        plusHoldTimer?.cancel()
        plusHoldTimer = nil
        isPressingPlus = false
        didEnterVoiceHold = false
        voiceCancelZone = false
        voiceRecognizer.cancel()
    }

    private func finishPlusTouch(cancelledBySystem: Bool, releaseDistance: CGFloat = 0) {
        plusHoldTimer?.cancel()
        plusHoldTimer = nil
        let wasPressing = isPressingPlus
        let wasVoiceHold = didEnterVoiceHold
        let shouldCancel = voiceCancelZone || cancelledBySystem
        isPressingPlus = false
        didEnterVoiceHold = false
        voiceCancelZone = false

        guard wasPressing || wasVoiceHold else { return }

        if wasVoiceHold {
            if shouldCancel {
                voiceRecognizer.cancel()
                return
            }
            HapticManager.keyTap(enabled: store.hapticEnabled)
            voiceRecognizer.stopAndFinalize { finalText in
                let clean = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty {
                    store.showToast("未识别到语音内容，可重试或直接输入文字")
                }
                smartTextTarget = SmartTextTarget(initialText: clean)
            }
        } else if !cancelledBySystem && releaseDistance < 48 {
            // 单击（<0.5s）：保留并打开原来的手动记账页面
            HapticManager.keyTap(enabled: store.hapticEnabled)
            quickAddTarget = QuickAddTarget(editingTx: nil, initialType: .expense, initialDate: nil, preferMilkTea: false)
        }
    }

    private func dockButton(_ tab: MainTabItem) -> some View {
        let p = store.themeStyle.palette
        let active = currentTab == tab
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            if currentTab == .apps && tab == .apps {
                appsPath.removeAll()
            }
            currentTab = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 19, weight: active ? .bold : .regular))
                Text(tab.title)
                    .font(.system(size: 10.5, weight: active ? .bold : .medium))
            }
            .foregroundColor(active ? p.primary : p.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

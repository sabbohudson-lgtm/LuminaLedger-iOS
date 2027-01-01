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

    @State private var showQuickAdd = false
    @State private var editingTx: LedgerTransaction? = nil
    @State private var quickAddDate: Date? = nil
    @State private var quickAddMilkTea = false
    @State private var showLedgersSheet = false

    var body: some View {
        let p = store.themeStyle.palette
        ZStack {
            if !store.isLoggedIn {
                AuthView()
            } else {
                ZStack(alignment: .bottom) {
                    Group {
                        switch currentTab {
                        case .home:
                            HomeView(
                                onEditTransaction: { tx in
                                    editingTx = tx; quickAddDate = nil; quickAddMilkTea = false; showQuickAdd = true
                                },
                                onNavigateToStats: { currentTab = .stats },
                                onOpenLedgersManager: { showLedgersSheet = true }
                            )
                        case .stats:
                            PlanningView(
                                onEditTransaction: { tx in
                                    editingTx = tx; quickAddDate = nil; quickAddMilkTea = false; showQuickAdd = true
                                }
                            )
                        case .apps:
                            AppsHubView()
                        case .mine:
                            MineView(
                                onQuickAdd: { date, isMilkTea in
                                    editingTx = nil; quickAddDate = date; quickAddMilkTea = isMilkTea; showQuickAdd = true
                                },
                                onEditTransaction: { tx in
                                    editingTx = tx; quickAddDate = nil; quickAddMilkTea = false; showQuickAdd = true
                                },
                                onNavigateToBudgets: { currentTab = .stats }
                            )
                        }
                    }

                    // Bottom 5-Slot Floating Dock: 首页 / 统计 / + / 应用 / 我的
                    floatingBottomDock
                }
                .fullScreenCover(isPresented: $showLedgersSheet) {
                    LedgersAndFriendsView(initialTab: 0)
                }
                .sheet(isPresented: $showQuickAdd) {
                    QuickAddTransactionView(
                        editingTx: editingTx,
                        initialType: editingTx?.txType ?? .expense,
                        initialDate: quickAddDate,
                        preferMilkTeaCategory: quickAddMilkTea
                    )
                }
            }

            // Top Sync Thin Progress Bar
            if store.isSyncing {
                VStack {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(p.primary)
                    Spacer()
                }
                .ignoresSafeArea(edges: .horizontal)
            }

            // 0.5s Top Floating Pill Toast Banner
            if let toast = store.banner {
                VStack {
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

            // Launch Splash Overlay
            if showSplash {
                LuminaBackdrop {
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
                .transition(.opacity)
                .zIndex(99)
            }
        }
        .animation(.easeOut(duration: 0.25), value: store.banner)
        .animation(.easeOut(duration: 0.35), value: showSplash)
        .task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            showSplash = false
        }
    }

    private var floatingBottomDock: some View {
        let p = store.themeStyle.palette
        return HStack(spacing: 0) {
            dockButton(.home)
            dockButton(.stats)

            // Center Protruding '+' Button
            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                editingTx = nil
                quickAddDate = nil
                quickAddMilkTea = false
                showQuickAdd = true
            } label: {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 52, height: 52)
                        .shadow(color: p.primary.opacity(0.32), radius: 10, y: 5)
                    Image(systemName: "plus")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundColor(.white)
                }
                .offset(y: -8)
            }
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

    private func dockButton(_ tab: MainTabItem) -> some View {
        let p = store.themeStyle.palette
        let active = currentTab == tab
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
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

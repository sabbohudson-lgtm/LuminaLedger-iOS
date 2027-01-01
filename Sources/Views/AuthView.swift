import SwiftUI

struct AuthView: View {
    @EnvironmentObject var store: AppStore
    @State private var isRegister = false
    @State private var username = ""
    @State private var password = ""
    @State private var displayName = ""

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    Spacer().frame(height: 36)

                    Image("AppLogo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 82, height: 82)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: p.primary.opacity(0.22), radius: 14, y: 8)

                    VStack(spacing: 5) {
                        Text("Heynote")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(p.textPrimary)
                        Text("随手一记，记录生活")
                            .font(.system(size: 13.5))
                            .foregroundColor(p.textMuted)
                    }

                    LuminaCard(cornerRadius: 24, padding: 20) {
                        VStack(spacing: 16) {
                            HStack(spacing: 6) {
                                authSegment("登录账号", active: !isRegister) { isRegister = false }
                                authSegment("注册新账号", active: isRegister) { isRegister = true }
                            }
                            .padding(4)
                            .background(p.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                            VStack(alignment: .leading, spacing: 6) {
                                Text("账号").font(.system(size: 12.5, weight: .semibold)).foregroundColor(p.textSecondary)
                                TextField("请输入账号", text: $username)
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .onChange(of: username) { newVal in
                                        let up = newVal.uppercased()
                                        if up != newVal { username = up }
                                    }
                                    .padding(.horizontal, 14)
                                    .frame(height: 44)
                                    .background(p.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            if isRegister {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("昵称").font(.system(size: 12.5, weight: .semibold)).foregroundColor(p.textSecondary)
                                    TextField("怎么称呼你", text: $displayName)
                                        .padding(.horizontal, 14)
                                        .frame(height: 44)
                                        .background(p.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("密码").font(.system(size: 12.5, weight: .semibold)).foregroundColor(p.textSecondary)
                                SecureField("请输入密码（至少 6 位）", text: $password)
                                    .padding(.horizontal, 14)
                                    .frame(height: 44)
                                    .background(p.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            if let err = store.authError, !err.isEmpty {
                                Text(err)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(p.expense)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button {
                                HapticManager.keyTap(enabled: store.hapticEnabled)
                                Task {
                                    if isRegister {
                                        await store.register(username: username, password: password, displayName: displayName)
                                    } else {
                                        await store.login(username: username, password: password)
                                    }
                                }
                            } label: {
                                HStack {
                                    if store.isAuthLoading {
                                        ProgressView().tint(.white)
                                    } else {
                                        Text(isRegister ? "立即注册并开启" : "立即登录")
                                            .font(.system(size: 15.5, weight: .bold))
                                    }
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .leading, endPoint: .trailing)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .disabled(store.isAuthLoading)
                        }
                    }

                    if !store.savedAccounts.isEmpty {
                        LuminaCard(cornerRadius: 22, padding: 16) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("快捷切换历史账号")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(p.textSecondary)
                                ForEach(store.savedAccounts) { acc in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(acc.displayName)
                                                .font(.system(size: 14.5, weight: .semibold))
                                                .foregroundColor(p.textPrimary)
                                            Text("@\(acc.username.uppercased())")
                                                .font(.system(size: 11.5))
                                                .foregroundColor(p.textMuted)
                                        }
                                        Spacer()
                                        Button("一键登录") {
                                            Task { await store.switchToSavedAccount(acc) }
                                        }
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(p.primary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(p.primarySoft)
                                        .clipShape(Capsule())

                                        Button {
                                            store.removeSavedAccount(acc.userId)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(p.textMuted)
                                                .padding(6)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
        }
    }

    @ViewBuilder
    private func authSegment(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        let p = store.themeStyle.palette
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : p.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(active ? p.primary : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }
}

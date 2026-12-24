# 随手记（LuminaLedger）iOS 原生版

1:1 对齐 Android 全部功能与视觉风格，零第三方依赖（原生 SwiftUI + SQLite3 + iOS Taptic 触感 + 本地推送通知 + `https://ledger-api.biboke.cc.cd` 云端双向同步）。

## 3 步通过 GitHub Actions 云端免费编译 `.ipa`

1. 在 GitHub 上新建一个仓库（**私有 / 公开均可**，例如 `LuminaLedger-iOS`）。
2. 在本目录（`E:\程序与论文\LuminaLedger\ios-app`）打开终端，推送代码到你的仓库：
   ```powershell
   git init
   git add .
   git commit -m "Initial LuminaLedger iOS app"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<你的仓库名>.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库顶部的 **Actions** 页面，等待约 2 分钟构建完成后，点击运行记录底部的 **Artifacts → `LuminaLedger-iOS-unsigned-ipa`** 下载解压即可得到 `LuminaLedger-unsigned.ipa`。

## iPhone 安装方式
- **TrollStore（巨魔商店）**：直接用巨魔打开 `LuminaLedger-unsigned.ipa` 永久安装，无需签名。
- **Sideloadly / AltStore / SideStore / 爱思助手**：直接导入 `LuminaLedger-unsigned.ipa` 并使用你的 Apple ID 自签安装即可。
- **Mac + Xcode**：本地执行 `brew install xcodegen && xcodegen generate`，双击打开 `LuminaLedger.xcodeproj` 选真机运行即可。

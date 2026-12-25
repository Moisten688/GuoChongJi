# 果充记 (GuoChongJi) · 纯原生 SwiftUI iPhone 充电统计与电池体检 App

插上充电线直接弹出全屏原生 App（绝不跳转 Safari），自动读取 iPhone 真实实时电量与机身温度等级，统计每日/每周/每月充电时长与次数，并内置 Apple 官方 `Analytics-*.ips` 电池硬件体检日志解析器！

## 云端编译 `.ipa` 并装到 iPhone
1. 推送到 GitHub 公开仓库，`.github/workflows/build-ipa.yml` 会自动在免费 `macos-15-intel` 构建机上生成 `GuoChongJi.ipa`。
2. 在 Actions 底部 Artifacts 下载 `GuoChongJi-IPA` 解压得到 `GuoChongJi.ipa`。
3. 使用 Windows 电脑上的 **Sideloadly** 连线装入 iPhone，在手机「设置 → 通用 → VPN与设备管理」信任证书。
4. 在 iPhone「快捷指令 → 自动化 → 充电器」里只需放 1 个动作 **`打开 URL: guochongji://connect`**（断开时 `guochongji://disconnect`），以后插线直接秒弹原生 App！

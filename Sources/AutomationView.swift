import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct AutomationView: View {
    @ObservedObject var store: ChargeStore

    @State private var showJsonImporter = false
    @State private var showClearConfirm = false
    @State private var shareItem: IdentifiableURL? = nil

    private let connectURL = "guochongji://connect"
    private let disconnectURL = "guochongji://disconnect"
    private let connectWithLevelPrefix = "guochongji://connect?level="
    private let disconnectWithLevelPrefix = "guochongji://disconnect?level="
    private let connectWithNamePrefix = "guochongji://connect?name="
    private let disconnectWithNamePrefix = "guochongji://disconnect?name="

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 1. 自动同步手机名称配置（每次系统改名都会自动显示新名称！）
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("📱 自动跟随「你的手机名称」")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text(store.displayDeviceName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.green)
                                .lineLimit(1)
                        }

                        Text("苹果 iOS 16+ 限制 App 直接读取用户自定义手机名，但快捷指令拥有系统级读取权限！只需在充电自动化里加上「设备名称」，以后每次你在 设置→关于本机→名称 改名，插线时首页标题就会自动同步成最新名称：")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("1. 添加动作「获取设备详细信息」→ 选「设备名称」")
                            Text("2. 添加动作「URL 编码」→ 自动编码上面的「设备名称」")
                            Text("3. 添加动作「URL」→ 填入下方链接前缀，再在末尾插入「URL 编码的文本」")
                            Text("4. 添加动作「打开 URL」→ 打开上一步的 URL")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            Button {
                                UIPasteboard.general.string = connectWithNamePrefix
                                store.showToast("已复制插线前缀：\(connectWithNamePrefix)")
                            } label: {
                                Text("📋 复制插线带名称前缀")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(Color.blue)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            Button {
                                UIPasteboard.general.string = disconnectWithNamePrefix
                                store.showToast("已复制拔线前缀：\(disconnectWithNamePrefix)")
                            } label: {
                                Text("📋 复制拔线带名称前缀")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(Color(.tertiarySystemFill))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                    .padding(16)
                    .frostedTabCard(cornerRadius: 18)

                    // 2. 原生 App 专属极简快捷指令配置（含精准 1% 起始电量方案，绝不跳 Safari！）
                    VStack(alignment: .leading, spacing: 12) {
                        Text("⚡ 一插线直接弹出原生 App（绝不跳 Safari！）")
                            .font(.subheadline.weight(.bold))

                        Text("苹果 iOS 限制普通 App 读取电量按 5% 取整（例如实际 63% 时 App 只能读到 65%），但「快捷指令」可以读到精准 1% 真实电量！按下方方式把「电池电量」拼在链接后，起始/结束电量就会 100% 与状态栏一致：")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("✨ 推荐 · 精准 1% 电量配置（仅 2 个动作）：")
                                .font(.caption.weight(.bold))
                            Text("1. 添加动作「获取电池状态」")
                            Text("2. 添加动作「打开 URL」→ 粘贴下方前缀，紧接着插入上一步的「电池电量」变量")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            Button {
                                UIPasteboard.general.string = connectWithLevelPrefix
                                store.showToast("已复制精准插线前缀：\(connectWithLevelPrefix)")
                            } label: {
                                Text("📋 复制精准插线前缀")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(Color.green)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            Button {
                                UIPasteboard.general.string = disconnectWithLevelPrefix
                                store.showToast("已复制精准拔线前缀：\(disconnectWithLevelPrefix)")
                            } label: {
                                Text("📋 复制精准拔线前缀")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(Color(.tertiarySystemFill))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        urlCopyCard(
                            title: "① 极简版 · 充电器「已连接」直接填写：",
                            urlText: connectURL,
                            testLabel: "⚡ 模拟插线测试"
                        ) {
                            let cur = max(1, store.liveBatteryPercent)
                            if let u = URL(string: "guochongji://connect?level=\(cur)&test=1") {
                                store.handleIncomingURL(u)
                            }
                        }

                        urlCopyCard(
                            title: "② 极简版 · 充电器「已断开」直接填写：",
                            urlText: disconnectURL,
                            testLabel: "🔋 模拟拔线测试"
                        ) {
                            let cur = max(1, store.liveBatteryPercent)
                            if store.state.activeSession == nil {
                                _ = store.startCharge(levelOverride: max(1, cur - 10), source: "test", customStart: Date().addingTimeInterval(-18 * 60), isExactLevel: true)
                            }
                            if let u = URL(string: "guochongji://disconnect?level=\(cur)&test=1") {
                                store.handleIncomingURL(u)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("📋 1 分钟配置步骤：")
                                .font(.caption.weight(.bold))
                            Text("1. 打开 iPhone 自带「快捷指令」→ 底部「自动化」→ 右上角「+」→ 选「充电器」。")
                            Text("2. 勾选「已连接」+「立即运行」→ 下一步 → 新建空白自动化 → 按上面 2 步填精准链接（或直接「打开 URL」填 guochongji://connect）→ 完成！")
                            Text("3. 再新建一条「充电器 → 只勾已断开 → 立即运行」→ 同样配置 disconnect 链接 → 完成！")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frostedTabCard(cornerRadius: 18)

                    // 3. 偏好设置与防抖
                    VStack(alignment: .leading, spacing: 10) {
                        Text("偏好设置与防抖")
                            .font(.subheadline.weight(.bold))

                        Toggle("充电短断连防抖与自动续接（90秒内重连自动合并）", isOn: Binding(
                            get: { store.isAntiFlickerEnabled },
                            set: { store.setAntiFlickerMerge($0) }
                        ))
                        .font(.footnote)

                        Toggle("忽略 5 秒以内的极短误触充电", isOn: Binding(
                            get: { store.state.ignoreShortUnder5s },
                            set: { store.setIgnoreShort($0) }
                        ))
                        .font(.footnote)

                        Divider()

                        Button {
                            store.showThemePicker = true
                        } label: {
                            actionRowLabel("扉页画廊与 3D 电池配色（\(store.theme.preset.title)）")
                        }

                        Divider()

                        Button {
                            _ = store.mergeShortFragmentedSessions()
                        } label: {
                            actionRowLabel("一键合并已有历史短断连碎片记录")
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Text("📈 让 24 小时掉电曲线更密（可选）")
                                .font(.caption.weight(.bold))
                            Text("平时插拔充电、打开 App 和系统后台刷新都会自动采点；如果你想在特定电量自动补点，可在快捷指令建一条「电池电量降至 50% / 20% → 打开 URL」填入：guochongji://sample")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Button {
                                UIPasteboard.general.string = "guochongji://sample"
                                store.showToast("已复制：guochongji://sample")
                            } label: {
                                Text("📋 复制电量采点链接 guochongji://sample")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .padding(16)
                    .frostedTabCard(cornerRadius: 18)

                    // 3. 本地数据导出与备份
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("本地备份与导出")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text("共 \(store.state.sessions.count) 条记录")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            if let url = store.makeCSVExportURL() {
                                shareItem = IdentifiableURL(url: url)
                            } else {
                                store.showToast("导出充电 CSV 失败")
                            }
                        } label: {
                            actionRowLabel("📊 导出充电记录 CSV / Excel（含 mAh/功率）")
                        }

                        Divider()

                        Button {
                            if let url = store.makeDrainCSVExportURL() {
                                shareItem = IdentifiableURL(url: url)
                            } else {
                                store.showToast("导出掉电 CSV 失败")
                            }
                        } label: {
                            actionRowLabel("📉 导出掉电续航 CSV / Excel（含速率/待机）")
                        }

                        Divider()

                        Button {
                            if let url = store.makeJSONBackupURL() {
                                shareItem = IdentifiableURL(url: url)
                            } else {
                                store.showToast("导出 JSON 备份失败")
                            }
                        } label: {
                            actionRowLabel("📦 导出 JSON 完整备份")
                        }

                        Divider()

                        Button {
                            showJsonImporter = true
                        } label: {
                            actionRowLabel("📥 从 JSON 备份恢复")
                        }

                        Divider()

                        Button(role: .destructive) {
                            showClearConfirm = true
                        } label: {
                            HStack {
                                Text("🗑️ 清空全部充电记录")
                                    .font(.footnote.weight(.medium))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                    .frostedTabCard(cornerRadius: 18)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 96)
            }
            .background(AiryMangaTabBackground(assetName: store.subTabWatermarkAsset(for: 4)))
            .navigationTitle("设置")
            .alert("确定清空全部充电记录？", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("确定清空", role: .destructive) {
                    store.clearAllSessions()
                }
            } message: {
                Text("此操作会清除本机全部历史充电记录，建议先导出备份。")
            }
            .sheet(item: $shareItem) { item in
                ActivityShareSheet(items: [item.url])
            }
            .fileImporter(
                isPresented: $showJsonImporter,
                allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        let count = try store.importJSONBackup(from: data)
                        store.showToast("✅ 恢复成功！共导入 \(count) 条记录")
                    } catch {
                        store.showToast("恢复失败：\(error.localizedDescription)")
                    }
                case .failure(let err):
                    store.showToast("选择文件失败：\(err.localizedDescription)")
                }
            }
        }
    }

    private func urlCopyCard(title: String, urlText: String, testLabel: String, onTest: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.bold))
            Text(urlText)
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .foregroundStyle(.blue)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.string = urlText
                    store.showToast("已复制：\(urlText)")
                } label: {
                    Text("📋 复制链接")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Color.green)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                Button(action: onTest) {
                    Text(testLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .padding(12)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func actionRowLabel(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

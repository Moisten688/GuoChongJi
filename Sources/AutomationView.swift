import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct AutomationView: View {
    @ObservedObject var store: ChargeStore

    @State private var showJsonImporter = false
    @State private var showClearConfirm = false

    private let connectURL = "guochongji://connect"
    private let disconnectURL = "guochongji://disconnect"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 1. 原生 App 专属超简捷指令配置（只需 1 个动作，绝不跳 Safari！）
                    VStack(alignment: .leading, spacing: 12) {
                        Text("⚡ 一插线直接弹出原生 App（绝不跳 Safari！）")
                            .font(.subheadline.weight(.bold))

                        Text("因为是原生 iPhone App，系统可以直接自动读取真实电量！快捷指令里不需要「获取电池状态」，只需要放 1 个「打开 URL」动作就行：")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        urlCopyCard(
                            title: "① 充电器「已连接」自动化填写：",
                            urlText: connectURL,
                            testLabel: "⚡ 模拟插线测试"
                        ) {
                            if let u = URL(string: "guochongji://connect?level=26") {
                                store.handleIncomingURL(u)
                            }
                        }

                        urlCopyCard(
                            title: "② 充电器「已断开」自动化填写：",
                            urlText: disconnectURL,
                            testLabel: "🔋 模拟拔线测试"
                        ) {
                            if store.state.activeSession == nil {
                                _ = store.startCharge(levelOverride: 24, source: "shortcut", customStart: Date().addingTimeInterval(-32 * 60))
                            }
                            if let u = URL(string: "guochongji://disconnect?level=84") {
                                store.handleIncomingURL(u)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("📋 1 分钟配置步骤：")
                                .font(.caption.weight(.bold))
                            Text("1. 打开 iPhone 自带「快捷指令」→ 底部「自动化」→ 右上角「+」→ 选「充电器」。")
                            Text("2. 勾选「已连接」+「立即运行」→ 下一步 → 新建空白自动化 → 只添加 1 个动作「打开 URL」，填入 guochongji://connect → 完成！")
                            Text("3. 再新建一条「充电器 → 只勾已断开 → 立即运行」→ 同样只加 1 个动作「打开 URL」，填入 guochongji://disconnect → 完成！")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 2. 偏好设置
                    VStack(alignment: .leading, spacing: 10) {
                        Text("偏好设置")
                            .font(.subheadline.weight(.bold))

                        Toggle("忽略 5 秒以内的极短误触充电", isOn: Binding(
                            get: { store.state.ignoreShortUnder5s },
                            set: { store.setIgnoreShort($0) }
                        ))
                        .font(.footnote)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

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

                        if let csvURL = store.makeCSVExportURL() {
                            ShareLink(item: csvURL) {
                                actionRowLabel("📊 导出详细 CSV / Excel（含 mAh/功率）")
                            }
                        }

                        Divider()

                        if let jsonURL = store.makeJSONBackupURL() {
                            ShareLink(item: jsonURL) {
                                actionRowLabel("📦 导出 JSON 完整备份")
                            }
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
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("⚙️ 自动弹出与备份")
            .alert("确定清空全部充电记录？", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("确定清空", role: .destructive) {
                    store.clearAllSessions()
                }
            } message: {
                Text("此操作会清除本机全部历史充电记录，建议先导出备份。")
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

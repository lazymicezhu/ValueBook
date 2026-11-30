import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Asset.minAmortizeKey) private var minAmortize = 30
    @State private var message: String?
    @State private var exportURL: URL?
    @State private var entryCount = 0
    @State private var assetCount = 0
    private var importer = Importer.shared
    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "-") (\(info?["CFBundleVersion"] as? String ?? "-"))"
    }

    var body: some View {
        Group {
            Form {
                Section {
                    InfoRow("账单", "\(entryCount) 笔")
                    InfoRow("物品", "\(assetCount) 件")
                    InfoRow("版本", appVersion)
                }

                Section {
                    Picker("每笔最少摊", selection: $minAmortize) {
                        Text("7 天").tag(7)
                        Text("30 天").tag(30)
                        Text("60 天").tag(60)
                    }
                } header: {
                    Text("日均花费")
                } footer: {
                    Text("刚付的钱前几天按这么多天摊，免得新买东西、新加配件后日均一下子冲得特别高。过了这些天就是实际天数。不设年限的物品（如 AI、云服务这类订阅）不受影响，一直按实际天数。")
                }

                Section {
                    Button { export { try DataPackage.export(from: context) } } label: {
                        Label("导出数据包（全部数据）", systemImage: "shippingbox")
                    }
                    Button { export { try DataTransfer.exportEntries(try context.fetch(FetchDescriptor<LedgerEntry>())) } } label: {
                        Label("导出全部账单 CSV", systemImage: "square.and.arrow.up")
                    }
                    Button { export { try DataTransfer.exportAssets(try context.fetch(FetchDescriptor<Asset>())) } } label: {
                        Label("导出物品 CSV", systemImage: "square.and.arrow.up")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("分享 \(exportURL.lastPathComponent)", systemImage: "paperplane") }
                    }
                } header: {
                    Text("导出")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: refreshCounts)
            .onChange(of: importer.running) { _, running in if !running { refreshCounts() } }
            .alert("提示", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func refreshCounts() {
        entryCount = (try? context.fetchCount(FetchDescriptor<LedgerEntry>())) ?? 0
        assetCount = (try? context.fetchCount(FetchDescriptor<Asset>())) ?? 0
    }

    private func export(_ make: () throws -> URL) {
        do { exportURL = try make() } catch { message = "导出失败：\(error.localizedDescription)" }
    }
}

struct ImportHelpView: View {
    var body: some View {
        List {
            Section("方法一：微信直接打开（推荐）") {
                Text("1. 在微信聊天里点开 CSV 文件")
                Text("2. 点右上角「…」")
                Text("3. 选「用其他应用打开」")
                Text("4. 在列表里选「价值账本」（没看到就往右滑，点「更多」）")
                Text("5. App 打开后会自动导入并提示结果")
            }
            Section("方法二：先存到「文件」") {
                Text("1. 微信里打开文件 →「…」→「保存到文件」/「用其他应用打开」→「存储到文件」")
                Text("2. 回到这里点「从『文件』选择 CSV」，找到刚才保存的文件")
            }
            Section("方法三：电脑传") {
                Text("用数据线连接 Mac，在访达里选中 iPhone →「文件」→「价值账本」，把 CSV 拖进去；然后回到「我的」页面，会出现「导入 App 文件夹里的…」按钮。")
            }
            Section("随手记怎么导出") {
                Text("在随手记里导出 CSV（一般在「设置/更多」→「数据导出」），导出后发到微信「文件传输助手」，再用方法一。")
            }
        }
        .navigationTitle("导入方法")
    }
}

struct RateRow: View {
    let code: String
    @State private var text = ""

    var body: some View {
        HStack {
            Text("1 \(code) =")
            TextField("汇率", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .onChange(of: text) { _, t in
                    if let v = Double(t), v > 0, abs(v - Rates.rate(code)) > 1e-9 { Rates.set(code, v) }
                }
            Text("人民币")
        }
        .onAppear { text = String(format: "%g", Rates.rate(code)) }
    }
}

/// 云同步设置：服务器地址、密钥、状态
struct CloudSyncSection: View {
    @Environment(\.modelContext) private var context
    var onSynced: () -> Void
    private var cloud = CloudSync.shared
    @State private var url = CloudSync.shared.serverURL
    @State private var token = CloudSync.shared.token

    init(onSynced: @escaping () -> Void) { self.onSynced = onSynced }

    var body: some View {
        Section {
            TextField("服务器地址", text: $url)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: url) { _, v in cloud.serverURL = v }
            SecureField("密钥", text: $token)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: token) { _, v in cloud.token = v }
            Button {
                Task { await cloud.sync(context); onSynced() }
            } label: {
                HStack {
                    Label("立即同步", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    if cloud.running { ProgressView() }
                }
            }
            .disabled(!cloud.enabled || cloud.running)
            if !cloud.status.isEmpty || cloud.lastSync != nil {
                InfoRow("状态", [cloud.status, cloud.lastSync.map { "上次 \($0.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day().hour().minute()))" }]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
            }
        } header: {
            Text("云同步")
        } footer: {
            Text("填好密钥后自动同步：改了数据几秒后上传，打开 App 时拉取别的设备的修改。两台设备改了同一条时，后同步的为准。第一次同步以云端为准（先自动备份到「文件」App），本机独有的记录会传上去。")
        }
    }
}

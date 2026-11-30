import SwiftUI
import SwiftData

@main
struct ValueBookApp: App {
    init() { Rates.migrate() }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(DataPackage.container)
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    private var importer = Importer.shared
    private var cloud = CloudSync.shared

    @State private var path: [Route] = {
        // 测试用：启动参数 -open assets/flow/accounts/settings/stats
        switch UserDefaults.standard.string(forKey: "open") {
        case "assets": return [.assets]
        case "flow": return [.flow]
        case "accounts": return [.accounts]
        case "settings": return [.settings]
        case "stats": return [.stats]
        case "categories": return [.categories]
        default: return []
        }
    }()

    var body: some View {
        NavigationStack(path: $path) {
            HomeView()
                .appDestinations()
        }
        .preferredColorScheme(.dark)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .tint(Theme.accent)
        // 从微信「用其他应用打开」、文件 App 分享过来的 CSV
        .onOpenURL { url in
            guard url.isFileURL else { return }
            path = []
            Task { await importer.importFile(at: url, into: context) }
        }
        .overlay {
            if importer.running {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView(value: importer.progress)
                            .frame(width: 200)
                        Text(importer.stage).font(.subheadline)
                        Text("\(Int(importer.progress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .alert("导入结果", isPresented: Binding(get: { importer.message != nil && !importer.running },
                                             set: { if !$0 { importer.message = nil } })) {
            Button("好") { importer.message = nil }
        } message: { Text(importer.message ?? "") }
        // 云同步：改了数据过几秒推送，回到前台拉取，进后台推送，前台时每分钟拉一次
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in cloud.schedule(context) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await cloud.sync(context) } }
            if phase == .background { cloud.syncInBackground(context) }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { await cloud.sync(context) }
            }
        }
        .task {
            #if DEBUG
            // 截图用：启动参数 -demoData YES 往空库里灌一套虚构数据（这时云同步关闭，见 CloudSync.enabled）
            if CloudSync.demoMode { DemoData.seedIfEmpty(in: context) }
            #endif
            Asset.refreshAllAddOns(in: context)
            await cloud.sync(context)
            #if DEBUG
            // 测试用：启动参数 -importPath /path/to.csv 直接导入，-demoAssets YES 从大额数码支出生成物品
            if let path = UserDefaults.standard.string(forKey: "importPath") {
                let start = Date()
                await importer.importFile(at: URL(fileURLWithPath: path), into: context)
                let line = "IMPORT \(String(format: "%.1f", Date().timeIntervalSince(start)))s \(importer.message ?? "")"
                print(line)
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                try? line.write(to: docs.appendingPathComponent("import-log.txt"), atomically: true, encoding: .utf8)
            }
            if UserDefaults.standard.bool(forKey: "demoAssets") {
                let expense = EntryType.expense.rawValue
                let all = ((try? context.fetch(FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.typeRaw == expense }))) ?? [])
                    .filter { $0.amount >= 3000 && $0.assetID == nil && $0.subcategory == "数码" }
                for e in all.prefix(8) {
                    let a = Asset(name: e.note.isEmpty ? "数码 \(Fmt.day.string(from: e.date))" : e.note, category: "数码",
                                  purchaseDate: e.date, price: e.cny, method: .accelerated, lifeYears: 4, residualRate: 0.1)
                    a.targetYears = AssetCategory.targetYears("数码")
                    context.insert(a)
                    e.assetID = a.id
                }
                try? context.save()
            }
            #endif
        }
    }
}

#if DEBUG
/// README 截图用的虚构数据：人名、账户、金额都是编的，和真实账本无关
enum DemoData {
    /// 固定种子的随机数，每次生成一样的数据
    private struct RNG {
        var s: UInt64 = 20261130
        mutating func next() -> UInt64 {
            s &+= 0x9E3779B97F4A7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() % 1_000_000) / 1_000_000 }
        mutating func range(_ a: Double, _ b: Double) -> Double { (a + (b - a) * unit()).rounded() }
        mutating func chance(_ p: Double) -> Bool { unit() < p }
        mutating func pick<T>(_ xs: [T]) -> T { xs[Int(next() % UInt64(xs.count))] }
    }

    static func seedIfEmpty(in context: ModelContext) {
        guard ((try? context.fetchCount(FetchDescriptor<LedgerEntry>())) ?? 0) == 0 else { return }
        var r = RNG()
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        func day(_ ago: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: -ago, to: today)!
            let t = cal.date(bySettingHour: hour, minute: minute, second: 0, of: d)!
            return min(t, now.addingTimeInterval(-600))
        }
        var bal: [String: Double] = [:]   // 生成时跟踪余额，每月还款 / 充值到合理水平
        @discardableResult
        func add(_ type: EntryType, _ date: Date, _ amount: Double, _ cat: String, _ sub: String, _ account: String,
                 to: String = "", note: String = "", currency: String = "CNY") -> LedgerEntry {
            let e = LedgerEntry(type: type, date: date, amount: amount, category: cat, subcategory: sub,
                                account: account, toAccount: to, note: note)
            e.currency = currency
            context.insert(e)
            switch type {
            case .expense: bal[account, default: 0] -= amount
            case .income: bal[account, default: 0] += amount
            case .transfer:
                if to.isEmpty { bal[account, default: 0] += amount }
                else { bal[account, default: 0] -= amount; bal[to, default: 0] += amount }
            }
            return e
        }

        // 账户
        let accounts: [(String, String, String, Double, String)] = [
            ("招商银行储蓄卡", "银行卡", "CNY", 46_800, ""),
            ("中国银行", "银行卡", "CNY", 12_350, ""),
            ("香港银行卡", "银行卡", "HKD", 8_600, ""),
            ("微信零钱", "电子钱包", "CNY", 1_860, ""),
            ("支付宝余额", "电子钱包", "CNY", 2_420, ""),
            ("招行信用卡", "信用账户", "CNY", 0, ""),
            ("花呗", "信用账户", "CNY", 0, ""),
            ("交通卡", "储值卡", "CNY", 120, ""),
            ("咖啡会员卡", "储值卡", "CNY", 0, "余额用完了，留着下次充"),
            ("余额宝", "投资理财", "CNY", 20_000, ""),
            ("指数基金", "投资理财", "CNY", 10_000, "每月定投"),
        ]
        let start = 420
        for (name, group, cur, initial, note) in accounts {
            let info = AccountInfo(name: name, group: group, currency: cur)
            info.note = note
            context.insert(info)
            if initial != 0 { add(.transfer, day(start, 9), initial, "余额变更", "", name, currency: cur) }
        }

        // 日常流水
        let meals: [(String, Int, ClosedRange<Double>)] = [("早餐", 8, 8...22), ("午餐", 12, 18...45), ("晚餐", 19, 20...68)]
        let wallets = ["微信零钱", "支付宝余额", "招行信用卡", "花呗"]
        for ago in stride(from: start - 1, through: 0, by: -1) {
            for (sub, hour, price) in meals where r.chance(0.82) {
                add(.expense, day(ago, hour, Int(r.next() % 50)), r.range(price.lowerBound, price.upperBound),
                    "食品酒水", sub, r.pick(wallets))
            }
            if r.chance(0.45) {
                add(.expense, day(ago, 15, 20), r.range(15, 38), "食品酒水", "咖啡奶茶", r.pick(wallets), note: r.pick(["拿铁", "美式", "奶茶", ""]))
            }
            if r.chance(0.7) { add(.expense, day(ago, 9, 5), r.range(3, 7), "行车交通", "地铁公交", "交通卡") }
            if r.chance(0.12) { add(.expense, day(ago, 22, 10), r.range(18, 65), "行车交通", "打车", r.pick(wallets)) }
            if r.chance(0.18) { add(.expense, day(ago, 20, 30), r.range(12, 60), "食品酒水", "水果零食", r.pick(wallets)) }
            if r.chance(0.1) { add(.expense, day(ago, 18, 40), r.range(25, 180), "购物消费", "日用百货", r.pick(wallets)) }
            if r.chance(0.04) { add(.expense, day(ago, 14, 0), r.range(120, 680), "购物消费", "衣服鞋包", r.pick(wallets)) }
            if r.chance(0.04) { add(.expense, day(ago, 20, 0), r.range(45, 120), "休闲娱乐", "电影演出", r.pick(wallets)) }
            if r.chance(0.02) { add(.expense, day(ago, 11, 0), r.range(30, 160), "医疗保健", "药品", "支付宝余额") }

            let date = cal.date(byAdding: .day, value: -ago, to: today)!
            switch cal.component(.day, from: date) {
            case 1:
                add(.expense, day(ago, 10), 3_800, "居家物业", "房租", "招商银行储蓄卡")
                add(.transfer, day(ago, 10, 30), 2_000, "", "", "招商银行储蓄卡", to: "指数基金", note: "定投")
            case 5:
                add(.expense, day(ago, 20), r.range(160, 320), "居家物业", "水电燃气", "支付宝余额")
                add(.expense, day(ago, 20, 5), 58, "交流通讯", "话费", "支付宝余额")
            case 10:
                add(.income, day(ago, 9), 15_800, "职业收入", "工资", "招商银行储蓄卡")
                // 还信用账户、给钱包充值，让余额保持在合理范围
                for (i, (acct, target)) in [("招行信用卡", 0.0), ("花呗", 0), ("微信零钱", 1_500), ("支付宝余额", 2_000), ("交通卡", 100)].enumerated() {
                    let need = (target - bal[acct, default: 0]).rounded()
                    if need > 0 { add(.transfer, day(ago, 9, 30 + i), need, "", "", "招商银行储蓄卡", to: acct, note: target == 0 ? "还款" : "") }
                }
                add(.transfer, day(ago, 9, 40), 2_000, "", "", "招商银行储蓄卡", to: "余额宝")
            case 20:
                add(.income, day(ago, 10), r.range(40, 90), "其他收入", "理财收益", "余额宝")
            default: break
            }
        }
        // 一次香港旅行，港币支出
        for (i, (sub, amt)) in [("午餐", 128.0), ("交通", 46), ("晚餐", 236), ("日用百货", 312)].enumerated() {
            add(.expense, day(75, 11 + i * 2), amt, sub == "日用百货" ? "购物消费" : (sub == "交通" ? "行车交通" : "食品酒水"),
                sub, "香港银行卡", note: "香港", currency: "HKD")
        }
        add(.income, day(160, 15), 3_000, "其他收入", "兼职", "中国银行", note: "设计稿")

        // 物品：买入那笔 + 附属账目
        func item(_ name: String, _ cat: String, ago: Int, price: Double, years: Double, group: String, rank: Int,
                  account: String = "招商银行储蓄卡", sub: String = "数码",
                  addOns: [(Int, Double, String)] = []) -> Asset {
            let (method, life, residual) = AssetCategory.defaults(cat)
            let a = Asset(name: name, category: cat, purchaseDate: day(ago, 14), price: price,
                          method: method, lifeYears: life, residualRate: residual)
            a.targetYears = years
            a.groupName = group
            a.groupRank = rank
            context.insert(a)
            let buy = add(.expense, day(ago, 14), price, "购物消费", sub, account, note: name)
            buy.assetID = a.id
            for (agoAdd, amt, note) in addOns {
                let e = add(.expense, day(agoAdd, 16), amt, "购物消费", sub, account, note: note)
                e.assetID = a.id
                e.isAddOn = true
            }
            return a
        }
        /// 订阅续费：最近 10 个月每月 3 号
        func monthly(_ amount: Double) -> [(Int, Double, String)] {
            let thisMonth = cal.date(from: cal.dateComponents([.year, .month], from: today))!
            return (0..<10).compactMap { m in
                let d = cal.date(byAdding: .day, value: 2, to: cal.date(byAdding: .month, value: -m, to: thisMonth)!)!
                let ago = cal.dateComponents([.day], from: d, to: today).day!
                return ago > 0 ? (ago, amount, "月费") : nil
            }
        }
        _ = item("笔记本电脑", "数码", ago: 410, price: 12_999, years: 4, group: "数码装备", rank: 1,
                 addOns: [(410, 1_498, "延保"), (260, 349, "扩展坞")])
        _ = item("手机", "数码", ago: 230, price: 6_999, years: 3, group: "数码装备", rank: 1,
                 addOns: [(229, 99, "手机壳"), (229, 49, "钢化膜")])
        _ = item("降噪耳机", "数码", ago: 300, price: 1_799, years: 3, group: "数码装备", rank: 1)
        _ = item("微单相机", "数码", ago: 380, price: 9_999, years: 5, group: "数码装备", rank: 1,
                 addOns: [(300, 3_299, "定焦镜头"), (120, 259, "备用电池")])
        _ = item("吸尘器", "家电", ago: 360, price: 2_990, years: 6, group: "家居", rank: 2, sub: "家居家电")
        _ = item("人体工学椅", "家具", ago: 400, price: 1_899, years: 8, group: "家居", rank: 2, sub: "家居家电")
        let robot = item("扫地机器人", "家电", ago: 405, price: 2_499, years: 5, group: "家居", rank: 2, sub: "家居家电")
        robot.isRetired = true
        robot.retiredDate = day(40)
        robot.salePrice = 900
        // 订阅：不设年限，每月续费挂成附属账目
        _ = item("AI 助手会员", "其他", ago: 320, price: 148, years: 0, group: "订阅服务", rank: 3, sub: "订阅",
                 addOns: monthly(148))
        _ = item("云盘", "其他", ago: 320, price: 21, years: 0, group: "订阅服务", rank: 3, sub: "订阅",
                 addOns: monthly(21))
        _ = item("电子书阅读器", "数码", ago: 120, price: 998, years: 4, group: "", rank: 0)
        _ = item("跑鞋", "运动", ago: 80, price: 799, years: 1, group: "", rank: 0, sub: "衣服鞋包")

        try? context.save()
        Asset.refreshAllAddOns(in: context)
        try? context.save()
    }
}
#endif

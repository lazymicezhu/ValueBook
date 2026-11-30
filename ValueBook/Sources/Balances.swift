import Foundation
import SwiftData

/// 根据流水算每个账户的余额（账户自己的币种）
struct AccountBalance: Identifiable, Hashable {
    var name: String
    var currency: String
    var balance: Double
    var count: Int
    var last: Date
    var group: String
    var excluded: Bool
    var hidden: Bool = false
    var note: String = ""
    var icon: String = ""
    var order: Int = 0
    var id: String { name }
    var cny: Double { balance * Rates.rate(currency) }
    /// 自己选的图标，没选就用分类的
    var iconName: String { icon.isEmpty ? AccountGroup.icon(group) : icon }
}

enum Balances {
    static func compute(_ entries: [LedgerEntry], infos: [AccountInfo]) -> [AccountBalance] {
        var bal: [String: Double] = [:]
        var cur: [String: String] = [:]
        var count: [String: Int] = [:]
        var last: [String: Date] = [:]
        func touch(_ name: String, _ delta: Double, _ currency: String, _ date: Date) {
            guard !name.isEmpty else { return }
            bal[name, default: 0] += delta
            if cur[name] == nil { cur[name] = currency.isEmpty ? "CNY" : currency }
            count[name, default: 0] += 1
            last[name] = max(last[name] ?? .distantPast, date)
        }
        for e in entries {
            switch e.type {
            case .expense: touch(e.account, -e.amount, e.currency, e.date)
            case .income: touch(e.account, e.amount, e.currency, e.date)
            case .transfer:
                if e.isBalanceAdjust {
                    touch(e.account, e.amount, e.currency, e.date)
                } else {
                    touch(e.account, -e.amount, e.currency, e.date)
                    touch(e.toAccount, e.receivedAmount, e.toCurrency.isEmpty ? e.currency : e.toCurrency, e.date)
                }
            }
        }
        let info = Dictionary(infos.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        // 手动新建、还没有流水的账户也算上
        let names = Set(bal.keys).union(info.keys.filter { !$0.isEmpty })
        return names.map { name in
            let i = info[name]
            let v = bal[name] ?? 0
            return AccountBalance(name: name, currency: cur[name] ?? i?.currency ?? "CNY", balance: abs(v) < 0.005 ? 0 : v,
                                  count: count[name] ?? 0, last: last[name] ?? .distantPast,
                                  group: i.map { $0.group.isEmpty ? AccountGroup.guess(name) : $0.group } ?? AccountGroup.guess(name),
                                  excluded: i?.excluded ?? false,
                                  hidden: i?.hidden ?? false, note: i?.note ?? "", icon: i?.icon ?? "", order: i?.order ?? 0)
        }
    }

    /// 分类里的显示顺序：手动排过的在前（按排位），没排过的按金额大小
    static func sorted(_ list: [AccountBalance]) -> [AccountBalance] {
        list.sorted {
            let a = $0.order > 0 ? $0.order : Int.max, b = $1.order > 0 ? $1.order : Int.max
            if a != b { return a < b }
            if abs($0.cny) != abs($1.cny) { return abs($0.cny) > abs($1.cny) }
            return $0.name < $1.name
        }
    }
}

/// 改账户设置的小工具
@MainActor
enum AccountStore {
    /// 找到账户的设置记录，没有就建一条
    static func info(_ name: String, group: String, currency: String, infos: [AccountInfo], in context: ModelContext) -> AccountInfo {
        if let i = infos.first(where: { $0.name == name }) { return i }
        let i = AccountInfo(name: name, group: group, currency: currency)
        context.insert(i)
        return i
    }

    static func info(for a: AccountBalance, infos: [AccountInfo], in context: ModelContext) -> AccountInfo {
        info(a.name, group: a.group, currency: a.currency, infos: infos, in: context)
    }

    /// 改名：流水里的账户名一起改
    static func rename(_ old: String, to new: String, infos: [AccountInfo], in context: ModelContext) {
        guard old != new else { return }
        let list = (try? context.fetch(FetchDescriptor<LedgerEntry>(predicate: Filters.account(old)))) ?? []
        for e in list {
            if e.account == old { e.account = new }
            if e.toAccount == old { e.toAccount = new }
        }
        for i in infos where i.name == old { i.name = new }
    }
}

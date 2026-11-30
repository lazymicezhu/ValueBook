import SwiftUI
import SwiftData

/// 账户：净资产 + 分组列出每个账户余额
struct AccountsView: View {
    @Query private var entries: [LedgerEntry]
    @Query private var infos: [AccountInfo]
    @AppStorage("hideAmounts") private var hide = false
    @State private var showHidden = false
    @State private var showManage = false
    @State private var showNew = false

    var body: some View {
        let all = Balances.compute(entries, infos: infos)
        let counted = all.filter { !$0.excluded }
        let assets = counted.filter { $0.cny > 0 }.reduce(0) { $0 + $1.cny }
        let debts = counted.filter { $0.cny < 0 }.reduce(0) { $0 + $1.cny }
        let visible = all.filter { !$0.hidden }
        let hiddenList = Balances.sorted(all.filter(\.hidden))

        List {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Caption("净资产")
                    Button { hide.toggle() } label: {
                        Image(systemName: hide ? "eye.slash" : "eye").font(.footnote).foregroundStyle(Theme.tertiary)
                    }
                    .buttonStyle(.plain)
                }
                Text(money(assets + debts)).font(Theme.bigNumber(46)).lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 18) {
                    HStack(spacing: 6) { Text("资产").foregroundStyle(Theme.secondary); Text(money(assets)).font(Theme.number(15)) }
                    HStack(spacing: 6) { Text("负债").foregroundStyle(Theme.secondary); Text(money(-debts)).font(Theme.number(15)) }
                }
                .font(.subheadline)
            }
            .padding(.vertical, 10)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(AccountGroup.ordered(including: all.map(\.group)), id: \.self) { group in
                let list = Balances.sorted(visible.filter { $0.group == group })
                if !list.isEmpty {
                    Section {
                        ForEach(list) { a in
                            NavigationLink(value: Route.account(a.name)) { AccountRow(account: a, hide: hide) }
                                .listRowBackground(Theme.card)
                        }
                    } header: {
                        HStack {
                            Text(group)
                            Spacer()
                            Text(money(list.filter { !$0.excluded }.reduce(0) { $0 + $1.cny })).font(Theme.number(13))
                        }
                        .foregroundStyle(Theme.secondary)
                    }
                }
            }

            if !hiddenList.isEmpty {
                Section {
                    Button { withAnimation { showHidden.toggle() } } label: {
                        HStack {
                            Text("已隐藏的账户（\(hiddenList.count)）").foregroundStyle(Theme.secondary)
                            Spacer()
                            Image(systemName: "chevron.down").rotationEffect(.degrees(showHidden ? 0 : -90))
                                .font(.caption).foregroundStyle(Theme.tertiary)
                        }
                    }
                    .listRowBackground(Theme.card)
                    if showHidden {
                        ForEach(hiddenList) { a in
                            NavigationLink(value: Route.account(a.name)) { AccountRow(account: a, hide: hide) }
                                .listRowBackground(Theme.card)
                        }
                    }
                }
            }

            Section {
                Button { showNew = true } label: { Label("新建账户", systemImage: "plus") }
                    .listRowBackground(Theme.card)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("账户")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showManage = true } label: { Image(systemName: "list.bullet.indent") }
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showNew) { AccountEditView(original: nil) }
        .sheet(isPresented: $showManage) { NavigationStack { AccountManageView() } }
        #if DEBUG
        // 测试用：启动参数 -open accounts -accountsSheet manage/new
        .onAppear {
            switch UserDefaults.standard.string(forKey: "accountsSheet") {
            case "manage": showManage = true
            case "new": showNew = true
            default: break
            }
        }
        #endif
    }

    private func money(_ v: Double) -> String { hide ? "****" : Fmt.plain(v) }
}

struct AccountRow: View {
    let account: AccountBalance
    var hide = false

    var body: some View {
        HStack(spacing: 14) {
            AccountIcon(name: account.iconName)
            VStack(alignment: .leading, spacing: 3) {
                Text(account.name).lineLimit(1)
                if account.excluded {
                    Text("不计入净资产").font(.caption2).foregroundStyle(Theme.tertiary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.cardHigh, in: Capsule())
                }
            }
            Spacer()
            Text(hide ? "****" : (account.currency == "CNY" ? "" : Rates.symbol(account.currency)) + Fmt.plain(account.balance))
                .font(Theme.number(16))
                .foregroundStyle(account.balance < 0 ? Theme.expense : (account.balance == 0 ? Theme.tertiary : .white))
        }
        .padding(.vertical, 2)
    }
}

struct AccountIcon: View {
    let name: String
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size * 0.42))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.cardHigh, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

/// 单个账户：余额、设置、流水
struct AccountDetailView: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [LedgerEntry]
    @Query private var infos: [AccountInfo]
    @State private var showEdit = false
    @State private var showAdjust = false
    @State private var gone = false

    init(name: String) {
        self.name = name
        _entries = Query(filter: Filters.account(name))
    }

    var body: some View {
        let balance = Balances.compute(entries, infos: infos).first { $0.name == name }
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Caption("余额")
                Text(((balance?.currency ?? "CNY") == "CNY" ? "" : Rates.symbol(balance!.currency)) + Fmt.plain(balance?.balance ?? 0))
                    .font(Theme.bigNumber(42)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle((balance?.balance ?? 0) < 0 ? Theme.expense : .white)
                HStack(spacing: 10) {
                    Text(balance?.group ?? AccountGroup.guess(name))
                    if balance?.excluded == true { Text("· 不计入净资产") }
                    if balance?.hidden == true { Text("· 已隐藏") }
                    Text("· \(entries.count) 笔")
                }
                .font(.footnote).foregroundStyle(Theme.secondary)
                if let note = balance?.note, !note.isEmpty {
                    Text(note).font(.footnote).foregroundStyle(Theme.tertiary)
                }
                HStack(spacing: 10) {
                    Button { showAdjust = true } label: { Label("调整余额", systemImage: "slider.horizontal.3") }
                    Button { showEdit = true } label: { Label("编辑账户", systemImage: "square.and.pencil") }
                }
                .buttonStyle(.bordered)
                .tint(Theme.accent)
                .controlSize(.small)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            EntryList(filter: Filters.account(name), showYear: true, showSummary: false)
        }
        .background(Theme.bg)
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        // 改名或删除后这个页面就对不上了，退回上一页
        .sheet(isPresented: $showEdit, onDismiss: { if gone { dismiss() } }) {
            AccountEditView(original: balance ?? AccountBalance(name: name, currency: "CNY", balance: 0, count: 0, last: .distantPast,
                                                                group: AccountGroup.guess(name), excluded: false),
                            onGone: { gone = true })
        }
        .sheet(isPresented: $showAdjust) { AdjustBalanceSheet(name: name, current: balance) }
    }
}

struct AdjustBalanceSheet: View {
    let name: String
    let current: AccountBalance?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                InfoRow("当前余额", Fmt.plain(current?.balance ?? 0))
                TextField("实际余额", text: $text).keyboardType(.numbersAndPunctuation)
                if let v = Double(text) {
                    InfoRow("将记录一笔余额调整", Fmt.plain(v - (current?.balance ?? 0)))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("调整余额")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let v = Double(text) else { return }
                        let delta = v - (current?.balance ?? 0)
                        if abs(delta) >= 0.005 {
                            let e = LedgerEntry(type: .transfer, amount: delta, category: "余额变更", account: name)
                            e.currency = current?.currency ?? "CNY"
                            context.insert(e)
                        }
                        dismiss()
                    }
                    .disabled(Double(text) == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 新建 / 编辑账户

/// 新建或编辑账户：名称、分类、图标、余额、币种、隐藏、计入资产、备注
struct AccountEditView: View {
    /// nil 表示新建
    let original: AccountBalance?
    var defaultGroup: String? = nil
    /// 改名或删除后调用（详情页要退回去）
    var onGone: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var infos: [AccountInfo]
    @State private var name = ""
    @State private var group = ""
    @State private var icon = ""
    @State private var balanceText = ""
    @State private var currency = "CNY"
    @State private var hidden = false
    @State private var included = true
    @State private var note = ""
    @State private var taken = false
    @State private var confirmDelete = false
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private static let currencies: [(String, String)] = [
        ("CNY", "人民币"), ("HKD", "港币"), ("USD", "美元"), ("EUR", "欧元"),
        ("JPY", "日元"), ("GBP", "英镑"), ("MOP", "澳门元"), ("TWD", "新台币"),
    ]

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private var balanceValue: Double? {
        let t = balanceText.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? 0 : Double(t)
    }
    /// 有流水的账户币种跟着流水走，不能改
    private var currencyLocked: Bool { (original?.count ?? 0) > 0 }
    private var canSave: Bool { !trimmed.isEmpty && !taken && balanceValue != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("比如 招商银行 2708", text: $name)
                        .font(.title3)
                        .focused($nameFocused)
                        .onChange(of: name) { checkName() }
                } header: {
                    Text("账户名")
                } footer: {
                    if taken { Text("已经有叫「\(trimmed)」的账户了").foregroundStyle(Theme.income) }
                }

                Section {
                    Picker(selection: $group) {
                        ForEach(AccountGroup.ordered(including: [group]), id: \.self) { g in
                            Label(g, systemImage: AccountGroup.icon(g)).tag(g)
                        }
                    } label: {
                        rowLabel("分类", "folder", .blue)
                    }
                    NavigationLink {
                        AccountIconPicker(selection: $icon, group: group)
                    } label: {
                        HStack {
                            rowLabel("图标", "photo", .purple)
                            Spacer()
                            AccountIcon(name: icon.isEmpty ? AccountGroup.icon(group) : icon, size: 28)
                        }
                    }
                }

                Section {
                    HStack {
                        rowLabel(original == nil ? "初始余额" : "余额", "chart.pie", .green)
                        TextField("0", text: $balanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .font(Theme.number(17))
                    }
                    if currencyLocked {
                        HStack {
                            rowLabel("币种", "dollarsign.circle", .orange)
                            Spacer()
                            Text(currencyName(currency)).foregroundStyle(Theme.secondary)
                        }
                    } else {
                        Picker(selection: $currency) {
                            ForEach(Self.currencies, id: \.0) { Text("\($0.1) (\($0.0))").tag($0.0) }
                        } label: {
                            rowLabel("币种", "dollarsign.circle", .orange)
                        }
                    }
                    Toggle(isOn: $hidden) { rowLabel("隐藏", "eye", .red) }
                    Toggle(isOn: $included) { rowLabel("计入资产", "diamond", .indigo) }
                } footer: {
                    if let o = original, let v = balanceValue, abs(v - o.balance) >= 0.005 {
                        Text("保存时会记一笔余额变更：\(v - o.balance > 0 ? "+" : "")\(Fmt.plain(v - o.balance))")
                    } else if original == nil {
                        Text("填了初始余额会记一笔「余额变更」。信用账户欠款填负数。隐藏的账户不出现在账户列表和记账选择里。")
                    } else {
                        Text("隐藏的账户不出现在账户列表和记账选择里，但仍算进净资产；不想算进去就关掉「计入资产」。")
                    }
                }
                .tint(Theme.accent)

                Section {
                    TextField("请输入备注", text: $note, axis: .vertical).lineLimit(2...5)
                } header: {
                    Text("备注")
                }

                if let o = original {
                    Section {
                        Button("删除账户", role: .destructive) { confirmDelete = true }
                            .disabled(o.count > 0)
                    } footer: {
                        if o.count > 0 { Text("这个账户有 \(o.count) 笔流水，不能删除。不想看到可以打开「隐藏」。") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(original == nil ? "新建账户" : "编辑账户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.disabled(!canSave)
                }
            }
            .confirmationDialog("删除账户「\(original?.name ?? "")」？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    for i in infos where i.name == original?.name { context.delete(i) }
                    onGone?()
                    dismiss()
                }
            }
            .onAppear(perform: load)
        }
    }

    private func rowLabel(_ title: String, _ symbol: String, _ color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }

    private func currencyName(_ code: String) -> String {
        Self.currencies.first { $0.0 == code }.map { "\($0.1) (\($0.0))" } ?? code
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let o = original {
            name = o.name; group = o.group; icon = o.icon; currency = o.currency
            hidden = o.hidden; included = !o.excluded; note = o.note
            balanceText = o.balance == 0 ? "" : Calc.format(o.balance)
        } else {
            group = defaultGroup ?? AccountGroup.all.first ?? "其他"
            nameFocused = true
        }
    }

    private func checkName() {
        let n = trimmed
        guard !n.isEmpty, n != original?.name else { taken = false; return }
        if infos.contains(where: { $0.name == n }) { taken = true; return }
        taken = ((try? context.fetchCount(FetchDescriptor<LedgerEntry>(predicate: Filters.account(n)))) ?? 0) > 0
    }

    private func save() {
        checkName()
        guard canSave, let v = balanceValue else { return }
        let n = trimmed
        let info: AccountInfo
        var delta = v
        var cur = currency
        if let o = original {
            if n != o.name {
                AccountStore.rename(o.name, to: n, infos: infos, in: context)
                onGone?()
            }
            info = AccountStore.info(n, group: group, currency: o.currency, infos: infos, in: context)
            if o.group != group { info.order = 0 }
            if currencyLocked { cur = o.currency } else { info.currency = currency }
            delta = v - o.balance
        } else {
            info = AccountInfo(name: n, group: group, currency: currency)
            context.insert(info)
        }
        info.group = group
        info.icon = icon
        info.hidden = hidden
        info.excluded = !included
        info.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if abs(delta) >= 0.005 {
            let e = LedgerEntry(type: .transfer, amount: delta, category: "余额变更", account: n)
            e.currency = cur
            context.insert(e)
        }
        dismiss()
    }
}

struct AccountIconPicker: View {
    @Binding var selection: String
    let group: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 5), spacing: 14) {
                cell("", AccountGroup.icon(group), caption: "默认")
                ForEach(AccountGroup.iconChoices, id: \.self) { cell($0, $0) }
            }
            .padding(20)
        }
        .background(Theme.bg)
        .navigationTitle("图标")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func cell(_ value: String, _ symbol: String, caption: String? = nil) -> some View {
        Button { selection = value; dismiss() } label: {
            VStack(spacing: 4) {
                AccountIcon(name: symbol, size: 48)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selection == value ? Theme.accent : .clear, lineWidth: 2))
                Text(caption ?? " ").font(.caption2).foregroundStyle(Theme.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 账户管理

/// 账户管理：按分类列出全部账户（包括隐藏的），多选后移到别的分类、隐藏、删除；长按拖动调整分类内顺序
struct AccountManageView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [LedgerEntry]
    @Query private var infos: [AccountInfo]
    @State private var selected: Set<String> = []
    @State private var collapsed: Set<String> = []
    @State private var search = ""
    @State private var editing: AccountBalance?
    @State private var newIn: String?
    @State private var showGroups = false
    @State private var confirmDelete = false
    @State private var notice: String?

    var body: some View {
        let all = Balances.compute(entries, infos: infos)
        let shown = search.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(search) }
        let groups = AccountGroup.ordered(including: all.map(\.group))
        let allSelected = !shown.isEmpty && shown.allSatisfy { selected.contains($0.name) }

        List {
            ForEach(groups, id: \.self) { g in
                let list = Balances.sorted(shown.filter { $0.group == g })
                if search.isEmpty || !list.isEmpty {
                    Section {
                        if !collapsed.contains(g) {
                            let reorder: ((IndexSet, Int) -> Void)? = search.isEmpty ? { move(list, $0, $1) } : nil
                            ForEach(list) { a in row(a).listRowBackground(Theme.card) }
                                .onMove(perform: reorder)
                            if list.isEmpty {
                                Button { newIn = g } label: {
                                    Label("在这里新建账户", systemImage: "plus").font(.subheadline).foregroundStyle(Theme.tertiary)
                                }
                                .listRowBackground(Theme.card)
                            }
                        }
                    } header: {
                        header(g, list)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "快速搜索账户")
        .safeAreaInset(edge: .bottom) { bottomBar(all, groups) }
        .navigationTitle(selected.isEmpty ? "账户管理" : "已选 \(selected.count) 个")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(allSelected ? "取消全选" : "全选") {
                    if allSelected { selected.subtract(shown.map(\.name)) } else { selected.formUnion(shown.map(\.name)) }
                }
                .disabled(shown.isEmpty)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button { newIn = AccountGroup.all.first ?? "其他" } label: { Label("新建账户", systemImage: "plus") }
                    Button { showGroups = true } label: { Label("管理分类", systemImage: "folder.badge.gearshape") }
                } label: { Image(systemName: "plus") }
                Button("完成") { dismiss() }
            }
        }
        .sheet(item: $editing) { AccountEditView(original: $0, onGone: { selected.removeAll() }) }
        .sheet(item: Binding(get: { newIn.map { GroupID(id: $0) } }, set: { newIn = $0?.id })) { AccountEditView(original: nil, defaultGroup: $0.id) }
        .sheet(isPresented: $showGroups) {
            NavigationStack {
                AccountGroupsView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showGroups = false } } }
            }
        }
        .confirmationDialog(deleteTitle(all), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) { deleteSelected(all) }
        } message: {
            Text(deleteMessage(all))
        }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("好", role: .cancel) {}
        }
    }

    private struct GroupID: Identifiable { let id: String }

    private func row(_ a: AccountBalance) -> some View {
        let on = selected.contains(a.name)
        return HStack(spacing: 12) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(on ? Theme.accent : Theme.tertiary)
            AccountIcon(name: a.iconName, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(a.name).lineLimit(1)
                    if a.hidden { Image(systemName: "eye.slash").font(.caption).foregroundStyle(Theme.tertiary) }
                }
                Text((a.currency == "CNY" ? "" : Rates.symbol(a.currency)) + Fmt.plain(a.balance)
                     + (a.excluded ? " · 不计入资产" : ""))
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button { editing = a } label: {
                Image(systemName: "gearshape").font(.body).foregroundStyle(Theme.secondary).frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            Image(systemName: "line.3.horizontal").foregroundStyle(Theme.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture { toggle(a.name) }
    }

    private func header(_ g: String, _ list: [AccountBalance]) -> some View {
        let names = list.map(\.name)
        let all = !names.isEmpty && names.allSatisfy(selected.contains)
        let some = names.contains(where: selected.contains)
        let isCollapsed = collapsed.contains(g)
        return HStack(spacing: 10) {
            Button {
                if all { selected.subtract(names) } else { selected.formUnion(names) }
            } label: {
                Image(systemName: all ? "checkmark.circle.fill" : (some ? "minus.circle.fill" : "circle"))
                    .font(.title3)
                    .foregroundStyle(some ? Theme.accent : Theme.tertiary)
            }
            .buttonStyle(.borderless)
            .disabled(names.isEmpty)
            Image(systemName: AccountGroup.icon(g)).foregroundStyle(Theme.accent)
            Text(g).font(.subheadline.weight(.medium)).foregroundStyle(.white)
            Text("\(list.count)").font(.caption).foregroundStyle(Theme.tertiary)
            Spacer()
            Button {
                withAnimation { if isCollapsed { collapsed.remove(g) } else { collapsed.insert(g) } }
            } label: {
                Image(systemName: "chevron.down").rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    .font(.caption).foregroundStyle(Theme.tertiary).frame(width: 36, height: 28)
            }
            .buttonStyle(.borderless)
        }
        .textCase(nil)
    }

    private func bottomBar(_ all: [AccountBalance], _ groups: [String]) -> some View {
        let picked = all.filter { selected.contains($0.name) }
        let allHidden = !picked.isEmpty && picked.allSatisfy(\.hidden)
        return HStack {
            Menu {
                ForEach(groups, id: \.self) { g in
                    Button { moveSelected(to: g, all) } label: { Label(g, systemImage: AccountGroup.icon(g)) }
                }
            } label: {
                barItem("移到分类", "folder")
            }
            barButton(allHidden ? "取消隐藏" : "隐藏", allHidden ? "eye" : "eye.slash") { setHidden(!allHidden, picked) }
            barButton("删除", "trash") { confirmDelete = true }
        }
        .disabled(picked.isEmpty)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(.bar)
    }

    private func barItem(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Text(title).font(.caption2)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(selected.isEmpty ? Theme.tertiary : Theme.accent)
    }

    private func barButton(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { barItem(title, symbol) }.buttonStyle(.plain)
    }

    private func toggle(_ name: String) {
        if selected.contains(name) { selected.remove(name) } else { selected.insert(name) }
    }

    /// 分类内拖动：把这一组重新编号
    private func move(_ list: [AccountBalance], _ from: IndexSet, _ to: Int) {
        var l = list
        l.move(fromOffsets: from, toOffset: to)
        for (idx, a) in l.enumerated() { AccountStore.info(for: a, infos: infos, in: context).order = idx + 1 }
    }

    /// 选中的账户移到某个分类，排在那个分类的最后
    private func moveSelected(to g: String, _ all: [AccountBalance]) {
        let stay = Balances.sorted(all.filter { $0.group == g && !selected.contains($0.name) })
        let moving = Balances.sorted(all.filter { selected.contains($0.name) && $0.group != g })
        guard !moving.isEmpty else { selected.removeAll(); return }
        for (idx, a) in (stay + moving).enumerated() {
            let i = AccountStore.info(for: a, infos: infos, in: context)
            i.group = g
            i.order = idx + 1
        }
        collapsed.remove(g)
        selected.removeAll()
    }

    private func setHidden(_ value: Bool, _ picked: [AccountBalance]) {
        for a in picked { AccountStore.info(for: a, infos: infos, in: context).hidden = value }
        selected.removeAll()
    }

    private func deleteTitle(_ all: [AccountBalance]) -> String {
        let n = all.filter { selected.contains($0.name) && $0.count == 0 }.count
        return n > 0 ? "删除 \(n) 个账户？" : "这些账户都有流水，不能删除"
    }

    private func deleteMessage(_ all: [AccountBalance]) -> String {
        let blocked = all.filter { selected.contains($0.name) && $0.count > 0 }
        guard let first = blocked.first else { return "只删除账户本身，没有流水受影响。" }
        let who = blocked.count == 1 ? "「\(first.name)」" : "「\(first.name)」等 \(blocked.count) 个账户"
        return "\(who)有流水，会跳过不删；不想看到可以隐藏。"
    }

    private func deleteSelected(_ all: [AccountBalance]) {
        let names = Set(all.filter { selected.contains($0.name) && $0.count == 0 }.map(\.name))
        guard !names.isEmpty else { notice = "有流水的账户不能删除，可以改成隐藏。"; return }
        for i in infos where names.contains(i.name) { context.delete(i) }
        selected.subtract(names)
    }
}

/// 账户分类管理：新建 / 改名 / 删除 / 排序分类
struct AccountGroupsView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [LedgerEntry]
    @Query private var infos: [AccountInfo]
    @State private var groups: [String] = []
    /// 账户名和币种（只在打开时算一次）
    @State private var accounts: [AccountBalance] = []
    @State private var showAdd = false
    @State private var newName = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var deleting: String?

    /// 账户现在属于哪个分类：设置过的按设置，没设置过的按名称猜
    private func group(of name: String) -> String {
        let g = infos.first { $0.name == name }?.group ?? ""
        return g.isEmpty ? AccountGroup.guess(name) : g
    }

    var body: some View {
        List {
            Section {
                ForEach(groups, id: \.self) { g in
                    Button { renameText = g; renaming = g } label: {
                        HStack(spacing: 12) {
                            Image(systemName: AccountGroup.icon(g)).foregroundStyle(Theme.accent).frame(width: 24)
                            Text(g).foregroundStyle(.white)
                            Spacer()
                            Text("\(accounts.filter { group(of: $0.name) == g }.count) 个").foregroundStyle(Theme.secondary)
                        }
                    }
                    .swipeActions {
                        Button("删除", role: .destructive) { deleting = g }
                    }
                }
                .onMove { from, to in
                    groups.move(fromOffsets: from, toOffset: to)
                    AccountGroup.all = groups
                }
                Button { newName = ""; showAdd = true } label: { Label("新建分类", systemImage: "plus") }
            } header: {
                Text("账户分类")
            } footer: {
                Text("长按拖动调整顺序，点一下改名，左滑删除（里面的账户会移到其他分类）。账户要换分类，在账户管理里勾选后点「移到分类」。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("管理分类")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            accounts = Balances.compute(entries, infos: infos)
            groups = AccountGroup.ordered(including: accounts.map { group(of: $0.name) })
        }
        .alert("新建分类", isPresented: $showAdd) {
            TextField("分类名称", text: $newName)
            Button("取消", role: .cancel) {}
            Button("添加") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                guard !n.isEmpty, !groups.contains(n) else { return }
                groups.append(n)
                AccountGroup.all = groups
            }
        }
        .alert("修改分类名称", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("分类名称", text: $renameText)
            Button("取消", role: .cancel) {}
            Button("保存") { if let old = renaming { rename(old, to: renameText) } }
        }
        .confirmationDialog("删除分类「\(deleting ?? "")」？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("删除", role: .destructive) { if let g = deleting { delete(g) } }
        } message: {
            Text("里面的账户会移到「\(fallback(excluding: deleting ?? ""))」。")
        }
    }

    private func setGroup(_ a: AccountBalance, _ g: String) {
        AccountStore.info(for: a, infos: infos, in: context).group = g
    }

    private func rename(_ old: String, to new: String) {
        let n = new.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, n != old, !groups.contains(n), let i = groups.firstIndex(of: old) else { return }
        for a in accounts where group(of: a.name) == old { setGroup(a, n) }
        groups[i] = n
        AccountGroup.all = groups
    }

    private func fallback(excluding g: String) -> String {
        groups.contains("其他") && g != "其他" ? "其他" : (groups.first { $0 != g } ?? "其他")
    }

    private func delete(_ g: String) {
        let target = fallback(excluding: g)
        for a in accounts where group(of: a.name) == g { setGroup(a, target) }
        groups.removeAll { $0 == g }
        if !groups.contains(target) { groups.append(target) }
        AccountGroup.all = groups
    }
}

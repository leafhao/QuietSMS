import SwiftUI
import UniformTypeIdentifiers

struct PhoneLibrary: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var address = ""
    @State private var picking = false
    @State private var viewing: PhonePreview?
    private var data: PhoneData { phone.config.data }
    var body: some View {
        Form {
            Section {
                if let draft = phone.preview {
                    Button {
                        viewing = draft
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("预览并确认变更", systemImage: "list.bullet.clipboard")
                            Text(draft.summary).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Button("忽略本次变更", role: .cancel) {
                        phone.preview = nil
                        phone.checkResult = ""
                    }
                }
                Button {
                    phone.check()
                } label: {
                    HStack {
                        Label(phone.checking ? "正在检查…" : "检查号码库更新", systemImage: "arrow.clockwise")
                        Spacer()
                        if phone.checking { ProgressView() }
                    }
                }.disabled(phone.busy).accessibilityIdentifier("checkPhone")
                LabeledContent(
                    "自动检查", value: phone.config.paused ? "已暂停" : phone.book.checkOnOpen ? "已开启" : "已关闭")
                if let last = phone.book.lastCheck {
                    LabeledContent("上次检查", value: last.formatted(date: .abbreviated, time: .shortened)).font(
                        .subheadline)
                }
                if !phone.checkResult.isEmpty {
                    Text(phone.checkResult).font(.footnote).accessibilityIdentifier("phoneCheckResult")
                }
                if let problem = phone.problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
            } footer: {
                Text("检查 6 份银行公示和已订阅的自选库。变更须确认，自动检查可在「电话设置」中调整。")
            }
            Section {
                LabeledContent("来电标记", value: phone.config.usePublic ? "已开启" : "已关闭")
                LabeledContent("内置基准", value: phone.checked)
                if let date = data.updated {
                    LabeledContent("最近入库", value: date.formatted(date: .abbreviated, time: .shortened))
                }
                NavigationLink("公示来源与日期") { PublicSources() }
            } header: {
                Text("公开号码库")
            } footer: {
                Text("内置 38 个服务热线和 1,473 个银行业务号码。旧公告不保证仍在使用。检查只覆盖已有页面，不会自动发现新公告。")
            }.disabled(phone.busy)
            Section {
                if !data.imports.isEmpty {
                    LabeledContent("来电标记", value: phone.config.useImports ? "已开启" : "已关闭")
                    LabeledContent("已收录", value: "\(data.imports.count) 个")
                    if let domain = URL(string: data.address)?.host { LabeledContent("订阅中", value: domain) }
                }
                Button("从文件导入", systemImage: "square.and.arrow.down") { picking = true }
                NavigationLink("添加 HTTPS 订阅") {
                    Form {
                        TextField("https://…", text: $address).keyboardType(.URL).textInputAutocapitalization(
                            .never
                        ).autocorrectionDisabled()
                        Button("下载并预览") { phone.loadFeed(address) }.disabled(address.isEmpty || phone.busy)
                        if phone.checking {
                            ProgressView()
                        } else if let draft = phone.preview {
                            Button("查看变更") { viewing = draft }
                        }
                        if !phone.checkResult.isEmpty { Text(phone.checkResult).font(.footnote) }
                        Text("请使用可信的公开 CSV 或 JSON 直链。确认后替换自选库并记住地址。勿在链接中包含密钥或个人信息。").font(.footnote)
                    }.navigationTitle("订阅自选库").navigationBarTitleDisplayMode(.inline)
                }
                if !data.imports.isEmpty {
                    Button("移除自选库与订阅", role: .destructive) {
                        var empty = PhoneData()
                        empty.overrides = data.overrides
                        phone.propose("移除自选库", empty)
                        viewing = phone.preview
                    }
                }
            } header: {
                Text("自选库")
            } footer: {
                Text("UTF-8 CSV 每行填写「号码,标签」，也支持 JSON。最多 5,000 条，文件上限 2 MB。导入将替换自选库及其订阅，不改变个人规则。")
            }.disabled(phone.busy)
            if let previous = phone.book.previousData {
                Section {
                    Button("回退到上一版号码库", systemImage: "clock.arrow.circlepath") {
                        phone.propose("回退号码库", previous)
                        viewing = phone.preview
                    }
                }.disabled(phone.busy)
            }
        }.navigationTitle("号码库与更新").navigationBarTitleDisplayMode(.inline)
            .onChange(of: phone.preview?.id) { _, value in if value != nil { viewing = phone.preview } }
            .sheet(item: $viewing) { draft in PhoneChanges(draft: draft) }
            .fileImporter(
                isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText, .json]
            ) { result in
                switch result {
                case .success(let file): phone.loadFeed(file: file)
                case .failure(let error): phone.checkResult = error.localizedDescription
                }
            }
    }
}

private struct PublicSources: View {
    @EnvironmentObject var phone: PhoneStore
    var body: some View {
        List {
            Section("银行官网 · 点按查看原文") {
                ForEach(phone.sources) { source in
                    if let url = URL(string: source.source) {
                        Link(destination: url) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(source.name)
                                Text(
                                    source.date
                                        + " · \(phone.config.data.overrides[source.id]?.count ?? source.numbers.count) 个号码"
                                ).foregroundStyle(.secondary).font(.footnote)
                            }
                        }
                    }
                }
            }
            Text("各表有重复号码，目录按完整号码去重。38 个服务热线的来源可在「查号码与标签」的详情页查看。")
        }.navigationTitle("公开来源").navigationBarTitleDisplayMode(.inline)
    }
}

private struct PhoneChanges: View {
    @EnvironmentObject var phone: PhoneStore
    @Environment(\.dismiss) private var dismiss
    let draft: PhonePreview
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(draft.summary).font(.headline)
                    if let host = URL(string: draft.data.address)?.host { LabeledContent("订阅", value: host) }
                    LabeledContent("自选库", value: "\(draft.data.imports.count) 个")
                    Text("按公开库和自选库合并计算。公开号码优先，个人规则保持不变。").font(.footnote)
                    if let error = phone.problem { Text(error).foregroundStyle(.orange) }
                }
                ForEach(draft.changes) { change in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(change.number).monospacedDigit()
                        Text(
                            (change.before.isEmpty ? "未收录" : change.before) + " → "
                                + (change.after.isEmpty ? "未收录" : change.after)
                        ).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }.navigationTitle(draft.title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("稍后") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("确认采用") {
                            var config = phone.config
                            config.data = draft.data
                            if phone.apply(config) { dismiss() }
                        }.disabled(phone.busy || draft.id != phone.preview?.id)
                    }
                }
        }
    }
}

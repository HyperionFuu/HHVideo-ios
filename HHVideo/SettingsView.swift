import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var playCenter: PlayCenter

    @State private var showEditor = false
    @State private var showImporter = false
    @State private var draft = ""
    @State private var directURL = ""
    @State private var message: String?
    @State private var confirmClearHistory = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.config.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                            Text(store.config.hostText)
                                .font(.system(size: 11.5))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                        Spacer()
                        Circle()
                            .fill(store.config.isConfigured ? Color.green : Color.gray)
                            .frame(width: 8, height: 8)
                    }
                    .padding(.vertical, 2)

                    Button {
                        draft = prettyJSON
                        showEditor = true
                    } label: {
                        Label("编辑源配置（JSON）", systemImage: "curlybraces")
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Label("从文件导入配置", systemImage: "doc.badge.plus")
                    }

                    Button {
                        applyFromClipboard()
                    } label: {
                        Label("用剪贴板里的内容", systemImage: "doc.on.clipboard")
                    }

                    Button {
                        draft = sampleJSON
                        showEditor = true
                    } label: {
                        Label("查看配置模板", systemImage: "square.dashed")
                    }

                    if let message = message {
                        Text(message)
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                    }
                } header: {
                    Text("内容源")
                } footer: {
                    Text("配置只存在本机。接口地址、请求头、各个接口路径和返回字段路径都能改，换别的源不用重新装包。")
                }

                Section {
                    TextField("https://…/movie.m3u8", text: $directURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.system(size: 13))

                    Button {
                        openDirect()
                    } label: {
                        Label("直接播放这个地址", systemImage: "play.circle")
                    }
                    .disabled(directURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("直接播放")
                } footer: {
                    Text("支持 HLS（.m3u8）与 mp4 / mov 等 AVPlayer 能解的地址。")
                }

                Section {
                    HStack {
                        Text("观看记录")
                        Spacer()
                        Text("\(store.history.count) 条")
                            .foregroundColor(.white.opacity(0.45))
                    }
                    Button(role: .destructive) {
                        confirmClearHistory = true
                    } label: {
                        Text("清空观看记录")
                    }
                } header: {
                    Text("播放记录")
                }

                Section {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(appVersion)
                            .foregroundColor(.white.opacity(0.45))
                    }
                    HStack {
                        Text("播放内核")
                        Spacer()
                        Text("AVPlayer / AVFoundation")
                            .foregroundColor(.white.opacity(0.45))
                    }
                } header: {
                    Text("关于")
                } footer: {
                    Text("HH短剧是纯播放器外壳，不内置、不存储、不分发任何内容；所有内容均来自你自行配置的第三方来源。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("设置")
            .sheet(isPresented: $showEditor) {
                editorSheet
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.json, .plainText, .text],
                          allowsMultipleSelection: false) { result in
                handleFileImport(result)
            }
            .alert("清空观看记录？", isPresented: $confirmClearHistory) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { store.clearHistory() }
            } message: {
                Text("只删本地记录，不影响源站数据。")
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - 编辑器

    private var editorSheet: some View {
        NavigationView {
            VStack(spacing: 0) {
                TextEditor(text: $draft)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .background(Color(red: 0.08, green: 0.08, blue: 0.09))
                    .padding(10)

                HStack(spacing: 12) {
                    Button("校验") {
                        message = validate(draft) ?? "格式没问题"
                    }
                    .buttonStyle(.bordered)

                    Button("保存并应用") {
                        applyJSON(draft)
                        showEditor = false
                    }
                    .buttonStyle(.borderedProminent)

                    Spacer()
                }
                .padding(12)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationTitle("源配置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { showEditor = false }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") { draft = "" }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - 行为

    private func openDirect() {
        let trimmed = directURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playCenter.item = PlayRequest(title: "直接播放", source: .direct(trimmed))
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                applyJSON(text)
                draft = text
            } else {
                message = "读不到这个文件"
            }
        case .failure(let error):
            message = "导入失败：\(error.localizedDescription)"
        }
    }

    private func applyFromClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            message = "剪贴板里没有文本"
            return
        }
        applyJSON(text)
        draft = text
    }

    private func applyJSON(_ text: String) {
        guard let data = text.data(using: .utf8) else {
            message = "文本编码失败"
            return
        }
        do {
            let cfg = try JSONDecoder().decode(SourceConfig.self, from: data)
            store.apply(cfg)
            message = cfg.isConfigured ? "已应用：\(cfg.name)" : "已保存，但接口地址还是空的"
        } catch {
            message = "解析失败：\(error.localizedDescription)"
        }
    }

    private func validate(_ text: String) -> String? {
        guard let data = text.data(using: .utf8) else { return "文本编码失败" }
        do {
            let cfg = try JSONDecoder().decode(SourceConfig.self, from: data)
            if !cfg.isConfigured { return "接口地址（baseURL）不能为空" }
            if cfg.endpoints.list.isEmpty { return "还没配列表接口 endpoints.list" }
            return nil
        } catch {
            return "JSON 解析失败：\(error.localizedDescription)"
        }
    }

    private var prettyJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? encoder.encode(store.config), let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "{}"
    }

    private var sampleJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? encoder.encode(SourceConfig.sample), let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "{}"
    }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }
}
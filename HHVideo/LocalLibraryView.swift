import SwiftUI
import UniformTypeIdentifiers

struct LocalFile: Identifiable, Hashable {
    var id: String { url.absoluteString }
    let url: URL
    let name: String
    let size: Int64
}

struct LocalLibraryView: View {

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var playCenter: PlayCenter

    @State private var files: [LocalFile] = []
    @State private var showImporter = false
    @State private var message: String?

    private var mediaDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Media", isDirectory: true)
    }

    var body: some View {
        NavigationView {
            List {
                if files.isEmpty {
                    Section {
                        HintCard(icon: "folder.badge.plus",
                                 title: "本地片库是空的",
                                 message: "点右上角「+」从「文件」里导入视频，\nmkv / avi 这类容器 iOS 可能解不了，\nmp4 / mov / m4v / ts 最稳。")
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                } else {
                    Section {
                        ForEach(files) { file in
                            Button {
                                playCenter.item = PlayRequest(title: file.name,
                                                              source: .direct(file.url.absoluteString))
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "film")
                                        .font(.system(size: 15))
                                        .foregroundColor(.white.opacity(0.6))
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(file.name)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(sizeText(file.size))
                                            .font(.system(size: 11))
                                            .foregroundColor(.white.opacity(0.45))
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle")
                                        .font(.system(size: 18))
                                        .foregroundColor(.white.opacity(0.5))
                                }
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: delete)
                    } header: {
                        Text("\(files.count) 个文件")
                    }
                }

                if let message = message {
                    Section {
                        Text(message)
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("本地")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie, .item],
                          allowsMultipleSelection: true) { result in
                handleImport(result)
            }
            .onAppear { reload() }
        }
        .navigationViewStyle(.stack)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            do {
                try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            } catch {
                message = "创建目录失败：\(error.localizedDescription)"
                return
            }
            var failed = 0
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let target = uniqueURL(for: url.lastPathComponent)
                do {
                    if FileManager.default.fileExists(atPath: target.path) {
                        try FileManager.default.removeItem(at: target)
                    }
                    try FileManager.default.copyItem(at: url, to: target)
                } catch {
                    failed += 1
                }
            }
            message = failed > 0 ? "\(failed) 个文件导入失败" : nil
            reload()
        case .failure(let error):
            message = "导入失败：\(error.localizedDescription)"
        }
    }

    private func uniqueURL(for name: String) -> URL {
        var candidate = mediaDirectory.appendingPathComponent(name)
        var index = 1
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) {
            let newName = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
            candidate = mediaDirectory.appendingPathComponent(newName)
            index += 1
        }
        return candidate
    }

    private func reload() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: mediaDirectory,
                                                      includingPropertiesForKeys: [.fileSizeKey],
                                                      options: [.skipsHiddenFiles]) else {
            files = []
            return
        }
        var result: [LocalFile] = []
        for url in items {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            result.append(LocalFile(url: url, name: url.lastPathComponent, size: Int64(size)))
        }
        files = result.sorted { $0.name < $1.name }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            let url = files[index].url
            try? FileManager.default.removeItem(at: url)
        }
        reload()
    }

    private func sizeText(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1024.0 / 1024.0
        if mb >= 1024 { return String(format: "%.2f GB", mb / 1024.0) }
        return String(format: "%.1f MB", mb)
    }
}
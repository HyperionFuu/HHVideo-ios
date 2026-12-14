import Foundation
import SwiftUI

struct HistoryItem: Codable, Identifiable, Hashable {
    var dramaId: String
    var title: String
    var cover: String
    var episodeIndex: Int
    var episodeId: String
    var position: Double
    var duration: Double
    var updatedAt: Double

    var id: String { "\(dramaId)#\(episodeIndex)" }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(position / duration, 0), 1)
    }
}

/// 全局状态：配置、列表、历史。
/// 刻意不用 @MainActor，避免 Swift 并发隔离在闭包里引发编译错误；
/// 所有 @Published 写入都通过 MainActor.run 或主队列完成。
final class AppStore: ObservableObject {

    @Published var config: SourceConfig {
        didSet { persistConfig() }
    }
    @Published var dramas: [Drama] = []
    @Published var categories: [CategoryItem] = []
    @Published var selectedCategory: String? = nil
    @Published var query: String = ""
    @Published var isLoading = false
    @Published var errorText: String?
    @Published var hasMore = true
    @Published var history: [HistoryItem] = []

    private var page = 1
    private let configKey = "hh.source.config.v1"
    private let historyKey = "hh.history.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: "hh.source.config.v1"),
           let cfg = try? JSONDecoder().decode(SourceConfig.self, from: data) {
            config = cfg
        } else {
            config = SourceConfig.empty
        }
        if let data = UserDefaults.standard.data(forKey: "hh.history.v1"),
           let items = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            history = items
        }
    }

    var api: ApiClient { ApiClient(config: config) }

    // MARK: - 配置

    func apply(_ newConfig: SourceConfig) {
        config = newConfig
        selectedCategory = nil
        dramas = []
        categories = []
        errorText = nil
        hasMore = true
        page = 1
    }

    private func persistConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
    }

    // MARK: - 列表

    func refresh() async {
        page = 1
        hasMore = true
        await loadCategoriesIfNeeded()
        await loadPage(reset: true)
    }

    func loadMoreIfNeeded(current item: Drama) async {
        let isLast = await MainActor.run { dramas.last?.id == item.id }
        guard isLast else { return }
        page += 1
        await loadPage(reset: false)
    }

    func selectCategory(_ id: String?) async {
        await MainActor.run {
            selectedCategory = id
            page = 1
            hasMore = true
            dramas = []
        }
        await loadPage(reset: true)
    }

    func search(_ text: String) async {
        await MainActor.run {
            query = text
            page = 1
            hasMore = true
            dramas = []
        }
        await loadPage(reset: true)
    }

    private func loadCategoriesIfNeeded() async {
        guard !config.endpoints.categories.isEmpty else { return }
        let already = await MainActor.run { !categories.isEmpty }
        if already { return }
        do {
            let items = try await api.fetchCategories()
            await MainActor.run { self.categories = items }
        } catch {
            // 分类失败不影响主列表
        }
    }

    func loadPage(reset: Bool) async {
        let configured = config.isConfigured
        guard configured else {
            await MainActor.run {
                errorText = "还没有配置内容源，去「设置」粘贴一份源配置。"
                isLoading = false
            }
            return
        }
        let busy = await MainActor.run { isLoading }
        if busy { return }
        await MainActor.run { isLoading = true }

        let currentPage = page
        let category = await MainActor.run { selectedCategory }
        let keyword = await MainActor.run { query }

        do {
            let items = try await api.fetchList(page: currentPage, category: category, query: keyword)
            await MainActor.run {
                if reset {
                    self.dramas = items
                } else {
                    let exist = Set(self.dramas.map { $0.id })
                    self.dramas += items.filter { !exist.contains($0.id) }
                }
                self.hasMore = items.count >= 20
                self.errorText = nil
                self.isLoading = false
            }
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            await MainActor.run {
                self.errorText = message
                if reset { self.dramas = [] }
                self.hasMore = false
                self.isLoading = false
            }
        }
    }

    // MARK: - 详情

    func detail(for drama: Drama) async throws -> DramaDetail {
        try await api.fetchDetail(drama)
    }

    // MARK: - 进度

    func record(drama: Drama, episode: Episode, position: Double, duration: Double) {
        guard position > 3, duration > 0 else { return }
        let item = HistoryItem(dramaId: drama.id, title: drama.title, cover: drama.cover,
                               episodeIndex: episode.index, episodeId: episode.id,
                               position: position, duration: duration,
                               updatedAt: Date().timeIntervalSince1970)
        history.removeAll { $0.dramaId == drama.id && $0.episodeIndex == episode.index }
        history.insert(item, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
        persistHistory()
    }

    func position(dramaId: String, episodeIndex: Int) -> Double {
        history.first { $0.dramaId == dramaId && $0.episodeIndex == episodeIndex }?.position ?? 0
    }

    func removeHistory(_ item: HistoryItem) {
        history.removeAll { $0.id == item.id }
        persistHistory()
    }

    func clearHistory() {
        history = []
        persistHistory()
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }
}
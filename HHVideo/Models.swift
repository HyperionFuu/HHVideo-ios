import Foundation

/// 一条内容（剧集 / 影片）的展示信息
struct Drama: Identifiable, Hashable {
    var id: String
    var title: String
    var cover: String
    var desc: String
    var episodeCount: Int
    var tags: [String]
    var score: String

    static func == (lhs: Drama, rhs: Drama) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// 单集
struct Episode: Identifiable, Hashable {
    var id: String
    var index: Int
    var title: String

    var displayName: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "第 \(index) 集" : t
    }
}

/// 分类
struct CategoryItem: Identifiable, Hashable {
    var id: String
    var name: String
}

/// 详情 = 内容 + 分集
struct DramaDetail {
    var drama: Drama
    var episodes: [Episode]
}

/// 播放任务
struct PlayRequest: Identifiable {
    let id = UUID()
    var title: String
    var source: PlaySource
}

enum PlaySource {
    /// 直接播放一个地址（http(s) / 本地文件）
    case direct(String)
    /// 由配置的接口按集取播放地址
    case drama(Drama, [Episode], Int)
}

/// 简单错误包装
struct AppError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}
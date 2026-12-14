import Foundation

/// 可配置内容源。
/// 全部字段都能在 JSON 里缺省，缺省时用内置默认值，保证用户手写配置不会因为少一个字段直接失败。
struct SourceConfig: Codable, Equatable {

    var name: String
    var baseURL: String
    var headers: [String: String]
    var endpoints: Endpoints
    var playbackMethod: String
    var map: FieldMap

    enum CodingKeys: String, CodingKey {
        case name, baseURL, headers, endpoints, playbackMethod, map
    }

    // MARK: - 接口模板

    struct Endpoints: Codable, Equatable {
        /// 分类列表，留空则隐藏分类栏
        var categories: String
        /// 首页 / 列表
        var list: String
        /// 按分类取列表
        var categoryList: String
        /// 搜索
        var search: String
        /// 详情（含分集）
        var detail: String
        /// 取某一集的播放地址
        var playback: String

        enum CodingKeys: String, CodingKey {
            case categories, list, categoryList, search, detail, playback
        }

        init(categories: String = "", list: String = "", categoryList: String = "",
             search: String = "", detail: String = "", playback: String = "") {
            self.categories = categories
            self.list = list
            self.categoryList = categoryList
            self.search = search
            self.detail = detail
            self.playback = playback
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Endpoints()
            categories = (try? c.decodeIfPresent(String.self, forKey: .categories)) ?? d.categories
            list = (try? c.decodeIfPresent(String.self, forKey: .list)) ?? d.list
            categoryList = (try? c.decodeIfPresent(String.self, forKey: .categoryList)) ?? d.categoryList
            search = (try? c.decodeIfPresent(String.self, forKey: .search)) ?? d.search
            detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? d.detail
            playback = (try? c.decodeIfPresent(String.self, forKey: .playback)) ?? d.playback
        }
    }

    // MARK: - 字段映射

    struct FieldMap: Codable, Equatable {
        /// 列表数组在响应里的路径
        var listPath: String
        var id: String
        var title: String
        var cover: String
        var desc: String
        var episodeCount: String
        var tags: String
        var score: String
        /// 详情里分集数组的路径
        var episodesPath: String
        var episodeId: String
        var episodeIndex: String
        var episodeTitle: String
        /// 播放地址在响应里的路径
        var playbackURLPath: String
        /// 分类数组的路径与字段
        var categoryListPath: String
        var categoryId: String
        var categoryName: String

        enum CodingKeys: String, CodingKey {
            case listPath, id, title, cover, desc, episodeCount, tags, score
            case episodesPath, episodeId, episodeIndex, episodeTitle
            case playbackURLPath, categoryListPath, categoryId, categoryName
        }

        init(listPath: String = "data",
             id: String = "id",
             title: String = "title",
             cover: String = "cover",
             desc: String = "summary",
             episodeCount: String = "episodeCount",
             tags: String = "tags",
             score: String = "score",
             episodesPath: String = "episodes",
             episodeId: String = "id",
             episodeIndex: String = "index",
             episodeTitle: String = "title",
             playbackURLPath: String = "url",
             categoryListPath: String = "data",
             categoryId: String = "id",
             categoryName: String = "name") {
            self.listPath = listPath
            self.id = id
            self.title = title
            self.cover = cover
            self.desc = desc
            self.episodeCount = episodeCount
            self.tags = tags
            self.score = score
            self.episodesPath = episodesPath
            self.episodeId = episodeId
            self.episodeIndex = episodeIndex
            self.episodeTitle = episodeTitle
            self.playbackURLPath = playbackURLPath
            self.categoryListPath = categoryListPath
            self.categoryId = categoryId
            self.categoryName = categoryName
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = FieldMap()
            listPath = (try? c.decodeIfPresent(String.self, forKey: .listPath)) ?? d.listPath
            id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? d.id
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? d.title
            cover = (try? c.decodeIfPresent(String.self, forKey: .cover)) ?? d.cover
            desc = (try? c.decodeIfPresent(String.self, forKey: .desc)) ?? d.desc
            episodeCount = (try? c.decodeIfPresent(String.self, forKey: .episodeCount)) ?? d.episodeCount
            tags = (try? c.decodeIfPresent(String.self, forKey: .tags)) ?? d.tags
            score = (try? c.decodeIfPresent(String.self, forKey: .score)) ?? d.score
            episodesPath = (try? c.decodeIfPresent(String.self, forKey: .episodesPath)) ?? d.episodesPath
            episodeId = (try? c.decodeIfPresent(String.self, forKey: .episodeId)) ?? d.episodeId
            episodeIndex = (try? c.decodeIfPresent(String.self, forKey: .episodeIndex)) ?? d.episodeIndex
            episodeTitle = (try? c.decodeIfPresent(String.self, forKey: .episodeTitle)) ?? d.episodeTitle
            playbackURLPath = (try? c.decodeIfPresent(String.self, forKey: .playbackURLPath)) ?? d.playbackURLPath
            categoryListPath = (try? c.decodeIfPresent(String.self, forKey: .categoryListPath)) ?? d.categoryListPath
            categoryId = (try? c.decodeIfPresent(String.self, forKey: .categoryId)) ?? d.categoryId
            categoryName = (try? c.decodeIfPresent(String.self, forKey: .categoryName)) ?? d.categoryName
        }
    }

    init(name: String = "未命名的源",
         baseURL: String = "",
         headers: [String: String] = [:],
         endpoints: Endpoints = Endpoints(),
         playbackMethod: String = "GET",
         map: FieldMap = FieldMap()) {
        self.name = name
        self.baseURL = baseURL
        self.headers = headers
        self.endpoints = endpoints
        self.playbackMethod = playbackMethod
        self.map = map
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SourceConfig()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? d.name
        baseURL = (try? c.decodeIfPresent(String.self, forKey: .baseURL)) ?? d.baseURL
        headers = (try? c.decodeIfPresent([String: String].self, forKey: .headers)) ?? d.headers
        endpoints = (try? c.decodeIfPresent(Endpoints.self, forKey: .endpoints)) ?? d.endpoints
        playbackMethod = (try? c.decodeIfPresent(String.self, forKey: .playbackMethod)) ?? d.playbackMethod
        map = (try? c.decodeIfPresent(FieldMap.self, forKey: .map)) ?? d.map
    }

    /// 是否已填好可用配置
    var isConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hostText: String {
        guard let u = URL(string: baseURL), let h = u.host else {
            return baseURL.isEmpty ? "未配置" : baseURL
        }
        return h
    }

    static let empty = SourceConfig()

    static let sample = SourceConfig(
        name: "示例源",
        baseURL: "https://api.example.com",
        headers: ["Accept": "application/json"],
        endpoints: Endpoints(
            categories: "/v1/categories",
            list: "/v1/videos?page={page}&size={size}",
            categoryList: "/v1/videos?category={category}&page={page}&size={size}",
            search: "/v1/search?q={query}&page={page}&size={size}",
            detail: "/v1/videos/{id}",
            playback: "/v1/videos/{id}/episodes/{episode}/play"
        ),
        playbackMethod: "GET",
        map: FieldMap()
    )
}
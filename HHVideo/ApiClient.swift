import Foundation

/// 按配置发请求、按配置解析字段的通用客户端
final class ApiClient {

    let config: SourceConfig

    init(config: SourceConfig) {
        self.config = config
    }

    // MARK: - URL 拼接

    func buildURL(template: String, values: [String: String]) -> URL? {
        var path = template
        for (key, value) in values {
            path = path.replacingOccurrences(of: "{\(key)}", with: value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value)
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        var base = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { return nil }
        if !(path.hasPrefix("/")) { path = "/" + path }
        while base.hasSuffix("/") { base.removeLast() }
        return URL(string: base + path)
    }

    // MARK: - 请求

    func request(url: URL, method: String = "GET", body: [String: Any]? = nil) async throws -> Any {
        var req = URLRequest(url: url)
        req.httpMethod = method.uppercased()
        req.timeoutInterval = 25
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        for (k, v) in config.headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw AppError("网络请求失败：\(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw AppError("服务器无响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AppError("服务器返回 HTTP \(http.statusCode)")
        }
        if data.isEmpty { return [String: Any]() }
        if let obj = try? JSONSerialization.jsonObject(with: data) {
            return obj
        }
        throw AppError("返回内容不是 JSON，可能地址不对")
    }

    // MARK: - 语义化接口

    func fetchCategories() async throws -> [CategoryItem] {
        let template = config.endpoints.categories
        guard !template.isEmpty else { return [] }
        guard let url = buildURL(template: template, values: [:]) else {
            throw AppError("接口地址无效")
        }
        let json = try await request(url: url)
        let m = config.map
        let rows = JsonPath.array(m.categoryListPath, in: json)
        var out: [CategoryItem] = []
        for row in rows {
            let id = JsonPath.string(m.categoryId, in: row)
            let name = JsonPath.string(m.categoryName, in: row)
            if !id.isEmpty, !name.isEmpty {
                out.append(CategoryItem(id: id, name: name))
            }
        }
        return out
    }

    func fetchList(page: Int, category: String?, query: String) async throws -> [Drama] {
        let m = config.map
        var template = config.endpoints.list
        if let category = category, !category.isEmpty, !config.endpoints.categoryList.isEmpty {
            template = config.endpoints.categoryList
        }
        if !query.isEmpty {
            guard !config.endpoints.search.isEmpty else { return [] }
            template = config.endpoints.search
        }
        guard !template.isEmpty else { throw AppError("还没配置列表接口") }
        guard let url = buildURL(template: template, values: [
            "page": String(page),
            "size": "24",
            "category": category ?? "",
            "query": query
        ]) else { throw AppError("接口地址无效") }

        let json = try await request(url: url)
        let rows = JsonPath.array(m.listPath, in: json)
        var out: [Drama] = []
        for row in rows {
            if let drama = makeDrama(row: row) { out.append(drama) }
        }
        return out
    }

    func makeDrama(row: Any) -> Drama? {
        let m = config.map
        let id = JsonPath.string(m.id, in: row)
        let title = JsonPath.string(m.title, in: row)
        guard !id.isEmpty, !title.isEmpty else { return nil }
        let count = JsonPath.int(m.episodeCount, in: row)
        return Drama(
            id: id,
            title: title,
            cover: JsonPath.string(m.cover, in: row),
            desc: JsonPath.string(m.desc, in: row),
            episodeCount: count > 0 ? count : 0,
            tags: JsonPath.stringArray(m.tags, in: row),
            score: JsonPath.string(m.score, in: row)
        )
    }

    func fetchDetail(_ drama: Drama) async throws -> DramaDetail {
        let m = config.map
        guard !config.endpoints.detail.isEmpty else {
            return DramaDetail(drama: drama, episodes: fallbackEpisodes(for: drama))
        }
        guard let url = buildURL(template: config.endpoints.detail, values: ["id": drama.id]) else {
            throw AppError("接口地址无效")
        }
        let json = try await request(url: url)
        var episodes: [Episode] = []
        let rows = JsonPath.array(m.episodesPath, in: json)
        for (i, row) in rows.enumerated() {
            let eid = JsonPath.string(m.episodeId, in: row)
            let idx = JsonPath.int(m.episodeIndex, in: row)
            let title = JsonPath.string(m.episodeTitle, in: row)
            episodes.append(Episode(id: eid.isEmpty ? String(i + 1) : eid,
                                    index: idx > 0 ? idx : i + 1,
                                    title: title))
        }
        var detail = drama
        if let first = rows.first, let mapped = makeDrama(row: first), !mapped.desc.isEmpty {
            detail.desc = mapped.desc
        }
        if episodes.isEmpty {
            episodes = fallbackEpisodes(for: drama)
        }
        return DramaDetail(drama: detail, episodes: episodes)
    }

    func fallbackEpisodes(for drama: Drama) -> [Episode] {
        let total = max(drama.episodeCount, 1)
        return (1...total).map { Episode(id: String($0), index: $0, title: "") }
    }

    /// 取某一集的播放地址
    func fetchPlayback(drama: Drama, episode: Episode) async throws -> URL {
        let template = config.endpoints.playback
        guard !template.isEmpty else { throw AppError("还没配置播放接口") }
        guard let url = buildURL(template: template, values: [
            "id": drama.id,
            "episode": String(episode.index),
            "episodeId": episode.id
        ]) else { throw AppError("接口地址无效") }

        let method = config.playbackMethod.uppercased() == "POST" ? "POST" : "GET"
        let json = try await request(url: url, method: method, body: method == "POST" ? [:] : nil)

        var raw = JsonPath.string(config.map.playbackURLPath, in: json)
        if raw.isEmpty {
            raw = JsonPath.string("url", in: json)
        }
        guard !raw.isEmpty else { throw AppError("接口没有返回播放地址") }
        if raw.hasPrefix("http") {
            guard let u = URL(string: raw) else { throw AppError("播放地址无效") }
            return u
        }
        // 相对地址：拼回 host
        if let base = URL(string: config.baseURL), let u = URL(string: raw, relativeTo: base) {
            return u
        }
        throw AppError("播放地址无效")
    }
}
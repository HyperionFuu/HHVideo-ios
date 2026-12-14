import SwiftUI

struct HomeView: View {

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var playCenter: PlayCenter

    @State private var searchText = ""

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if !store.config.isConfigured {
                        HintCard(icon: "link.badge.plus",
                                 title: "还没有配置内容源",
                                 message: "去「设置」粘贴或导入一份源配置（JSON），\n填好接口地址后回来自动加载。\n「本地」页也可以直接播手机里的视频。")
                    }

                    if !store.history.isEmpty {
                        historySection
                    }

                    if !store.categories.isEmpty {
                        categorySection
                    }

                    if let error = store.errorText, store.config.isConfigured {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundColor(.orange.opacity(0.9))
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cardBackground()
                    }

                    gridSection

                    if store.isLoading {
                        HStack {
                            Spacer()
                            ProgressView().tint(.white)
                            Spacer()
                        }
                        .padding(.vertical, 16)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 26)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("HH短剧")
            .navigationBarTitleDisplayMode(.large)
            .refreshable { await store.refresh() }
            .task {
                if store.config.isConfigured && store.dramas.isEmpty {
                    await store.refresh()
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索片名 / 标签")
            .onSubmit(of: .search) {
                Task { await store.search(searchText) }
            }
            .onChange(of: searchText) { newValue in
                if newValue.isEmpty && !store.query.isEmpty {
                    Task { await store.search("") }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - 继续观看

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("继续观看")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(store.history.prefix(10)) { item in
                        Button {
                            openHistory(item)
                        } label: {
                            HStack(spacing: 8) {
                                Color.clear
                                    .frame(width: 44, height: 60)
                                    .overlay(
                                        Group {
                                            if let url = URL(string: item.cover), !item.cover.isEmpty {
                                                AsyncImage(url: url) { phase in
                                                    if case .success(let image) = phase {
                                                        image.resizable().scaledToFill()
                                                    } else {
                                                        Color.white.opacity(0.08)
                                                    }
                                                }
                                            } else {
                                                Color.white.opacity(0.08)
                                            }
                                        }
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .frame(width: 96, alignment: .leading)
                                    Text("第 \(item.episodeIndex) 集 · \(Int(item.progress * 100))%")
                                        .font(.system(size: 10))
                                        .foregroundColor(.white.opacity(0.55))
                                }
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func openHistory(_ item: HistoryItem) {
        let drama = Drama(id: item.dramaId, title: item.title, cover: item.cover, desc: "",
                          episodeCount: max(item.episodeIndex, 1), tags: [], score: "")
        guard store.config.endpoints.detail.isEmpty == false || store.config.endpoints.playback.isEmpty == false else {
            return
        }
        let episode = Episode(id: item.episodeId, index: item.episodeIndex, title: "")
        playCenter.item = PlayRequest(title: item.title, source: .drama(drama, [episode], 0))
    }

    // MARK: - 分类

    private var categorySection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "全部", active: store.selectedCategory == nil) {
                    Task { await store.selectCategory(nil) }
                }
                ForEach(store.categories) { category in
                    chip(title: category.name, active: store.selectedCategory == category.id) {
                        Task { await store.selectCategory(category.id) }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                .foregroundColor(active ? .black : .white.opacity(0.8))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(active ? Color.white : Color.white.opacity(0.09))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 主网格

    private var gridSection: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(store.dramas) { drama in
                NavigationLink {
                    DetailView(drama: drama)
                } label: {
                    PosterCard(drama: drama)
                }
                .buttonStyle(.plain)
                .task {
                    await store.loadMoreIfNeeded(current: drama)
                }
            }
        }
    }
}
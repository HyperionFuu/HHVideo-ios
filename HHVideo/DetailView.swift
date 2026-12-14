import SwiftUI

struct DetailView: View {

    let drama: Drama
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var playCenter: PlayCenter

    @State private var detail: DramaDetail?
    @State private var loading = true
    @State private var errorText: String?

    private let episodeColumns = [GridItem(.adaptive(minimum: 62), spacing: 8)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if !drama.desc.isEmpty {
                    Text(drama.desc)
                        .font(.system(size: 12.5))
                        .foregroundColor(.white.opacity(0.62))
                        .lineSpacing(4)
                        .lineLimit(6)
                }

                if let error = errorText {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                }

                episodeSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(drama.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Color.clear
                .frame(width: 118, height: 158)
                .overlay(
                    Group {
                        if let url = URL(string: drama.cover), !drama.cover.isEmpty {
                            AsyncImage(url: url) { phase in
                                if case .success(let image) = phase {
                                    image.resizable().scaledToFill()
                                } else {
                                    Color.white.opacity(0.07)
                                }
                            }
                        } else {
                            Color.white.opacity(0.07)
                        }
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text(drama.title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    if !drama.score.isEmpty {
                        Text(drama.score)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.yellow)
                    }
                    if let detail = detail {
                        Text("共 \(detail.episodes.count) 集")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.6))
                    } else if drama.episodeCount > 0 {
                        Text("共 \(drama.episodeCount) 集")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }

                if !drama.tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(drama.tags.prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 10.5))
                                .foregroundColor(.white.opacity(0.7))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.09))
                                .clipShape(Capsule())
                        }
                    }
                }

                Button {
                    playCurrent()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(playButtonTitle)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.white)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(detail == nil)
                .opacity(detail == nil ? 0.5 : 1)
            }

            Spacer(minLength: 0)
        }
    }

    private var playButtonTitle: String {
        let saved = lastPosition()
        if saved > 5 {
            return "从第 \(savedEpisode()) 集 \(timeText(saved)) 继续"
        }
        return "播放第 1 集"
    }

    private func lastPosition() -> Double {
        guard let candidate = store.history.first(where: { $0.dramaId == drama.id }) else { return 0 }
        return candidate.position
    }

    private func savedEpisode() -> Int {
        store.history.first(where: { $0.dramaId == drama.id })?.episodeIndex ?? 1
    }

    private func playCurrent() {
        guard let detail = detail else { return }
        var start = 0
        if let item = store.history.first(where: { $0.dramaId == drama.id }),
           let idx = detail.episodes.firstIndex(where: { $0.index == item.episodeIndex }) {
            start = idx
        }
        playCenter.item = PlayRequest(title: detail.drama.title,
                                      source: .drama(detail.drama, detail.episodes, start))
    }

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("选集")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                if loading {
                    ProgressView().scaleEffect(0.7).tint(.white)
                }
            }

            if let detail = detail {
                LazyVGrid(columns: episodeColumns, spacing: 8) {
                    ForEach(Array(detail.episodes.enumerated()), id: \.element.id) { pair in
                        Button {
                            playCenter.item = PlayRequest(title: detail.drama.title,
                                                          source: .drama(detail.drama, detail.episodes, pair.offset))
                        } label: {
                            Text("\(pair.element.index)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if loading {
                Text("正在加载分集…")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
    }

    private func load() async {
        if detail != nil { return }
        do {
            let result = try await store.detail(for: drama)
            await MainActor.run {
                self.detail = result
                self.loading = false
                self.errorText = nil
            }
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            let fallback = DramaDetail(drama: drama, episodes: store.api.fallbackEpisodes(for: drama))
            await MainActor.run {
                self.detail = fallback
                self.loading = false
                self.errorText = message
            }
        }
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
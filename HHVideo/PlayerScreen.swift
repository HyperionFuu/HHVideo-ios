import SwiftUI
import AVFoundation

/// 全屏播放页：AVPlayer 内核 + 自定义控制层 + 手势
struct PlayerScreen: View {

    let request: PlayRequest

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: PlayerModel

    @State private var controlsVisible = true
    @State private var hideToken = UUID()
    @State private var scrubPreview: Double? = nil
    @State private var dragStartTime: Double = 0
    @State private var dragMode: DragMode = .none
    @State private var brightnessHUD: CGFloat? = nil
    @State private var brightnessOrigin: CGFloat = 1
    @State private var showEpisodes = false
    @State private var landscapeLocked = false
    @State private var started = false

    private enum DragMode { case none, seek, brightness }

    init(request: PlayRequest) {
        self.request = request
        _model = StateObject(wrappedValue: PlayerModel(request: request))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            PlayerLayerView(player: model.player)
                .ignoresSafeArea()

            gestureLayer

            if model.isBuffering && model.errorText == nil {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.2)
            }

            if let text = model.errorText {
                errorOverlay(text)
            }

            if controlsVisible {
                controlLayer
                    .transition(.opacity)
            }

            if let level = brightnessHUD {
                brightnessOverlay(level)
            }

            if let target = scrubPreview {
                scrubOverlay(target)
            }
        }
        .background(Color.black)
        .statusBar(hidden: true)
        .onAppear(perform: setup)
        .onDisappear {
            model.pause()
            OrientationHelper.lockPortrait()
        }
        .sheet(isPresented: $showEpisodes) {
            episodeSheet
        }
    }

    // MARK: - 手势层

    private var gestureLayer: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    model.togglePlay()
                    revealControls()
                }
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        controlsVisible.toggle()
                    }
                    if controlsVisible { scheduleHide() }
                }
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in handleDrag(value, size: geo.size) }
                        .onEnded { _ in handleDragEnd() }
                )
        }
        .ignoresSafeArea()
    }

    private func handleDrag(_ value: DragGesture.Value, size: CGSize) {
        let dx = value.translation.width
        let dy = value.translation.height

        if dragMode == .none {
            if abs(dx) > abs(dy) {
                dragMode = .seek
                dragStartTime = model.currentTime
                revealControls()
            } else {
                dragMode = .brightness
                brightnessOrigin = UIScreen.main.brightness
            }
        }

        if dragMode == .seek {
            let span = model.duration > 0 ? min(max(model.duration, 60), 900) : 300
            let delta = Double(dx / max(size.width, 1)) * span
            var target = dragStartTime + delta
            if model.duration > 0 { target = min(target, model.duration) }
            scrubPreview = max(0, target)
            cancelHide()
        } else if dragMode == .brightness {
            let delta = CGFloat(-dy / max(size.height, 1)) * 1.2
            let level = min(max(brightnessOrigin + delta, 0.05), 1.0)
            UIScreen.main.brightness = level
            brightnessHUD = level
        }
    }

    private func handleDragEnd() {
        if dragMode == .seek, let target = scrubPreview {
            model.seek(to: target)
        }
        scrubPreview = nil
        brightnessHUD = nil
        dragMode = .none
        scheduleHide()
    }

    // MARK: - 控制层

    private var controlLayer: some View {
        VStack(spacing: 0) {
            topBar
                .background(
                    LinearGradient(colors: [Color.black.opacity(0.75), Color.black.opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .top)
                )

            Spacer(minLength: 0)

            centerBar

            Spacer(minLength: 0)

            bottomBar
                .background(
                    LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.85)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .bottom)
                )
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                close()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .padding(10)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(model.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                if let episode = model.currentEpisode {
                    Text("第 \(episode.index) 集 · 共 \(model.episodes.count) 集")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.65))
                }
            }

            Spacer(minLength: 0)

            Button {
                landscapeLocked.toggle()
                OrientationHelper.set(landscapeLocked ? .landscape : .allButUpsideDown)
            } label: {
                Image(systemName: landscapeLocked ? "rectangle.portrait" : "rectangle.landscape.rotate")
                    .font(.system(size: 16, weight: .medium))
                    .padding(10)
            }

            if model.hasEpisodes {
                Button {
                    showEpisodes = true
                    cancelHide()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 16, weight: .medium))
                        .padding(10)
                }
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }

    private var centerBar: some View {
        HStack(spacing: 46) {
            Button {
                model.playPrevious()
                revealControls()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 22))
                    .opacity(model.index > 0 ? 1 : 0.3)
            }
            .disabled(model.index <= 0)

            Button {
                model.togglePlay()
                revealControls()
            } label: {
                Image(systemName: model.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 58))
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
            }

            Button {
                model.playNext()
                revealControls()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 22))
                    .opacity(model.index + 1 < model.episodes.count ? 1 : 0.3)
            }
            .disabled(model.index + 1 >= model.episodes.count)
        }
        .foregroundColor(.white)
    }

    private var bottomBar: some View {
        VStack(spacing: 4) {
            progressBar

            HStack(spacing: 6) {
                Text(timeText(model.currentTime))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                Text("/")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.45))
                Text(timeText(model.duration))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.75))

                Spacer(minLength: 0)

                speedMenu

                Button {
                    landscapeLocked.toggle()
                    OrientationHelper.set(landscapeLocked ? .landscape : .allButUpsideDown)
                } label: {
                    Image(systemName: landscapeLocked ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 15, weight: .medium))
                        .padding(.leading, 12)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let progress = model.duration > 0
                ? min(max((scrubPreview ?? model.currentTime) / model.duration, 0), 1)
                : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.white)
                    .frame(width: max(0, width * CGFloat(progress)), height: 4)
                Circle()
                    .fill(Color.white)
                    .frame(width: 13, height: 13)
                    .offset(x: max(0, min(width - 13, width * CGFloat(progress) - 6.5)))
                    .shadow(color: .black.opacity(0.3), radius: 2)
            }
            .frame(height: 26)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        cancelHide()
                        guard model.duration > 0 else { return }
                        let ratio = min(max(value.location.x / max(width, 1), 0), 1)
                        scrubPreview = Double(ratio) * model.duration
                    }
                    .onEnded { value in
                        guard model.duration > 0 else { scrubPreview = nil; return }
                        let ratio = min(max(value.location.x / max(width, 1), 0), 1)
                        model.seek(to: Double(ratio) * model.duration)
                        scrubPreview = nil
                        scheduleHide()
                    }
            )
        }
        .frame(height: 26)
        .padding(.horizontal, 12)
    }

    private var speedMenu: some View {
        Menu {
            ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                Button {
                    model.setRate(Float(value))
                    revealControls()
                } label: {
                    if abs(Double(model.rate) - value) < 0.01 {
                        Label(rateText(value), systemImage: "checkmark")
                    } else {
                        Text(rateText(value))
                    }
                }
            }
        } label: {
            Text(rateText(Double(model.rate)))
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.16))
                .clipShape(Capsule())
        }
    }

    // MARK: - 弹层

    private var episodeSheet: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 10)], spacing: 10) {
                    ForEach(Array(model.episodes.enumerated()), id: \.element.id) { pair in
                        Button {
                            showEpisodes = false
                            let target = pair.offset
                            Task { await model.openEpisode(target) }
                            revealControls()
                        } label: {
                            Text("\(pair.element.index)")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(pair.offset == model.index ? Color.accentColor : Color.white.opacity(0.1))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(red: 0.07, green: 0.07, blue: 0.08).ignoresSafeArea())
            .navigationTitle("选集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showEpisodes = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func errorOverlay(_ text: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 30))
                .foregroundColor(.orange)
            Text(text)
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.85))
                .padding(.horizontal, 30)
            HStack(spacing: 12) {
                Button("重试") {
                    let current = model.index
                    Task { await model.openEpisode(current) }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.16))
                .clipShape(Capsule())

                Button("返回") { close() }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.16))
                    .clipShape(Capsule())
            }
            .foregroundColor(.white)
            .font(.system(size: 13, weight: .medium))
        }
    }

    private func brightnessOverlay(_ level: CGFloat) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 20))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25)).frame(width: 120, height: 4)
                Capsule().fill(Color.white).frame(width: 120 * level, height: 4)
            }
        }
        .foregroundColor(.white)
        .padding(16)
        .background(Color.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func scrubOverlay(_ target: Double) -> some View {
        VStack(spacing: 6) {
            Text(timeText(target))
                .font(.system(size: 24, weight: .semibold).monospacedDigit())
            Text("/ " + timeText(model.duration))
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.6))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 行为

    private func setup() {
        guard !started else { return }
        started = true
        OrientationHelper.allowAll()
        model.api = store.api
        model.onRecord = { drama, episode, position, duration in
            store.record(drama: drama, episode: episode, position: position, duration: duration)
        }
        var resume: Double = 0
        if let drama = model.drama, let episode = model.currentEpisode {
            resume = store.position(dramaId: drama.id, episodeIndex: episode.index)
        }
        model.start(resumeAt: resume)
        scheduleHide()
    }

    private func close() {
        model.pause()
        OrientationHelper.lockPortrait()
        dismiss()
    }

    private func revealControls() {
        withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = true }
        scheduleHide()
    }

    private func scheduleHide() {
        let token = UUID()
        hideToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            guard hideToken == token else { return }
            withAnimation(.easeInOut(duration: 0.25)) { controlsVisible = false }
        }
    }

    private func cancelHide() {
        hideToken = UUID()
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private func rateText(_ value: Double) -> String {
        if abs(value - 1.0) < 0.01 { return "倍速" }
        return String(format: "%gx", value)
    }
}
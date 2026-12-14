import SwiftUI

struct RootView: View {

    @EnvironmentObject private var store: AppStore
    @StateObject private var playCenter = PlayCenter()

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("首页", systemImage: "play.rectangle.on.rectangle") }

            LocalLibraryView()
                .tabItem { Label("本地", systemImage: "folder") }

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .tint(Color(red: 1.0, green: 0.35, blue: 0.45))
        .environmentObject(playCenter)
        .fullScreenCover(item: $playCenter.item) { item in
            PlayerScreen(request: item)
                .environmentObject(store)
                .environmentObject(playCenter)
        }
    }
}
import SwiftUI

@main
struct CloudFileSearchApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.automatic)
        .windowResizability(.contentMinSize)
        .commands {
            // 移除預設的 New Window 選單（此 app 不需要）
            CommandGroup(replacing: .newItem) {}
        }
    }
}

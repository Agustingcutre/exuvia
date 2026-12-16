import SwiftUI
import ExuviaFeatures

/// EXUVIA — Leave your old self behind.
/// The app target is intentionally thin: everything lives in ExuviaKit.
@main
struct ExuviaApp: App {
    @State private var model = AppModel.live()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}

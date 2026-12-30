import CheckdownUI
import SwiftUI

@main struct CheckdownApp: App {
    @State private var model = AppModel()
    var body: some Scene { WindowGroup { RootView(model: model) } }
}

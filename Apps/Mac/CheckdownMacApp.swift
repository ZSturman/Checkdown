import CheckdownUI
import SwiftUI

@main struct CheckdownMacApp: App {
    @State private var model = AppModel()
    var body: some Scene {
        Window("Checkdown", id: "main") { RootView(model: model).frame(minWidth: 480, idealWidth: 540, minHeight: 640, idealHeight: 820) }
            .windowResizability(.contentMinSize)
    }
}

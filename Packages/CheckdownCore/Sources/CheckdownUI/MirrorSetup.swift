#if os(macOS)
import SwiftUI
import MirrorKit

/// The steps needed before the Mac can play on the iPhone, each with its current state.
struct MirrorSetup: View {
    @State private var isOpen = false
    @State private var canRecord = false
    @State private var canClick = false

    var body: some View {
        Section {
            step("1. Allow Screen Recording", "So Checkdown can see the iPhone Mirroring window.", isDone: canRecord, button: "Allow…", action: MirroredPhone.askToRecordScreen)
            step("2. Allow Accessibility", "So Checkdown can click for you.", isDone: canClick, button: "Allow…", action: MirroredPhone.askToClick)
            step("3. Open iPhone Mirroring", "Your iPhone must be locked, nearby and signed in to the same Apple Account.", isDone: isOpen, button: "Open", action: MirroredPhone.openMirroring)
            VStack(alignment: .leading, spacing: 3) {
                Text("4. Open the table on your iPhone").font(.headline)
                Text("In the mirroring window, open Checkdown and click Play it yourself. Then press Start here.").font(.subheadline).foregroundStyle(.secondary)
            }
        } header: { Text("Setup") } footer: {
            Text("While it plays, Checkdown moves the pointer and keeps iPhone Mirroring in front. Press Escape at any time to stop. iPhone Mirroring is not available in the European Union.")
        }
        .task {
            while !Task.isCancelled {
                isOpen = MirroredPhone.isMirroringRunning
                canRecord = MirroredPhone.canRecordScreen
                canClick = MirroredPhone.canClick
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func step(_ title: String, _ text: String, isDone: Bool, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary) }
            Spacer()
            if isDone { Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(Color.felt) } else { Button(button, action: action) }
        }
    }
}
#endif

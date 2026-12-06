// Standalone DAT testbed source. This file is excluded from TimeBiteiOS.
import Foundation
import MWDATCore
import MWDATDisplay
import TimeBiteCore

@MainActor
final class TimeBiteDisplaySession {
    var onCreateAction: (() -> Void)? // Ask the paired iPhone to capture speech and create.
    var onToggleTimer: ((UUID) -> Void)?
    private var session: DeviceSession?
    private var display: Display?
    private var displayStateToken: AnyListenerToken?
    private var latest: CompanionState?

    func connect() async throws {
        let wearables = Wearables.shared
        let selector = AutoDeviceSelector(wearables: wearables, filter: { $0.supportsDisplay() })
        let session = try wearables.createSession(deviceSelector: selector)
        self.session = session
        let started = Task {
            for await state in session.stateStream() where state == .started { return }
        }
        do { try session.start(); await started.value }
        catch { started.cancel(); throw error }
        let display = try session.addDisplay()
        self.display = display
        displayStateToken = display.statePublisher.listen { [weak self] state in
            guard state == .started else { return }
            Task { @MainActor in await self?.render() }
        }
        display.start()
    }

    func update(_ snapshot: CompanionState) async {
        latest = snapshot
        await render()
    }

    private func percent(_ period: CompanionPeriod) -> String {
        "\(Int((period.capturedSeconds / max(1, period.budgetSeconds) * 100).rounded()))%"
    }

    private func render() async {
        guard let display, let latest else { return }
        do {
            try await display.send(
                FlexBox(direction: .column, spacing: 12) {
                    Text("TimeBite", style: .heading)
                    Text("Create Action", style: .body)
                    Button(label: "Create Action", style: .primary, onClick: { [weak self] in
                        self?.onCreateAction?()
                    })
                    Text("TimeBite actions", style: .heading)
                    for action in latest.actions.prefix(3) {
                        Text(action.title, style: .body)
                        Button(label: action.session?.status == .running ? "Pause" : "Start", style: .secondary, onClick: { [weak self] in
                            self?.onToggleTimer?(action.id)
                        })
                    }
                    Text("Day summary", style: .heading)
                    for period in latest.periods {
                        Text("\(period.name) \(percent(period))", style: .body)
                    }
                }.padding(24).background(.card)
            )
        } catch { print("TimeBite Display send failed: \(error)") }
    }

    func disconnect() {
        display?.stop()
        session?.stop()
        displayStateToken = nil
        display = nil
        session = nil
    }
}

import SceneKit
import SwiftUI

struct ContentView: View {
    @StateObject private var model = GameViewModel()

    var body: some View {
        ZStack {
            GameSceneView(scene: model.gameScene)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer()
                if model.state.isPlaying {
                    bottomBar
                }
            }
            .padding(.horizontal, 34)
            .padding(.top, 24)
            .padding(.bottom, 22)

            if !model.state.isPlaying {
                startOverlay
            }
        }
        .preferredColorScheme(.light)
        .background(Color(red: 0.79, green: 0.88, blue: 0.91))
        .onReceive(NotificationCenter.default.publisher(for: .pauseRequested)) { _ in
            model.togglePause()
        }
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 9) {
                    Image(systemName: "snowflake")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color(red: 0.82, green: 0.43, blue: 0.29))
                    Text("ALPINE DRIFT")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(Color(red: 0.20, green: 0.30, blue: 0.34))
                }
                Text("A little winter work in the Austrian Alps")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))

            Spacer()

            HStack(spacing: 9) {
                metric(title: "CLEARED", value: "\(model.state.cleared) / \(model.state.target)", icon: "sparkles")
                metric(title: "SCORE", value: "\(model.state.score)", icon: "star.fill")
                metric(title: "COMBO", value: "×\(model.state.multiplier)", icon: "bolt.fill")
            }

            Button {
                model.toggleMusic()
            } label: {
                Image(systemName: model.audioIsPlaying ? "music.note" : "music.note.slash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(red: 0.26, green: 0.39, blue: 0.42))
                    .frame(width: 46, height: 46)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
            }
            .buttonStyle(.plain)
            .help(model.audioIsPlaying ? "Turn music off" : "Turn music on")
        }
    }

    private func metric(title: String, value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color(red: 0.82, green: 0.47, blue: 0.30))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(red: 0.20, green: 0.30, blue: 0.34))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
    }

    private var bottomBar: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text("GARAGE")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.7)
                    .foregroundStyle(Color(red: 0.25, green: 0.36, blue: 0.39))
                HStack(spacing: 8) {
                    upgradeButton(
                        title: "Wider blade",
                        detail: "LVL \(model.state.bladeLevel)  ·  \(model.state.bladeLevel * 100) pts",
                        icon: "arrow.left.and.right",
                        canBuy: model.state.bladeLevel < 5 && model.state.score >= model.state.bladeLevel * 100,
                        action: model.purchaseBlade
                    )
                    upgradeButton(
                        title: "Engine tune",
                        detail: "LVL \(model.state.engineLevel)  ·  \(model.state.engineLevel * 100) pts",
                        icon: "gauge.with.needle",
                        canBuy: model.state.engineLevel < 5 && model.state.score >= model.state.engineLevel * 100,
                        action: model.purchaseEngine
                    )
                }
            }
            .padding(15)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))

            Spacer()

            HStack(spacing: 14) {
                controlPill("WASD / ARROWS", label: "DRIVE")
                controlPill("SPACE", label: "PAUSE")
            }
            .padding(15)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
        }
    }

    private func upgradeButton(title: String, detail: String, icon: String, canBuy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(canBuy ? Color(red: 0.82, green: 0.43, blue: 0.29) : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12, weight: .bold, design: .rounded))
                    Text(detail).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(Color.white.opacity(canBuy ? 0.78 : 0.45), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(!canBuy)
    }

    private func controlPill(_ key: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(key)
                .font(.system(size: 11, weight: .black, design: .rounded).monospaced())
                .foregroundStyle(Color(red: 0.21, green: 0.32, blue: 0.35))
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 42)
    }

    private var startOverlay: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: model.state.isComplete ? "sun.max.fill" : "snowflake")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(Color(red: 0.85, green: 0.49, blue: 0.31))
                    .symbolEffect(.pulse, options: .repeating)
                Text(overlayTitle)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.18, green: 0.29, blue: 0.33))
                Text(overlayMessage)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 0.35, green: 0.44, blue: 0.46))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 365)
                Button {
                    model.start()
                } label: {
                    HStack(spacing: 9) {
                        Text(model.state.isComplete ? "PLOW AGAIN" : (model.state.hasStarted ? "BACK TO ROAD" : "START PLOWING"))
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 15)
                    .background(Color(red: 0.78, green: 0.40, blue: 0.27), in: Capsule())
                }
                .buttonStyle(.plain)
                Text(model.state.hasStarted && !model.state.isComplete
                    ? "Press Space to pause or continue"
                    : "WASD or arrow keys to steer  ·  Clear 24 snowdrifts")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 38)
            .padding(.vertical, 32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
            .shadow(color: Color(red: 0.22, green: 0.34, blue: 0.37).opacity(0.16), radius: 34, y: 17)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.27, green: 0.38, blue: 0.40).opacity(0.12))
    }

    private var overlayTitle: String {
        if model.state.isComplete { return "Lovely work." }
        return model.state.hasStarted ? "Taking a breather." : "A quiet road awaits."
    }

    private var overlayMessage: String {
        if model.state.isComplete {
            return "The pass is clear. You made \(model.state.score) points."
        }
        return model.state.hasStarted
            ? "The snow can wait. Ready to head back out?"
            : "Clear the pass, build a combo, and make this little plow your own."
    }
}

private struct GameSceneView: NSViewRepresentable {
    let scene: GameScene

    func makeNSView(context: Context) -> FocusableSceneView {
        let view = FocusableSceneView()
        view.scene = scene
        view.delegate = scene
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.backgroundColor = NSColor(red: 0.74, green: 0.84, blue: 0.88, alpha: 1)
        scene.onRequestInputFocus = { [weak view] in
            DispatchQueue.main.async {
                guard let view, let window = view.window else { return }
                window.makeFirstResponder(view)
            }
        }
        return view
    }

    func updateNSView(_ view: FocusableSceneView, context: Context) {
        if view.scene !== scene {
            view.scene = scene
        }
    }
}

private final class FocusableSceneView: SCNView {
    private var keyboardMonitor: Any?
    private var windowObserver: NSObjectProtocol?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let keyboardMonitor {
            NSEvent.removeMonitor(keyboardMonitor)
            self.keyboardMonitor = nil
        }
        if let windowObserver {
            NotificationCenter.default.removeObserver(windowObserver)
            self.windowObserver = nil
        }
        guard let window else { return }

        window.makeFirstResponder(self)
        keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            if event.type == .keyDown && event.keyCode == 49 {
                NotificationCenter.default.post(name: .pauseRequested, object: nil)
                return nil
            }
            guard Self.movementKeys.contains(event.keyCode) else { return event }
            self.sceneAsGame?.setKey(event.keyCode, pressed: event.type == .keyDown)
            return nil
        }
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            self?.sceneAsGame?.clearKeys()
        }
    }

    deinit {
        if let keyboardMonitor {
            NSEvent.removeMonitor(keyboardMonitor)
        }
        if let windowObserver {
            NotificationCenter.default.removeObserver(windowObserver)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 {
            NotificationCenter.default.post(name: .pauseRequested, object: nil)
            return
        }
        guard Self.movementKeys.contains(event.keyCode) else {
            super.keyDown(with: event)
            return
        }
        sceneAsGame?.setKey(event.keyCode, pressed: true)
    }

    override func keyUp(with event: NSEvent) {
        sceneAsGame?.setKey(event.keyCode, pressed: false)
    }

    private var sceneAsGame: GameScene? { scene as? GameScene }
    private static let movementKeys: Set<UInt16> = [0, 1, 2, 13, 123, 124, 125, 126]
}

extension Notification.Name {
    static let pauseRequested = Notification.Name("AlpinePlow.pauseRequested")
}

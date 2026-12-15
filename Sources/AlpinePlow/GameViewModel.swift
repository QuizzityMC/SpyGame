import AppKit
import Combine
import Foundation

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var state = GameState()
    let gameScene = GameScene()

    private let audio = AudioEngine()
    private var clearObserver: NSObjectProtocol?
    private var windowObserver: NSObjectProtocol?
    private var keyboardMonitor: Any?

    init() {
        gameScene.onStateChanged = { [weak self] state in
            DispatchQueue.main.async {
                self?.state = state
            }
        }
        clearObserver = NotificationCenter.default.addObserver(
            forName: .snowCleared,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let multiplier = notification.object as? Int ?? 1
            Task { @MainActor in
                self?.audio.playSnowChime(multiplier: multiplier)
            }
        }
        keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, event.window?.isKeyWindow == true else { return event }
            if event.type == .keyDown && event.keyCode == 49 {
                self.togglePause()
                return nil
            }
            guard Self.movementKeys.contains(event.keyCode) else { return event }
            self.gameScene.setKey(event.keyCode, pressed: event.type == .keyDown)
            return nil
        }
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.gameScene.clearKeys()
            }
        }
    }

    deinit {
        if let clearObserver {
            NotificationCenter.default.removeObserver(clearObserver)
        }
        if let windowObserver {
            NotificationCenter.default.removeObserver(windowObserver)
        }
        if let keyboardMonitor {
            NSEvent.removeMonitor(keyboardMonitor)
        }
    }

    func start() {
        gameScene.beginGame()
        audioIsPlaying = audio.startMusic()
    }

    func purchaseBlade() {
        gameScene.purchaseBlade()
    }

    func purchaseEngine() {
        gameScene.purchaseEngine()
    }

    func togglePause() {
        gameScene.togglePause()
    }

    func toggleMusic() {
        if audioIsPlaying {
            audio.stopMusic()
            audioIsPlaying = false
        } else {
            audioIsPlaying = audio.startMusic()
        }
    }

    @Published private(set) var audioIsPlaying = false

    private static let movementKeys: Set<UInt16> = [0, 1, 2, 13, 123, 124, 125, 126]
}

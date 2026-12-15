import Combine
import Foundation

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var state = GameState()
    let gameScene = GameScene()

    private let audio = AudioEngine()
    private var clearObserver: NSObjectProtocol?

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
    }

    deinit {
        if let clearObserver {
            NotificationCenter.default.removeObserver(clearObserver)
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
}

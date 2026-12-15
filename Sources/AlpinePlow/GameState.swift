import Foundation

struct GameState {
    var score = 0
    var cleared = 0
    var combo = 0
    var multiplier = 1
    var bladeLevel = 1
    var engineLevel = 1
    var hasStarted = false
    var isPlaying = false
    var isComplete = false
    var elapsed = 0.0
    var credits: Int { score }
    let target = 24
}

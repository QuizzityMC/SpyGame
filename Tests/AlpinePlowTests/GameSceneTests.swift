import XCTest
@testable import AlpinePlow

final class GameSceneTests: XCTestCase {
    func testWKeyMovesPlowForward() {
        let scene = GameScene()
        scene.beginGame()
        let startingZ = scene.vehiclePosition.z

        scene.setKey(13, pressed: true)
        scene.updateMovement(delta: 0.1)

        XCTAssertLessThan(scene.vehiclePosition.z, startingZ)
    }

    func testDKeyMovesPlowRight() {
        let scene = GameScene()
        scene.beginGame()
        let startingX = scene.vehiclePosition.x

        scene.setKey(2, pressed: true)
        scene.updateMovement(delta: 0.1)

        XCTAssertGreaterThan(scene.vehiclePosition.x, startingX)
    }

    func testPlowStaysOnTheRoad() {
        let scene = GameScene()
        scene.beginGame()
        scene.setKey(0, pressed: true)

        for _ in 0..<120 {
            scene.updateMovement(delta: 0.05)
        }

        XCTAssertGreaterThanOrEqual(scene.vehiclePosition.x, -4.31)
    }
}

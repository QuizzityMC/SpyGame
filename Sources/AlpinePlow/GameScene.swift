import SceneKit

final class GameScene: SCNScene, SCNSceneRendererDelegate {
    var onStateChanged: ((GameState) -> Void)?
    private(set) var state = GameState()

    private let plow = SCNNode()
    private let blade = SCNNode()
    private var snowPatches: [SCNNode] = []
    private var pressedKeys: Set<UInt16> = []
    private var lastUpdate = 0.0
    private var lastClear = -10.0
    private var lastSnapshot = 0.0
    private var comboCount = 0
    private var spawnTimer = 0.0

    private let roadHalfWidth: Float = 5.5
    private var bladeWidth: Float { 3.2 + Float(state.bladeLevel - 1) * 0.8 }
    private var moveSpeed: Float { 7.0 + Float(state.engineLevel - 1) * 1.2 }

    override init() {
        super.init()
        buildWorld()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildWorld()
    }

    func beginGame() {
        if state.isComplete {
            state = GameState()
            comboCount = 0
            lastClear = -10
            resetSnow()
        }
        state.hasStarted = true
        state.isPlaying = true
        publish()
    }

    func setKey(_ keyCode: UInt16, pressed: Bool) {
        if pressed {
            pressedKeys.insert(keyCode)
        } else {
            pressedKeys.remove(keyCode)
        }
    }

    func purchaseBlade() {
        let cost = state.bladeLevel * 100
        guard state.isPlaying, state.score >= cost, state.bladeLevel < 5 else { return }
        state.score -= cost
        state.bladeLevel += 1
        blade.geometry = makeBlade()
        publish()
    }

    func purchaseEngine() {
        let cost = state.engineLevel * 100
        guard state.isPlaying, state.score >= cost, state.engineLevel < 5 else { return }
        state.score -= cost
        state.engineLevel += 1
        publish()
    }

    func togglePause() {
        guard state.hasStarted, !state.isComplete else { return }
        state.isPlaying.toggle()
        publish()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard lastUpdate > 0 else {
            lastUpdate = time
            return
        }
        let delta = min(Float(time - lastUpdate), 0.05)
        lastUpdate = time
        guard state.isPlaying else { return }

        state.elapsed += Double(delta)
        movePlow(delta: delta)
        clearNearbySnow(at: time)
        spawnTimer += Double(delta)
        if spawnTimer > 1.8, snowPatches.count < 30 {
            spawnSnow(at: Float.random(in: -10.5...21))
            spawnTimer = 0
        }
        if state.cleared >= state.target {
            state.isPlaying = false
            state.isComplete = true
            publish()
            return
        }
        if time - lastSnapshot >= 0.5 {
            lastSnapshot = time
            publish()
        }
    }

    private func buildWorld() {
        background.contents = NSColor(red: 0.74, green: 0.84, blue: 0.88, alpha: 1)
        lightingEnvironment.contents = NSColor(red: 0.69, green: 0.80, blue: 0.87, alpha: 1)
        lightingEnvironment.intensity = 0.45

        let ambient = SCNNode()
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.color = NSColor(red: 0.78, green: 0.85, blue: 0.91, alpha: 1)
        ambientLight.intensity = 380
        ambient.light = ambientLight
        rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.color = NSColor(red: 1, green: 0.88, blue: 0.72, alpha: 1)
        sun.light?.intensity = 900
        sun.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        rootNode.addChildNode(sun)

        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = 34
        camera.zNear = 0.1
        camera.zFar = 240
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 27, 35)
        cameraNode.eulerAngles = SCNVector3(-Float.pi * 0.25, 0, 0)
        rootNode.addChildNode(cameraNode)

        addGround()
        addRoadsideScenery()
        addPlow()
        resetSnow()
        addSnowfall()
    }

    private func addGround() {
        let ground = SCNBox(width: 180, height: 0.5, length: 150, chamferRadius: 0)
        ground.firstMaterial = material(NSColor(red: 0.82, green: 0.88, blue: 0.88, alpha: 1), roughness: 1)
        let node = SCNNode(geometry: ground)
        node.position = SCNVector3(0, -0.34, -18)
        rootNode.addChildNode(node)

        let road = SCNBox(width: 11, height: 0.18, length: 130, chamferRadius: 0.06)
        road.firstMaterial = material(NSColor(red: 0.24, green: 0.31, blue: 0.35, alpha: 1), roughness: 0.94)
        let roadNode = SCNNode(geometry: road)
        roadNode.position = SCNVector3(0, 0, -18)
        rootNode.addChildNode(roadNode)

        for side in [-1.0, 1.0] {
            let shoulder = SCNBox(width: 1.1, height: 0.12, length: 130, chamferRadius: 0)
            shoulder.firstMaterial = material(NSColor(red: 0.93, green: 0.96, blue: 0.95, alpha: 1), roughness: 1)
            let edge = SCNNode(geometry: shoulder)
            edge.position = SCNVector3(Float(side * 6.05), 0.07, -18)
            rootNode.addChildNode(edge)

            for z in stride(from: -76.0, through: 40.0, by: 8.0) {
                let dash = SCNBox(width: 0.11, height: 0.025, length: 3.3, chamferRadius: 0.02)
                dash.firstMaterial = material(NSColor(red: 0.87, green: 0.82, blue: 0.63, alpha: 1), roughness: 0.9)
                let marker = SCNNode(geometry: dash)
                marker.position = SCNVector3(Float(side * 2.72), 0.105, Float(z))
                rootNode.addChildNode(marker)
            }
        }
    }

    private func addRoadsideScenery() {
        for index in 0..<38 {
            let z = Float(-74 + index * 4)
            let side: Float = index.isMultiple(of: 2) ? -1 : 1
            let x = side * Float.random(in: 8...22)
            let height = CGFloat.random(in: 4.0...7.2)
            addPine(at: SCNVector3(x, 0, z), height: height)
        }

        addChalet(at: SCNVector3(-13, 0, -8))
        addChalet(at: SCNVector3(15, 0, -48), scale: 0.75)
        addMountain(at: SCNVector3(-36, -0.3, -64), width: 36, height: 28, depth: 16)
        addMountain(at: SCNVector3(30, -0.3, -75), width: 43, height: 34, depth: 17)
        addMountain(at: SCNVector3(2, -0.3, -91), width: 42, height: 30, depth: 15)
    }

    private func addPine(at position: SCNVector3, height: CGFloat) {
        let trunk = SCNCylinder(radius: 0.16, height: height * 0.35)
        trunk.firstMaterial = material(NSColor(red: 0.40, green: 0.31, blue: 0.26, alpha: 1), roughness: 1)
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position = SCNVector3(position.x, height * 0.17, position.z)
        rootNode.addChildNode(trunkNode)

        for tier in 0..<3 {
            let radius = height * CGFloat(0.31 - Double(tier) * 0.065)
            let cone = SCNCone(topRadius: 0.06, bottomRadius: radius, height: height * 0.48)
            cone.firstMaterial = material(tier == 0
                ? NSColor(red: 0.31, green: 0.48, blue: 0.47, alpha: 1)
                : NSColor(red: 0.36, green: 0.54, blue: 0.51, alpha: 1), roughness: 0.85)
            let tree = SCNNode(geometry: cone)
            let tierHeight = height * (0.32 + CGFloat(tier) * 0.20)
            tree.position = SCNVector3(position.x, tierHeight, position.z)
            rootNode.addChildNode(tree)

            if tier == 1 {
                let snowCap = SCNCone(topRadius: 0.02, bottomRadius: radius * 0.74, height: height * 0.36)
                snowCap.firstMaterial = material(NSColor(red: 0.91, green: 0.95, blue: 0.94, alpha: 1), roughness: 0.9)
                let cap = SCNNode(geometry: snowCap)
                cap.position = SCNVector3(position.x, height * 0.70, position.z)
                rootNode.addChildNode(cap)
            }
        }
    }

    private func addChalet(at position: SCNVector3, scale: CGFloat = 1) {
        let building = SCNBox(width: 5 * scale, height: 3.6 * scale, length: 4.3 * scale, chamferRadius: 0.08)
        building.firstMaterial = material(NSColor(red: 0.67, green: 0.47, blue: 0.34, alpha: 1), roughness: 0.95)
        let house = SCNNode(geometry: building)
        house.position = SCNVector3(position.x, 1.8 * scale, position.z)
        rootNode.addChildNode(house)

        let roof = SCNPyramid(width: 5.8 * scale, height: 2.4 * scale, length: 5.1 * scale)
        roof.firstMaterial = material(NSColor(red: 0.34, green: 0.30, blue: 0.29, alpha: 1), roughness: 1)
        let roofNode = SCNNode(geometry: roof)
        roofNode.position = SCNVector3(position.x, 4.5 * scale, position.z)
        rootNode.addChildNode(roofNode)

        let window = SCNBox(width: 0.68 * scale, height: 0.85 * scale, length: 0.08 * scale, chamferRadius: 0.03)
        window.firstMaterial = material(NSColor(red: 0.96, green: 0.72, blue: 0.38, alpha: 1), roughness: 0.3, emission: true)
        for offset in [-1.25, 1.25] {
            let light = SCNNode(geometry: window)
            let lightX = position.x + CGFloat(offset * scale)
            let lightY = CGFloat(2.2 * scale)
            let lightZ = position.z - CGFloat(2.18 * scale)
            light.position = SCNVector3(lightX, lightY, lightZ)
            rootNode.addChildNode(light)
        }
    }

    private func addMountain(at position: SCNVector3, width: CGFloat, height: CGFloat, depth: CGFloat) {
        let peak = SCNPyramid(width: width, height: height, length: depth)
        peak.firstMaterial = material(NSColor(red: 0.66, green: 0.77, blue: 0.80, alpha: 1), roughness: 1)
        let mountain = SCNNode(geometry: peak)
        mountain.position = position
        mountain.eulerAngles.y = 0.25
        rootNode.addChildNode(mountain)
        let snowCap = SCNPyramid(width: width * 0.43, height: height * 0.50, length: depth * 0.48)
        snowCap.firstMaterial = material(NSColor(red: 0.91, green: 0.95, blue: 0.95, alpha: 1), roughness: 1)
        let cap = SCNNode(geometry: snowCap)
        let capY = position.y + CGFloat(height * 0.22)
        let capZ = position.z - CGFloat(depth * 0.22)
        cap.position = SCNVector3(position.x, capY, capZ)
        cap.eulerAngles.y = 0.25
        rootNode.addChildNode(cap)
    }

    private func addPlow() {
        let body = SCNBox(width: 2.1, height: 0.85, length: 3.2, chamferRadius: 0.35)
        body.firstMaterial = material(NSColor(red: 0.83, green: 0.40, blue: 0.25, alpha: 1), roughness: 0.48)
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position = SCNVector3(0, 0.8, 0)
        plow.addChildNode(bodyNode)

        let cab = SCNBox(width: 1.28, height: 0.9, length: 1.25, chamferRadius: 0.2)
        cab.firstMaterial = material(NSColor(red: 0.57, green: 0.76, blue: 0.77, alpha: 1), roughness: 0.25, emission: true)
        let cabNode = SCNNode(geometry: cab)
        cabNode.position = SCNVector3(0, 1.56, -0.15)
        plow.addChildNode(cabNode)

        for x: Float in [-0.78, 0.78] {
            let wheel = SCNCylinder(radius: 0.39, height: 0.28)
            wheel.firstMaterial = material(NSColor(red: 0.14, green: 0.17, blue: 0.18, alpha: 1), roughness: 0.9)
            let wheelNode = SCNNode(geometry: wheel)
            wheelNode.eulerAngles.z = .pi / 2
            wheelNode.position = SCNVector3(x, 0.42, 0.77)
            plow.addChildNode(wheelNode)
            let rearWheel = wheelNode.clone()
            rearWheel.position.z = -0.9
            plow.addChildNode(rearWheel)
        }

        blade.geometry = makeBlade()
        blade.position = SCNVector3(0, 0.38, -1.78)
        plow.addChildNode(blade)
        plow.position = SCNVector3(0, 0, 8)
        rootNode.addChildNode(plow)
    }

    private func makeBlade() -> SCNGeometry {
        let shape = SCNBox(width: CGFloat(bladeWidth), height: 0.28, length: 0.42, chamferRadius: 0.08)
        shape.firstMaterial = material(NSColor(red: 0.80, green: 0.83, blue: 0.82, alpha: 1), roughness: 0.35, metalness: 0.55)
        return shape
    }

    private func resetSnow() {
        snowPatches.forEach { $0.removeFromParentNode() }
        snowPatches.removeAll()
        for _ in 0..<26 {
            spawnSnow(at: Float.random(in: -10.5...21))
        }
    }

    private func spawnSnow(at z: Float) {
        guard !state.isComplete else { return }
        let patch = SCNNode()
        patch.name = "snow"
        let width = CGFloat.random(in: 0.7...1.5)
        for piece in 0..<3 {
            let lump = SCNSphere(radius: width * CGFloat.random(in: 0.34...0.60))
            lump.segmentCount = 9
            lump.firstMaterial = material(NSColor(red: 0.94, green: 0.97, blue: 0.96, alpha: 1), roughness: 1)
            let node = SCNNode(geometry: lump)
            node.position = SCNVector3(Float(piece - 1) * Float(width * 0.38), 0.22, Float.random(in: -0.10...0.10))
            node.scale = SCNVector3(1.2, 0.55, 0.8)
            patch.addChildNode(node)
        }
        patch.position = SCNVector3(Float.random(in: -4.4...4.4), 0.08, z)
        rootNode.addChildNode(patch)
        snowPatches.append(patch)
    }

    private func addSnowfall() {
        let snow = SCNParticleSystem()
        snow.birthRate = 28
        snow.particleLifeSpan = 13
        snow.particleLifeSpanVariation = 3
        snow.particleSize = 0.10
        snow.particleSizeVariation = 0.06
        snow.particleColor = NSColor(red: 0.96, green: 0.99, blue: 1, alpha: 0.86)
        snow.particleVelocity = 1.25
        snow.particleVelocityVariation = 0.8
        snow.emitterShape = SCNBox(width: 95, height: 1, length: 100, chamferRadius: 0)
        snow.particleAngularVelocity = 0.4
        snow.isAffectedByGravity = false
        snow.blendMode = .alpha
        snow.loops = true
        snow.warmupDuration = 4
        let emitter = SCNNode()
        emitter.position = SCNVector3(0, 18, -20)
        emitter.addParticleSystem(snow)
        rootNode.addChildNode(emitter)
    }

    private func movePlow(delta: Float) {
        var horizontal: Float = 0
        var forward: Float = 0
        if pressedKeys.contains(123) || pressedKeys.contains(0) { horizontal -= 1 }
        if pressedKeys.contains(124) || pressedKeys.contains(2) { horizontal += 1 }
        if pressedKeys.contains(126) || pressedKeys.contains(13) { forward -= 1 }
        if pressedKeys.contains(125) || pressedKeys.contains(1) { forward += 1 }

        let magnitude = max(1, sqrt(horizontal * horizontal + forward * forward))
        let speed = moveSpeed * delta / magnitude
        let nextX = Float(plow.position.x) + horizontal * speed
        let nextZ = Float(plow.position.z) + forward * speed
        plow.position.x = CGFloat(min(max(nextX, -roadHalfWidth + 1.2), roadHalfWidth - 1.2))
        plow.position.z = CGFloat(min(max(nextZ, -12), 19))
        plow.eulerAngles.y = CGFloat(-horizontal * 0.13)
    }

    private func clearNearbySnow(at time: TimeInterval) {
        let bladeX = Float(plow.position.x)
        let bladeZ = Float(plow.position.z) - 1.8
        let horizontalReach = bladeWidth * 0.48 + 0.55
        let candidates = snowPatches.filter { (patch: SCNNode) -> Bool in
            let patchX = Float(patch.position.x)
            let patchZ = Float(patch.position.z)
            let isWithinBlade = abs(patchX - bladeX) < horizontalReach
            let isInFront = abs(patchZ - bladeZ) < 1.15
            return isWithinBlade && isInFront
        }
        guard !candidates.isEmpty else { return }

        let remaining = state.target - state.cleared
        for patch in candidates.prefix(remaining) {
            patch.removeFromParentNode()
            snowPatches.removeAll { $0 === patch }
            if time - lastClear <= 2.7 {
                comboCount += 1
            } else {
                comboCount = 1
            }
            lastClear = time
            state.combo = comboCount
            state.multiplier = min(1 + max(0, comboCount - 1) / 3, 8)
            state.cleared += 1
            state.score += 25 * state.multiplier
            NotificationCenter.default.post(name: .snowCleared, object: state.multiplier)
            if state.cleared < state.target {
                spawnSnow(at: Float.random(in: -10.5...21))
            }
        }
        publish()
    }

    private func publish() {
        onStateChanged?(state)
    }

    private func material(_ color: NSColor, roughness: CGFloat, metalness: CGFloat = 0, emission: Bool = false) -> SCNMaterial {
        let result = SCNMaterial()
        result.diffuse.contents = color
        result.roughness.contents = roughness
        result.metalness.contents = metalness
        result.lightingModel = .physicallyBased
        if emission {
            result.emission.contents = color.withAlphaComponent(0.25)
        }
        return result
    }
}

extension Notification.Name {
    static let snowCleared = Notification.Name("AlpinePlow.snowCleared")
}

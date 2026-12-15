import SceneKit

final class GameScene: SCNScene, SCNSceneRendererDelegate {
    var onStateChanged: ((GameState) -> Void)?
    var onRequestInputFocus: (() -> Void)?
    private(set) var state = GameState()

    private let stateLock = NSRecursiveLock()
    private let plow = SCNNode()
    private let blade = SCNNode()
    private let cameraNode = SCNNode()
    private let cameraTarget = SCNNode()
    private let snowEmitter = SCNNode()
    private var snowPatches: [SCNNode] = []
    private var pressedKeys: Set<UInt16> = []
    private var wheelNodes: [SCNNode] = []
    private var tireTracks: [SCNNode] = []
    private var velocityX: Float = 0
    private var velocityZ: Float = 0
    private var lastUpdate = 0.0
    private var lastClear = -10.0
    private var lastSnapshot = 0.0
    private var comboCount = 0
    private var spawnTimer = 0.0
    private var trackTimer = 0.0
    private lazy var trackGeometry: SCNGeometry = {
        let geometry = SCNBox(width: 0.34, height: 0.014, length: 1.15, chamferRadius: 0.08)
        let track = material(NSColor(red: 0.32, green: 0.44, blue: 0.48, alpha: 1), roughness: 1)
        track.transparency = 0.34
        geometry.firstMaterial = track
        return geometry
    }()

    private let roadHalfWidth: Float = 5.5
    private var bladeWidth: Float { 3.2 + Float(state.bladeLevel - 1) * 0.8 }
    private var moveSpeed: Float { 7.0 + Float(state.engineLevel - 1) * 1.2 }
    var vehiclePosition: SCNVector3 {
        stateLock.lock()
        defer { stateLock.unlock() }
        return plow.position
    }

    override init() {
        super.init()
        buildWorld()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildWorld()
    }

    func beginGame() {
        stateLock.lock()
        defer { stateLock.unlock() }
        if state.isComplete {
            state = GameState()
            comboCount = 0
            lastClear = -10
            resetSnow()
            tireTracks.forEach { $0.removeFromParentNode() }
            tireTracks.removeAll()
            plow.position = SCNVector3(0, 0, 12)
        }
        state.hasStarted = true
        state.isPlaying = true
        publish()
        requestInputFocus()
    }

    func setKey(_ keyCode: UInt16, pressed: Bool) {
        stateLock.lock()
        defer { stateLock.unlock() }
        if pressed {
            pressedKeys.insert(keyCode)
        } else {
            pressedKeys.remove(keyCode)
        }
    }

    func requestInputFocus() {
        onRequestInputFocus?()
    }

    func clearKeys() {
        stateLock.lock()
        defer { stateLock.unlock() }
        pressedKeys.removeAll()
    }

    func purchaseBlade() {
        stateLock.lock()
        defer { stateLock.unlock() }
        let cost = state.bladeLevel * 100
        guard state.isPlaying, state.score >= cost, state.bladeLevel < 5 else { return }
        state.score -= cost
        state.bladeLevel += 1
        blade.geometry = makeBlade()
        publish()
    }

    func purchaseEngine() {
        stateLock.lock()
        defer { stateLock.unlock() }
        let cost = state.engineLevel * 100
        guard state.isPlaying, state.score >= cost, state.engineLevel < 5 else { return }
        state.score -= cost
        state.engineLevel += 1
        publish()
    }

    func togglePause() {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard state.hasStarted, !state.isComplete else { return }
        state.isPlaying.toggle()
        if !state.isPlaying {
            pressedKeys.removeAll()
        }
        publish()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard lastUpdate > 0 else {
            lastUpdate = time
            return
        }
        let delta = min(Float(time - lastUpdate), 0.05)
        lastUpdate = time
        guard state.isPlaying else { return }

        state.elapsed += Double(delta)
        updateMovement(delta: delta)
        updateCamera(delta: delta)
        animateWheels(delta: delta)
        clearNearbySnow(at: time)
        trackTimer += Double(delta)
        if trackTimer >= 0.22, abs(velocityX) + abs(velocityZ) > 0.5 {
            addTireTracks()
            trackTimer = 0
        }
        spawnTimer += Double(delta)
        if spawnTimer > 1.8, snowPatches.count < 30 {
            spawnSnow(at: Float.random(in: -42...56))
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
        let sky = NSColor(red: 0.64, green: 0.79, blue: 0.88, alpha: 1)
        background.contents = sky
        lightingEnvironment.contents = NSColor(red: 0.71, green: 0.81, blue: 0.86, alpha: 1)
        lightingEnvironment.intensity = 0.65
        fogColor = sky
        fogStartDistance = 70
        fogEndDistance = 210

        let ambient = SCNNode()
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.color = NSColor(red: 0.79, green: 0.87, blue: 0.93, alpha: 1)
        ambientLight.intensity = 240
        ambient.light = ambientLight
        rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.color = NSColor(red: 1, green: 0.88, blue: 0.72, alpha: 1)
        sun.light?.intensity = 1250
        sun.light?.castsShadow = true
        sun.light?.shadowMode = .deferred
        sun.light?.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.light?.shadowRadius = 5
        sun.light?.shadowColor = NSColor(white: 0.18, alpha: 0.32)
        sun.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        rootNode.addChildNode(sun)

        let camera = SCNCamera()
        camera.fieldOfView = 44
        camera.zNear = 0.1
        camera.zFar = 320
        camera.wantsHDR = true
        camera.bloomIntensity = 0.12
        camera.bloomThreshold = 1.4
        camera.screenSpaceAmbientOcclusionIntensity = 0.55
        camera.screenSpaceAmbientOcclusionRadius = 4
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 25, 42)
        cameraTarget.position = SCNVector3(0, 0, -3)
        let look = SCNLookAtConstraint(target: cameraTarget)
        look.isGimbalLockEnabled = true
        cameraNode.constraints = [look]
        rootNode.addChildNode(cameraTarget)
        rootNode.addChildNode(cameraNode)

        addGround()
        addRoadsideScenery()
        addPlow()
        resetSnow()
        addRoadSigns()
        addSnowfall()
    }

    private func addGround() {
        let ground = SCNBox(width: 300, height: 0.8, length: 270, chamferRadius: 0)
        ground.firstMaterial = material(NSColor(red: 0.77, green: 0.85, blue: 0.86, alpha: 1), roughness: 1)
        let node = SCNNode(geometry: ground)
        node.position = SCNVector3(0, -0.48, -10)
        rootNode.addChildNode(node)

        let road = SCNBox(width: 11.5, height: 0.28, length: 220, chamferRadius: 0.12)
        let asphalt = material(NSColor(red: 0.23, green: 0.30, blue: 0.34, alpha: 1), roughness: 0.88)
        asphalt.metalness.contents = 0.08
        let roadSides = material(NSColor(red: 0.34, green: 0.40, blue: 0.42, alpha: 1), roughness: 0.9)
        let underside = material(NSColor(red: 0.20, green: 0.26, blue: 0.29, alpha: 1), roughness: 0.95)
        road.materials = [roadSides, roadSides, roadSides, roadSides, asphalt, underside]
        let roadNode = SCNNode(geometry: road)
        roadNode.position = SCNVector3(0, -0.02, -10)
        rootNode.addChildNode(roadNode)

        let edgeLine = SCNBox(width: 0.16, height: 0.045, length: 216, chamferRadius: 0.06)
        edgeLine.firstMaterial = material(NSColor(red: 0.91, green: 0.92, blue: 0.84, alpha: 1), roughness: 0.7, emission: true)
        for side: CGFloat in [-1, 1] {
            let line = SCNNode(geometry: edgeLine)
            line.position = SCNVector3(side * 5.18, 0.14, -10)
            rootNode.addChildNode(line)
        }

        for z in stride(from: -112.0, through: 90.0, by: 8.0) {
            let dash = SCNBox(width: 0.17, height: 0.04, length: 3.4, chamferRadius: 0.05)
            dash.firstMaterial = material(NSColor(red: 0.96, green: 0.89, blue: 0.67, alpha: 1), roughness: 0.58, emission: true)
            let marker = SCNNode(geometry: dash)
            marker.position = SCNVector3(0, 0.145, CGFloat(z))
            rootNode.addChildNode(marker)
        }

        addIcyPatches()
        addRumbleStrips()

        for side in [-1.0, 1.0] {
            let shoulder = SCNBox(width: 1.45, height: 0.2, length: 220, chamferRadius: 0.12)
            shoulder.firstMaterial = material(NSColor(red: 0.90, green: 0.95, blue: 0.95, alpha: 1), roughness: 1)
            let edge = SCNNode(geometry: shoulder)
            edge.position = SCNVector3(CGFloat(side * 6.35), 0.03, -10)
            rootNode.addChildNode(edge)

            addGuardrail(side: Float(side))
            addSnowbanks(side: Float(side))
            addRoadReflectors(side: CGFloat(side))
        }

        addSnowMounds()
    }

    private func addIcyPatches() {
        let glaze = material(NSColor(red: 0.62, green: 0.77, blue: 0.81, alpha: 1), roughness: 0.24, metalness: 0.16)
        glaze.transparency = 0.44
        for _ in 0..<24 {
            let width = CGFloat.random(in: 1.0...2.7)
            let length = CGFloat.random(in: 2.0...5.0)
            let patch = SCNBox(width: width, height: 0.016, length: length, chamferRadius: min(width, length) * 0.32)
            patch.firstMaterial = glaze
            let node = SCNNode(geometry: patch)
            node.position = SCNVector3(
                CGFloat.random(in: -4.7...4.7),
                0.13,
                CGFloat.random(in: -108...88)
            )
            node.eulerAngles.y = CGFloat.random(in: -0.15...0.15)
            rootNode.addChildNode(node)
        }
    }

    private func addRumbleStrips() {
        let stripMaterial = material(NSColor(red: 0.40, green: 0.47, blue: 0.49, alpha: 1), roughness: 0.86)
        for section in [-82.0, -28.0, 28.0, 78.0] {
            for index in 0..<4 {
                let stripe = SCNBox(width: 10.2, height: 0.035, length: 0.12, chamferRadius: 0.025)
                stripe.firstMaterial = stripMaterial
                let bar = SCNNode(geometry: stripe)
                bar.position = SCNVector3(0, 0.14, section + Double(index) * 0.42)
                rootNode.addChildNode(bar)
            }
        }
    }

    private func addRoadReflectors(side: CGFloat) {
        let reflector = SCNSphere(radius: 0.11)
        reflector.segmentCount = 10
        reflector.firstMaterial = material(
            NSColor(red: side < 0 ? 0.92 : 1, green: 0.73, blue: 0.49, alpha: 1),
            roughness: 0.2,
            emission: true
        )
        for z in stride(from: -108.0, through: 86.0, by: 12.0) {
            let stud = SCNNode(geometry: reflector)
            stud.scale = SCNVector3(1.0, 0.35, 1.0)
            stud.position = SCNVector3(side * 4.86, 0.17, CGFloat(z))
            rootNode.addChildNode(stud)
        }
    }

    private func addRoadsideScenery() {
        for z in stride(from: -104.0, through: 82.0, by: 4.4) {
            for side: Float in [-1, 1] {
                if Bool.random() {
                    let x = side * Float.random(in: 12...30)
                    let height = CGFloat.random(in: 5.2...9.5)
                    addPine(at: SCNVector3(x, 0, Float(z)), height: height)
                }
            }
        }

        addChalet(at: SCNVector3(-18, 0, -14))
        addChalet(at: SCNVector3(21, 0, 38), scale: 0.8)
        addMountain(at: SCNVector3(-47, -0.3, -82), width: 46, height: 34, depth: 20)
        addMountain(at: SCNVector3(36, -0.3, -94), width: 52, height: 42, depth: 22)
        addMountain(at: SCNVector3(-8, -0.3, -116), width: 58, height: 40, depth: 24)
    }

    private func addGuardrail(side: Float) {
        let railMaterial = material(NSColor(red: 0.48, green: 0.39, blue: 0.31, alpha: 1), roughness: 0.82)
        for height: CGFloat in [0.72, 1.18] {
            let rail = SCNCylinder(radius: 0.085, height: 196)
            rail.firstMaterial = railMaterial
            let beam = SCNNode(geometry: rail)
            beam.eulerAngles.x = .pi / 2
            beam.position = SCNVector3(CGFloat(side * 7.7), height, -10)
            rootNode.addChildNode(beam)
        }

        for z in stride(from: -106.0, through: 86.0, by: 5.2) {
            let post = SCNCylinder(radius: 0.10, height: 1.55)
            post.firstMaterial = railMaterial
            let support = SCNNode(geometry: post)
            support.position = SCNVector3(CGFloat(side * 7.7), 0.76, CGFloat(z))
            rootNode.addChildNode(support)
        }
    }

    private func addSnowbanks(side: Float) {
        let bank = SCNBox(width: 0.8, height: 0.52, length: 216, chamferRadius: 0.24)
        bank.firstMaterial = material(NSColor(red: 0.89, green: 0.94, blue: 0.94, alpha: 1), roughness: 1)
        let ridge = SCNNode(geometry: bank)
        ridge.position = SCNVector3(CGFloat(side * 7.05), 0.10, -10)
        rootNode.addChildNode(ridge)

        for z in stride(from: -104.0, through: 84.0, by: 10.0) {
            let pole = SCNBox(width: 0.075, height: 1.2, length: 0.075, chamferRadius: 0.035)
            pole.firstMaterial = material(NSColor(red: 0.88, green: 0.40, blue: 0.28, alpha: 1), roughness: 0.6)
            let marker = SCNNode(geometry: pole)
            marker.position = SCNVector3(CGFloat(side * 8.3), 0.6, CGFloat(z))
            rootNode.addChildNode(marker)
            let reflector = SCNBox(width: 0.1, height: 0.18, length: 0.09, chamferRadius: 0.025)
            reflector.firstMaterial = material(NSColor(red: 1, green: 0.84, blue: 0.58, alpha: 1), roughness: 0.2, emission: true)
            let band = SCNNode(geometry: reflector)
            band.position = SCNVector3(0, 0.28, 0)
            marker.addChildNode(band)
        }
    }

    private func addSnowMounds() {
        for _ in 0..<34 {
            let radius = CGFloat.random(in: 2.5...8)
            let mound = SCNSphere(radius: 1)
            mound.segmentCount = 18
            mound.firstMaterial = material(
                NSColor(red: 0.80, green: 0.88, blue: 0.89, alpha: 1),
                roughness: 1
            )
            let hill = SCNNode(geometry: mound)
            let side: CGFloat = Bool.random() ? -1 : 1
            let radiusY = radius * CGFloat.random(in: 0.35...0.8)
            hill.scale = SCNVector3(radius, radiusY, radius * CGFloat.random(in: 0.7...1.4))
            hill.position = SCNVector3(
                side * CGFloat.random(in: 18...88),
                -0.08 + radiusY,
                CGFloat.random(in: -112...92)
            )
            rootNode.addChildNode(hill)
        }
    }

    private func addRoadSigns() {
        for (x, z, title) in [(-10.0, -2.0, "BERGPASS"), (10.0, 35.0, "TIROL")] {
            let post = SCNCylinder(radius: 0.11, height: 3.2)
            post.firstMaterial = material(NSColor(red: 0.40, green: 0.43, blue: 0.42, alpha: 1), roughness: 0.8)
            let postNode = SCNNode(geometry: post)
            postNode.position = SCNVector3(x, 1.6, z)
            rootNode.addChildNode(postNode)

            let board = SCNBox(width: 3.9, height: 1.22, length: 0.20, chamferRadius: 0.12)
            board.firstMaterial = material(NSColor(red: 0.20, green: 0.36, blue: 0.36, alpha: 1), roughness: 0.72)
            let sign = SCNNode(geometry: board)
            sign.position = SCNVector3(x, 3.05, z)
            rootNode.addChildNode(sign)

            let text = SCNText(string: title, extrusionDepth: 0.015)
            text.font = NSFont.systemFont(ofSize: 0.52, weight: .bold)
            text.flatness = 0.1
            text.firstMaterial = material(NSColor(red: 0.94, green: 0.94, blue: 0.84, alpha: 1), roughness: 0.7)
            let lettering = SCNNode(geometry: text)
            lettering.scale = SCNVector3(0.9, 0.9, 0.9)
            lettering.position = SCNVector3(-1.55, -0.16, 0.11)
            sign.addChildNode(lettering)
        }
    }

    private func addPine(at position: SCNVector3, height: CGFloat) {
        let trunk = SCNCylinder(radius: 0.14, height: height * 0.38)
        trunk.firstMaterial = material(NSColor(red: 0.34, green: 0.27, blue: 0.23, alpha: 1), roughness: 1)
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position = SCNVector3(position.x, height * 0.19, position.z)
        rootNode.addChildNode(trunkNode)

        let forestGreens = [
            NSColor(red: 0.15, green: 0.36, blue: 0.35, alpha: 1),
            NSColor(red: 0.20, green: 0.43, blue: 0.40, alpha: 1),
            NSColor(red: 0.24, green: 0.48, blue: 0.44, alpha: 1)
        ]
        for tier in 0..<4 {
            let radius = height * CGFloat(0.34 - Double(tier) * 0.067)
            let cone = SCNCone(topRadius: 0.04, bottomRadius: radius, height: height * 0.47)
            cone.radialSegmentCount = 9
            cone.firstMaterial = material(forestGreens[(tier + Int(height * 10)) % forestGreens.count], roughness: 0.9)
            let tree = SCNNode(geometry: cone)
            let tierHeight = height * (0.29 + CGFloat(tier) * 0.18)
            tree.position = SCNVector3(position.x, tierHeight, position.z)
            rootNode.addChildNode(tree)

            if tier == 1 || tier == 3 {
                let snowCap = SCNCone(topRadius: 0.015, bottomRadius: radius * 0.75, height: height * 0.32)
                snowCap.radialSegmentCount = 9
                snowCap.firstMaterial = material(NSColor(red: 0.91, green: 0.96, blue: 0.97, alpha: 1), roughness: 1)
                let cap = SCNNode(geometry: snowCap)
                cap.position = SCNVector3(position.x, tierHeight + height * 0.045, position.z)
                rootNode.addChildNode(cap)
            }
        }
    }

    private func addChalet(at position: SCNVector3, scale: CGFloat = 1) {
        let building = SCNBox(width: 5 * scale, height: 3.8 * scale, length: 5.2 * scale, chamferRadius: 0.08)
        building.firstMaterial = material(NSColor(red: 0.60, green: 0.39, blue: 0.29, alpha: 1), roughness: 0.92)
        let house = SCNNode(geometry: building)
        house.position = SCNVector3(position.x, 1.9 * scale, position.z)
        rootNode.addChildNode(house)

        let roofMaterial = material(NSColor(red: 0.22, green: 0.28, blue: 0.31, alpha: 1), roughness: 0.82)
        let snowMaterial = material(NSColor(red: 0.92, green: 0.96, blue: 0.95, alpha: 1), roughness: 1)
        for side: CGFloat in [-1, 1] {
            let roof = SCNBox(width: 3.25 * scale, height: 0.34 * scale, length: 6.1 * scale, chamferRadius: 0.06)
            roof.firstMaterial = roofMaterial
            let panel = SCNNode(geometry: roof)
            panel.position = SCNVector3(position.x + side * 1.24 * scale, 4.02 * scale, position.z)
            panel.eulerAngles.z = -side * 0.42
            rootNode.addChildNode(panel)

            let cap = SCNBox(width: 3.0 * scale, height: 0.11 * scale, length: 5.75 * scale, chamferRadius: 0.05)
            cap.firstMaterial = snowMaterial
            let snowRoof = SCNNode(geometry: cap)
            snowRoof.position = SCNVector3(position.x + side * 1.22 * scale, 4.22 * scale, position.z)
            snowRoof.eulerAngles.z = -side * 0.42
            rootNode.addChildNode(snowRoof)
        }

        let window = SCNBox(width: 0.78 * scale, height: 0.88 * scale, length: 0.08 * scale, chamferRadius: 0.06)
        window.firstMaterial = material(NSColor(red: 0.98, green: 0.72, blue: 0.38, alpha: 1), roughness: 0.28, emission: true)
        for offset in [-1.25, 1.25] {
            let light = SCNNode(geometry: window)
            let lightX = position.x + CGFloat(offset * scale)
            let lightY = CGFloat(2.2 * scale)
            let lightZ = position.z - CGFloat(2.66 * scale)
            light.position = SCNVector3(lightX, lightY, lightZ)
            rootNode.addChildNode(light)
        }

        let door = SCNBox(width: 0.86 * scale, height: 1.9 * scale, length: 0.10 * scale, chamferRadius: 0.06)
        door.firstMaterial = material(NSColor(red: 0.35, green: 0.27, blue: 0.23, alpha: 1), roughness: 0.9)
        let entrance = SCNNode(geometry: door)
        entrance.position = SCNVector3(position.x, 0.98 * scale, position.z - 2.66 * scale)
        rootNode.addChildNode(entrance)

        let chimney = SCNBox(width: 0.55 * scale, height: 1.55 * scale, length: 0.55 * scale, chamferRadius: 0.04)
        chimney.firstMaterial = material(NSColor(red: 0.56, green: 0.52, blue: 0.46, alpha: 1), roughness: 1)
        let stack = SCNNode(geometry: chimney)
        stack.position = SCNVector3(position.x + 1.45 * scale, 4.4 * scale, position.z + 0.55 * scale)
        rootNode.addChildNode(stack)
    }

    private func addMountain(at position: SCNVector3, width: CGFloat, height: CGFloat, depth: CGFloat) {
        let rockColors = [
            NSColor(red: 0.54, green: 0.68, blue: 0.73, alpha: 1),
            NSColor(red: 0.61, green: 0.73, blue: 0.76, alpha: 1),
            NSColor(red: 0.48, green: 0.63, blue: 0.69, alpha: 1)
        ]
        let peakShapes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-0.29, 0.68, 0.72, 0.82),
            (0.02, 1, 1, 1),
            (0.31, 0.76, 0.69, 0.88)
        ]
        for (index, shape) in peakShapes.enumerated() {
            let peakWidth = width * shape.2
            let peakHeight = height * shape.1
            let peakDepth = depth * shape.3
            let peak = SCNPyramid(width: peakWidth, height: peakHeight, length: peakDepth)
            peak.firstMaterial = material(rockColors[index], roughness: 1)
            let mountain = SCNNode(geometry: peak)
            mountain.position = SCNVector3(
                position.x + width * shape.0,
                position.y + peakHeight / 2,
                position.z + depth * shape.0
            )
            mountain.eulerAngles.y = CGFloat(shape.0 * 0.4)
            rootNode.addChildNode(mountain)

            let cap = SCNPyramid(width: peakWidth * 0.43, height: peakHeight * 0.39, length: peakDepth * 0.46)
            cap.firstMaterial = material(NSColor(red: 0.93, green: 0.97, blue: 0.97, alpha: 1), roughness: 1)
            let snow = SCNNode(geometry: cap)
            snow.position = SCNVector3(
                mountain.position.x,
                mountain.position.y + peakHeight * 0.27,
                mountain.position.z - peakDepth * 0.15
            )
            snow.eulerAngles.y = mountain.eulerAngles.y
            rootNode.addChildNode(snow)
        }
    }

    private func addPlow() {
        let chassisMaterial = material(NSColor(red: 0.16, green: 0.37, blue: 0.39, alpha: 1), roughness: 0.38, metalness: 0.28)
        let paintMaterial = material(NSColor(red: 0.79, green: 0.32, blue: 0.22, alpha: 1), roughness: 0.42, metalness: 0.20)
        let glassMaterial = material(NSColor(red: 0.27, green: 0.55, blue: 0.61, alpha: 1), roughness: 0.18, metalness: 0.15)
        let rubberMaterial = material(NSColor(red: 0.10, green: 0.13, blue: 0.15, alpha: 1), roughness: 0.95)
        let chassis = SCNBox(width: 2.15, height: 0.7, length: 4.0, chamferRadius: 0.2)
        chassis.firstMaterial = chassisMaterial
        let frame = SCNNode(geometry: chassis)
        frame.position = SCNVector3(0, 0.91, 0)
        plow.addChildNode(frame)

        let hood = SCNBox(width: 2.04, height: 0.76, length: 1.50, chamferRadius: 0.19)
        hood.firstMaterial = paintMaterial
        let bonnet = SCNNode(geometry: hood)
        bonnet.position = SCNVector3(0, 1.35, -1.02)
        plow.addChildNode(bonnet)

        let cab = SCNBox(width: 1.76, height: 1.40, length: 1.58, chamferRadius: 0.22)
        cab.firstMaterial = paintMaterial
        let cabin = SCNNode(geometry: cab)
        cabin.position = SCNVector3(0, 1.84, 0.63)
        plow.addChildNode(cabin)

        let windshield = SCNBox(width: 1.48, height: 0.88, length: 0.045, chamferRadius: 0.10)
        windshield.firstMaterial = glassMaterial
        let frontGlass = SCNNode(geometry: windshield)
        frontGlass.position = SCNVector3(0, 1.94, -0.18)
        frontGlass.eulerAngles.x = -0.16
        plow.addChildNode(frontGlass)

        let rearGlass = SCNNode(geometry: windshield)
        rearGlass.position = SCNVector3(0, 1.93, 1.43)
        plow.addChildNode(rearGlass)
        for side: CGFloat in [-1, 1] {
            let sideGlass = SCNBox(width: 0.045, height: 0.84, length: 1.12, chamferRadius: 0.08)
            sideGlass.firstMaterial = glassMaterial
            let window = SCNNode(geometry: sideGlass)
            window.position = SCNVector3(side * 0.89, 1.95, 0.64)
            plow.addChildNode(window)

            let wheel = SCNTorus(ringRadius: 0.31, pipeRadius: 0.14)
            wheel.firstMaterial = rubberMaterial
            wheel.ringSegmentCount = 24
            wheel.pipeSegmentCount = 10
            for z: CGFloat in [-1.22, 1.22] {
                let tire = SCNNode(geometry: wheel)
                tire.eulerAngles.z = .pi / 2
                tire.position = SCNVector3(side * 1.08, 0.46, z)
                plow.addChildNode(tire)
                wheelNodes.append(tire)

                let hub = SCNCylinder(radius: 0.17, height: 0.10)
                hub.firstMaterial = material(NSColor(red: 0.72, green: 0.75, blue: 0.72, alpha: 1), roughness: 0.32, metalness: 0.7)
                let cap = SCNNode(geometry: hub)
                cap.eulerAngles.z = .pi / 2
                cap.position = SCNVector3(side * 0.10, 0, 0)
                tire.addChildNode(cap)
            }
        }

        let grille = SCNBox(width: 1.18, height: 0.40, length: 0.06, chamferRadius: 0.05)
        grille.firstMaterial = material(NSColor(red: 0.10, green: 0.17, blue: 0.18, alpha: 1), roughness: 0.55, metalness: 0.3)
        let frontGrille = SCNNode(geometry: grille)
        frontGrille.position = SCNVector3(0, 1.17, -1.79)
        plow.addChildNode(frontGrille)

        let bumper = SCNBox(width: 2.35, height: 0.22, length: 0.34, chamferRadius: 0.08)
        bumper.firstMaterial = material(NSColor(red: 0.84, green: 0.84, blue: 0.77, alpha: 1), roughness: 0.35, metalness: 0.64)
        let frontBumper = SCNNode(geometry: bumper)
        frontBumper.position = SCNVector3(0, 0.59, -1.96)
        plow.addChildNode(frontBumper)

        for x: CGFloat in [-0.73, 0.73] {
            let lamp = SCNSphere(radius: 0.16)
            lamp.segmentCount = 16
            lamp.firstMaterial = material(NSColor(red: 1, green: 0.88, blue: 0.60, alpha: 1), roughness: 0.16, emission: true)
            let headlight = SCNNode(geometry: lamp)
            headlight.position = SCNVector3(x, 1.31, -1.84)
            plow.addChildNode(headlight)
        }

        let beacon = SCNSphere(radius: 0.16)
        beacon.segmentCount = 16
        beacon.firstMaterial = material(NSColor(red: 1, green: 0.65, blue: 0.22, alpha: 1), roughness: 0.16, emission: true)
        let roofLight = SCNNode(geometry: beacon)
        roofLight.position = SCNVector3(0, 2.62, 0.54)
        plow.addChildNode(roofLight)

        let bladeSupport = SCNBox(width: 0.16, height: 0.14, length: 0.95, chamferRadius: 0.05)
        bladeSupport.firstMaterial = chassisMaterial
        for side: CGFloat in [-1, 1] {
            let brace = SCNNode(geometry: bladeSupport)
            brace.position = SCNVector3(side * 0.72, 0.54, -2.02)
            brace.eulerAngles.x = -0.32
            plow.addChildNode(brace)
        }

        blade.geometry = makeBlade()
        blade.position = SCNVector3(0, 0.43, -2.55)
        blade.eulerAngles.y = 0.08
        blade.eulerAngles.z = -0.05
        plow.addChildNode(blade)
        plow.position = SCNVector3(0, 0, 12)
        rootNode.addChildNode(plow)
    }

    private func makeBlade() -> SCNGeometry {
        let shape = SCNBox(width: CGFloat(bladeWidth + 0.7), height: 0.44, length: 0.28, chamferRadius: 0.12)
        shape.firstMaterial = material(NSColor(red: 0.91, green: 0.48, blue: 0.25, alpha: 1), roughness: 0.3, metalness: 0.58)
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
        snow.birthRate = 45
        snow.particleLifeSpan = 11
        snow.particleLifeSpanVariation = 2.5
        snow.particleSize = 0.095
        snow.particleSizeVariation = 0.07
        snow.particleColor = NSColor(red: 0.97, green: 0.99, blue: 1, alpha: 0.88)
        snow.particleVelocity = 1.0
        snow.particleVelocityVariation = 0.7
        snow.emitterShape = SCNBox(width: 62, height: 1, length: 74, chamferRadius: 0)
        snow.particleAngularVelocity = 0.5
        snow.particleAngularVelocityVariation = 0.5
        snow.isAffectedByGravity = false
        snow.blendMode = .alpha
        snow.loops = true
        snow.warmupDuration = 4
        snowEmitter.position = SCNVector3(0, 18, -20)
        snowEmitter.addParticleSystem(snow)
        rootNode.addChildNode(snowEmitter)
    }

    private func movePlow(delta: Float) {
        var horizontal: Float = 0
        var forward: Float = 0
        if pressedKeys.contains(123) || pressedKeys.contains(0) { horizontal -= 1 }
        if pressedKeys.contains(124) || pressedKeys.contains(2) { horizontal += 1 }
        if pressedKeys.contains(126) || pressedKeys.contains(13) { forward -= 1 }
        if pressedKeys.contains(125) || pressedKeys.contains(1) { forward += 1 }

        let magnitude = max(1, sqrt(horizontal * horizontal + forward * forward))
        let normalizedHorizontal = horizontal / magnitude
        let normalizedForward = forward / magnitude
        let smoothing = 1 - exp(-Double(delta) * 7.5)
        let targetX = normalizedHorizontal * moveSpeed
        let targetZ = normalizedForward * moveSpeed
        velocityX += (targetX - velocityX) * Float(smoothing)
        velocityZ += (targetZ - velocityZ) * Float(smoothing)
        if horizontal == 0 { velocityX *= exp(-delta * 2.8) }
        if forward == 0 { velocityZ *= exp(-delta * 2.8) }
        let nextX = Float(plow.position.x) + velocityX * delta
        let nextZ = Float(plow.position.z) + velocityZ * delta
        plow.position.x = CGFloat(min(max(nextX, -roadHalfWidth + 1.2), roadHalfWidth - 1.2))
        plow.position.z = CGFloat(min(max(nextZ, -42), 56))
        plow.eulerAngles.y = CGFloat(-velocityX * 0.025)
        let bladeLean = CGFloat(min(max(-velocityX * 0.012, -0.10), 0.10))
        blade.eulerAngles.y = 0.08 + bladeLean
    }

    func updateMovement(delta: Float) {
        stateLock.lock()
        defer { stateLock.unlock() }
        movePlow(delta: delta)
    }

    private func updateCamera(delta: Float) {
        let targetX = plow.position.x * 0.34
        let targetZ = plow.position.z + 27
        let smooth = CGFloat(1 - exp(-Double(delta) * 2.2))
        cameraNode.position.x += (targetX - cameraNode.position.x) * smooth
        cameraNode.position.z += (targetZ - cameraNode.position.z) * smooth
        cameraTarget.position.x = plow.position.x * 0.26
        cameraTarget.position.y = 0.8
        cameraTarget.position.z = plow.position.z - 10
        snowEmitter.position = SCNVector3(cameraNode.position.x, 18, cameraNode.position.z - 22)
    }

    private func animateWheels(delta: Float) {
        let spin = CGFloat((velocityZ * delta) / 0.45)
        for wheel in wheelNodes {
            wheel.eulerAngles.x += spin
        }
    }

    private func addTireTracks() {
        for side: CGFloat in [-1, 1] {
            let track = SCNNode(geometry: trackGeometry)
            track.position = SCNVector3(
                plow.position.x + side * 0.88,
                0.137,
                plow.position.z + 1.18
            )
            track.eulerAngles.y = -plow.eulerAngles.y
            rootNode.addChildNode(track)
            tireTracks.append(track)
        }
        while tireTracks.count > 240 {
            tireTracks.removeFirst().removeFromParentNode()
        }
    }

    private func addSnowBurst(at position: SCNVector3) {
        let burst = SCNParticleSystem()
        burst.birthRate = 0
        burst.particleLifeSpan = 0.62
        burst.particleLifeSpanVariation = 0.18
        burst.particleSize = 0.10
        burst.particleSizeVariation = 0.07
        burst.particleColor = NSColor(red: 0.94, green: 0.98, blue: 1, alpha: 0.88)
        burst.particleVelocity = 2.2
        burst.particleVelocityVariation = 1.1
        burst.birthRate = 180
        burst.particleAngularVelocity = 2
        burst.particleAngularVelocityVariation = 1.5
        burst.acceleration = SCNVector3(0, 1.1, 0)
        burst.isAffectedByGravity = true
        burst.blendMode = .alpha
        burst.loops = false
        let puff = SCNNode()
        puff.position = SCNVector3(position.x, 0.38, position.z)
        puff.addParticleSystem(burst)
        rootNode.addChildNode(puff)
        puff.runAction(.sequence([.wait(duration: 1.5), .removeFromParentNode()]))
    }

    private func clearNearbySnow(at time: TimeInterval) {
        let bladeX = Float(plow.position.x)
        let bladeZ = Float(plow.position.z) - 2.55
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
            addSnowBurst(at: patch.position)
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
                spawnSnow(at: Float.random(in: -42...56))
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

import Flutter
import UIKit
import MetalKit
import simd

final class MetalViewportFactory: NSObject, FlutterPlatformViewFactory {
    let messenger: FlutterBinaryMessenger
    init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }
    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        MetalViewport(frame: frame, id: viewId, args: args, messenger: messenger)
    }
}

final class MetalViewport: NSObject, FlutterPlatformView, UIGestureRecognizerDelegate {
    private let metalView: MTKView
    private var renderer: PlateRenderer?
    private let channel: FlutterMethodChannel
    private let orbitPan = UIPanGestureRecognizer()
    private let movePress = UILongPressGestureRecognizer()
    private let cutPress = UILongPressGestureRecognizer()
    private let gizmoPress = UILongPressGestureRecognizer()
    private let zoomPinch = UIPinchGestureRecognizer()
    private let gizmoView = TransformGizmoView(frame:.zero)
    private var activityObserver: NSObjectProtocol?
    private var movementEnabled = true
    private let paintPress = UILongPressGestureRecognizer()
    private var showingPlateMenu = false
    private var objectLabels: [String: UILabel] = [:]
    init(frame: CGRect, id: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
        metalView = MTKView(frame: frame, device: MTLCreateSystemDefaultDevice())
        channel = FlutterMethodChannel(name: "plate_studio/viewport/\(id)", binaryMessenger: messenger)
        super.init()
        metalView.isOpaque = true
        metalView.clipsToBounds = true
        metalView.clearColor = MTLClearColor(red: 0.28, green: 0.29, blue: 0.31, alpha: 1)
        metalView.depthStencilPixelFormat = .depth32Float
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.preferredFramesPerSecond = 30
        metalView.isPaused = true
        metalView.enableSetNeedsDisplay = true
        metalView.accessibilityLabel = "3D build plate. Touch and hold an object with a finger or Apple Pencil to move it. Touch and hold an empty area of the plate to open the plate menu. Drag briefly to rotate, and pinch to zoom."
        movementEnabled = (args as? [String: Any])?["movementEnabled"] as? Bool ?? false
        do {
            renderer = try PlateRenderer(view: metalView)
            renderer?.update(args as? [String: Any] ?? [:], replaceMesh: true)
            renderer?.onLabels = { [weak self] labels in self?.updateLabels(labels) }
            renderer?.gizmo.enabled = movementEnabled
            renderer?.onGizmo = { [weak self] drawing in
                guard let self else { return }
                self.gizmoView.frame = self.metalView.bounds
                self.gizmoView.drawing = drawing
                self.metalView.bringSubviewToFront(self.gizmoView)
            }
            renderer?.onCutPlane = { [weak self] drawing in
                guard let self else { return }
                self.gizmoView.plane = drawing?.points ?? []
                self.gizmoView.connectors = drawing?.connectors
                if let drawing { self.gizmoView.drawing = drawing.grips }
            }
            metalView.delegate = renderer
        } catch { NSLog("Metal viewport: %@", error.localizedDescription) }
        cutPress.addTarget(self,action:#selector(adjustCutPlane(_:)))
        cutPress.minimumPressDuration = 0
        cutPress.allowedTouchTypes = [UITouch.TouchType.direct,.stylus].map { NSNumber(value:$0.rawValue) }
        cutPress.delegate = self
        metalView.addGestureRecognizer(cutPress)
        paintPress.addTarget(self,action:#selector(paintModel(_:)))
        paintPress.minimumPressDuration = 0
        paintPress.allowedTouchTypes = [UITouch.TouchType.direct,.stylus].map { NSNumber(value:$0.rawValue) }
        paintPress.delegate = self
        metalView.addGestureRecognizer(paintPress)
        metalView.addSubview(gizmoView)
        gizmoPress.addTarget(self,action:#selector(transformObject(_:)))
        gizmoPress.minimumPressDuration = 0
        gizmoPress.allowedTouchTypes = [UITouch.TouchType.direct, .stylus].map { NSNumber(value:$0.rawValue) }
        gizmoPress.delegate = self
        metalView.addGestureRecognizer(gizmoPress)
        orbitPan.minimumNumberOfTouches = renderer?.paintTool == "none" ? 1 : 2
        orbitPan.maximumNumberOfTouches = renderer?.paintTool == "none" ? 1 : 2
        orbitPan.addTarget(self, action: #selector(pan(_:)))
        orbitPan.delegate = self
        metalView.addGestureRecognizer(orbitPan)
        movePress.addTarget(self, action: #selector(moveObject(_:)))
        movePress.minimumPressDuration = 0.35
        movePress.allowedTouchTypes = [UITouch.TouchType.direct, .stylus].map { NSNumber(value: $0.rawValue) }
        movePress.delegate = self
        metalView.addGestureRecognizer(movePress)
        zoomPinch.addTarget(self,action:#selector(pinch(_:))); zoomPinch.delegate = self
        metalView.addGestureRecognizer(zoomPinch)
        let reset = UITapGestureRecognizer(target: self, action: #selector(resetCamera))
        reset.numberOfTapsRequired = 2
        reset.delegate = self
        metalView.addGestureRecognizer(reset)
        let select = UITapGestureRecognizer(target:self,action:#selector(selectObject(_:)))
        select.delegate = self
        select.require(toFail:reset);metalView.addGestureRecognizer(select)
        activityObserver = NotificationCenter.default.addObserver(forName:UIApplication.willResignActiveNotification,object:nil,queue:.main) { [weak self] _ in
            self?.renderer?.cancelPaint(); self?.renderer?.cancelMove(); self?.renderer?.gizmo.cancel(); self?.renderer?.cutPlane.cancel(); self?.metalView.setNeedsDisplay()
        }
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self else { result(nil); return }
            guard let renderer = self.renderer else {
                result(FlutterError(code: "metal_unavailable", message: "The 3D view could not be initialized.", details: nil)); return
            }
            switch call.method {
            case "setMesh": renderer.update(call.arguments as? [String: Any] ?? [:], replaceMesh: true)
            case "setTransform": renderer.update(call.arguments as? [String: Any] ?? [:], replaceMesh: false)
            case "setSelection":
                let selection = call.arguments as? [String: Any]
                renderer.gizmo.cancel();renderer.cancelPaint();renderer.cutPlane.configure(nil)
                renderer.selected = selection?["selected"] as? String
                renderer.selectedIds = Set(selection?["selectedIds"] as? [String] ?? [])
            case "setCutPlane": renderer.cutPlane.configure(call.arguments);renderer.cancelMove();renderer.gizmo.cancel()
            case "setPainting": renderer.configurePainting(call.arguments as? [String:Any] ?? [:])
            case "setShowLabels": renderer.showLabels = call.arguments as? Bool ?? false
            case "setGizmoTool": renderer.gizmo.tool = GizmoTool(rawValue:call.arguments as? String ?? "none") ?? .none
            case "setMovementEnabled":
                self.movementEnabled = call.arguments as? Bool ?? false
                renderer.gizmo.enabled = self.movementEnabled
                if !self.movementEnabled { renderer.cancelMove();renderer.cancelPaint() }
            case "resetCamera": renderer.cancelPaint();renderer.cancelMove(); renderer.gizmo.cancel(); renderer.cutPlane.cancel(); renderer.resetCamera()
            case "setCamera": renderer.cancelPaint();renderer.cancelMove(); renderer.gizmo.cancel(); renderer.cutPlane.cancel(); renderer.setCamera(call.arguments as? String ?? "iso")
            default: result(FlutterMethodNotImplemented); return
            }
            self.orbitPan.minimumNumberOfTouches = renderer.paintTool == "none" ? 1 : 2
            self.orbitPan.maximumNumberOfTouches = renderer.paintTool == "none" ? 1 : 2
            self.metalView.setNeedsDisplay(); result(nil)
        }
    }
    func view() -> UIView { metalView }
    private func updateLabels(_ projections: [ObjectLabelProjection]) {
        let visible = Set(projections.map { $0.id })
        for id in Array(objectLabels.keys) where !visible.contains(id) {
            objectLabels.removeValue(forKey: id)?.removeFromSuperview()
        }
        for projection in projections {
            let label: UILabel
            if let existing = objectLabels[projection.id] { label = existing }
            else {
                label = UILabel()
                label.font = UIFont.preferredFont(forTextStyle: .caption1)
                label.adjustsFontForContentSizeCategory = true
                label.textColor = .white
                label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
                label.textAlignment = .center
                label.numberOfLines = 1
                label.lineBreakMode = .byTruncatingMiddle
                label.layer.cornerRadius = 4
                label.clipsToBounds = true
                label.isUserInteractionEnabled = false
                label.accessibilityIdentifier = "plate-object-label-\(projection.id)"
                objectLabels[projection.id] = label
                metalView.addSubview(label)
            }
            label.text = projection.name
            label.layer.borderWidth = projection.selected ? 2 : 0
            label.layer.borderColor = UIColor(red: 0, green: 0.68, blue: 0.26, alpha: 1).cgColor
            let textSize = label.sizeThatFits(CGSize(width: min(224, metalView.bounds.width-16), height: 100))
            let size = CGSize(width: min(metalView.bounds.width, textSize.width+16), height: max(28, textSize.height+8))
            let origin = CGPoint(x: min(max(0, projection.point.x-size.width/2), metalView.bounds.width-size.width),
                                 y: min(max(0, projection.point.y-size.height/2), metalView.bounds.height-size.height))
            label.frame = CGRect(origin: origin, size: size)
            metalView.bringSubviewToFront(label)
        }
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === cutPress {
            return renderer?.cutPlane.grips.enabled == true && renderer?.cutPlaneLayout(size:metalView.bounds.size)?.hit(gestureRecognizer.location(in:metalView)) == true
        }
        if renderer?.cutPlane.state != nil && gestureRecognizer !== orbitPan && gestureRecognizer !== zoomPinch { return false }
        if gestureRecognizer === paintPress { return movementEnabled && renderer?.paintTool != "none" && renderer?.pick(gestureRecognizer.location(in:metalView),size:metalView.bounds.size,paintableOnly:true) != nil }
        if renderer?.paintTool != "none", gestureRecognizer === movePress || gestureRecognizer === gizmoPress { return false }
        if gestureRecognizer === gizmoPress {
            return movementEnabled && renderer?.gizmoLayout(size:metalView.bounds.size)?.hit(gestureRecognizer.location(in:metalView)) != nil
        }
        return gestureRecognizer !== movePress || movementEnabled
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === zoomPinch { return true }
        if renderer?.cutPlane.state != nil {
            let hit = renderer?.cutPlaneLayout(size:metalView.bounds.size)?.hit(touch.location(in:metalView)) == true
            if gestureRecognizer === cutPress { return renderer?.cutPlane.grips.enabled == true && hit }
            return gestureRecognizer === orbitPan && !hit
        }
        if gestureRecognizer === cutPress { return false }
        if gestureRecognizer === paintPress { return movementEnabled && renderer?.paintTool != "none" }
        if renderer?.paintTool != "none" && gestureRecognizer !== orbitPan { return false }
        let hit = renderer?.gizmoLayout(size:metalView.bounds.size)?.hit(touch.location(in:metalView)) != nil
        return gestureRecognizer === gizmoPress ? movementEnabled && hit : !hit
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // A normal pan orbits immediately. Once the hold has begun, its movement
        // belongs to the object instead; the pan handler then ignores it.
        (gestureRecognizer === cutPress && other === zoomPinch) ||
        (gestureRecognizer === zoomPinch && other === cutPress) ||
        (gestureRecognizer === paintPress && other === zoomPinch) ||
        (gestureRecognizer === zoomPinch && other === paintPress) ||
        (gestureRecognizer === orbitPan && other === zoomPinch) ||
        (gestureRecognizer === zoomPinch && other === orbitPan) ||
        (gestureRecognizer === gizmoPress && other === zoomPinch) ||
        (gestureRecognizer === zoomPinch && other === gizmoPress) ||
        (gestureRecognizer === movePress && other === orbitPan) ||
        (gestureRecognizer === orbitPan && other === movePress)
    }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        guard g.state == .began || g.state == .changed else { return }
        let delta = g.translation(in: metalView)
        if renderer?.move == nil && renderer?.gizmo.drag == nil && renderer?.cutPlane.grips.drag == nil && renderer?.cutPlane.connectors.drag == nil && !showingPlateMenu { renderer?.orbit(dx: Float(delta.x), dy: Float(delta.y)) }
        g.setTranslation(.zero, in: metalView); metalView.setNeedsDisplay()
    }
    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        if g.state == .began { renderer?.cancelPaint(); renderer?.cancelMove(); renderer?.gizmo.cancel(); renderer?.cutPlane.cancel() }
        renderer?.zoom(Float(g.scale)); g.scale = 1; metalView.setNeedsDisplay()
    }
    @objc private func selectObject(_ gesture: UITapGestureRecognizer) {
        if let hit=renderer?.pick(gesture.location(in:metalView),size:metalView.bounds.size) { channel.invokeMethod("selected",arguments:hit.id) }
    }
    @objc private func paintModel(_ gesture: UILongPressGestureRecognizer) {
        guard let renderer else { return }
        let point=gesture.location(in:metalView), size=metalView.bounds.size
        switch gesture.state {
        case .began: renderer.beginPaint(point,size:size)
        case .changed: renderer.continuePaint(point,size:size)
        case .ended:
            renderer.continuePaint(point,size:size)
            if let stroke=renderer.paintStroke {
                channel.invokeMethod("paintFaces",arguments:["id":stroke.id,"faces":stroke.faces.sorted(),"tool":stroke.tool,"value":stroke.value,"revision":stroke.revision]) { [weak self] accepted in
                    if accepted as? Bool != true, self?.renderer?.paintStroke?.token == stroke.token {self?.renderer?.cancelPaint();self?.metalView.setNeedsDisplay()}
                }
            }
        case .cancelled,.failed: renderer.cancelPaint()
        default: break
        }
        metalView.setNeedsDisplay()
    }
    @objc private func adjustCutPlane(_ gesture: UILongPressGestureRecognizer) {
        guard let renderer else { return }
        let point = gesture.location(in:metalView), cut = renderer.cutPlane
        if cut.connectors.interactive {
            switch gesture.state {
            case .began:
                if let drawing=renderer.cutPlaneLayout(size:metalView.bounds.size)?.connectors,
                   cut.connectors.begin(point,drawing:drawing) { UISelectionFeedbackGenerator().selectionChanged() }
            case .changed: cut.connectors.update(point)
            case .ended:
                cut.connectors.update(point)
                if let (token,args)=cut.connectors.finish() {
                    channel.invokeMethod("cutConnectorChanged",arguments:args) { [weak self] accepted in
                        guard let self, self.renderer?.cutPlane.connectors.drag?.token == token else { return }
                        if accepted as? Bool != true {self.renderer?.cutPlane.cancel();self.metalView.setNeedsDisplay()}
                    }
                }
            case .cancelled,.failed: cut.cancel()
            default: break
            }
            metalView.setNeedsDisplay();return
        }
        switch gesture.state {
        case .began:
            if let layout = renderer.cutPlaneLayout(size:metalView.bounds.size)?.grips,
               cut.grips.begin(point,layout:layout) { UISelectionFeedbackGenerator().selectionChanged() }
        case .changed: cut.grips.update(point)
        case .ended:
            cut.grips.update(point)
            if let drag = cut.grips.finish(), let args = cut.message() {
                channel.invokeMethod("cutPlaneChanged",arguments:args) { [weak self] accepted in
                    guard let self, self.renderer?.cutPlane.grips.drag?.token == drag.token else { return }
                    if accepted as? Bool != true { self.renderer?.cutPlane.cancel(); self.metalView.setNeedsDisplay() }
                }
            }
        case .cancelled, .failed: cut.cancel()
        default: break
        }
        metalView.setNeedsDisplay()
    }
    @objc private func transformObject(_ gesture: UILongPressGestureRecognizer) {
        guard let renderer else { return }
        let point = gesture.location(in:metalView)
        switch gesture.state {
        case .began:
            if movementEnabled, let drawing = renderer.gizmoLayout(size:metalView.bounds.size), renderer.gizmo.begin(point,layout:drawing) {
                renderer.cancelMove(); UISelectionFeedbackGenerator().selectionChanged()
            }
        case .changed: renderer.gizmo.update(point)
        case .ended:
            renderer.gizmo.update(point)
            if let drag = renderer.gizmo.finish() {
                channel.invokeMethod("transformObject",arguments:["id":drag.target.id,"ids":drag.target.ids.sorted(),"revision":drag.target.revision,"tool":drag.tool.rawValue,"delta":drag.delta]) { [weak self] accepted in
                    guard let self, self.renderer?.gizmo.drag?.token == drag.token else { return }
                    if accepted as? Bool != true { self.renderer?.gizmo.cancel(); self.metalView.setNeedsDisplay() }
                }
            }
        case .cancelled, .failed: renderer.gizmo.cancel()
        default: break
        }
        metalView.setNeedsDisplay()
    }
    @objc private func moveObject(_ gesture: UILongPressGestureRecognizer) {
        guard let renderer else { return }
        let point = gesture.location(in: metalView), size = metalView.bounds.size
        switch gesture.state {
        case .began:
            showingPlateMenu = false
            if movementEnabled, let id = renderer.beginMove(point, size: size) {
                channel.invokeMethod("moveStarted", arguments: id)
                UISelectionFeedbackGenerator().selectionChanged()
            } else if movementEnabled, renderer.move == nil, renderer.isOnBed(point, size: size) {
                showingPlateMenu = true
                channel.invokeMethod("plateContextMenu", arguments: ["x": Double(point.x), "y": Double(point.y)])
            }
        case .changed:
            renderer.updateMove(point, size: size)
        case .ended:
            if showingPlateMenu { showingPlateMenu = false; break }
            renderer.updateMove(point, size: size)
            if let move = renderer.move, simd_length_squared(move.offset) > 0.00000001 {
                // Keep the GPU preview until Dart replaces the mesh. No vertex
                // buffers or undo snapshots are rebuilt during the gesture.
                channel.invokeMethod("moveObject", arguments: [
                    "id": move.id, "dx": Double(move.offset.x),
                    "dy": Double(-move.offset.z), "revision": move.revision
                ]) { [weak self] accepted in
                    guard let self, self.renderer?.move?.token == move.token else { return }
                    if accepted as? Bool != true {
                        self.renderer?.cancelMove(); self.metalView.setNeedsDisplay()
                    }
                }
            } else { renderer.cancelMove() }
        case .cancelled, .failed:
            showingPlateMenu = false
            renderer.cancelMove()
        default: break
        }
        metalView.setNeedsDisplay()
    }
    @objc private func resetCamera() { renderer?.cancelMove(); renderer?.gizmo.cancel(); renderer?.cutPlane.cancel(); renderer?.resetCamera(); metalView.setNeedsDisplay() }
    deinit {
        if let activityObserver { NotificationCenter.default.removeObserver(activityObserver) }
        channel.setMethodCallHandler(nil)
    }
}

private struct MeshVertex { var position: SIMD4<Float>; var normal: SIMD4<Float>; var tint = SIMD4<Float>(repeating:0) }
private struct SceneUniforms { var projectionView: simd_float4x4; var model: simd_float4x4; var color: SIMD4<Float>; var cutPlane = SIMD4<Float>(repeating:0); var cutOptions = SIMD4<Float>(repeating:0) }
private enum RendererError: Error { case unavailable }
struct MeshHit { let id: String; let point: SIMD3<Float>; var facet: Int = 0 }
struct PaintStroke { let token = UUID(); let id:String; let revision:Int; let tool:String; let value:Int; var faces:Set<Int> = [] }
struct ObjectMove {
    let token = UUID()
    let id: String
    let ids: Set<String>
    let revision: Int
    let anchor: SIMD3<Float>
    var offset = SIMD3<Float>.zero
}
struct ObjectLabelProjection {
    let id: String
    let name: String
    let point: CGPoint
    let depth: Float
    let selected: Bool
}
private struct ObjectLabelAnchor {
    let id: String
    let name: String
    let point: SIMD3<Float>
}

final class PlateRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let depth: MTLDepthStencilState
    var bedShape = [SIMD2<Float>]()
    var bedCount = 0
    var meshBuffer: MTLBuffer?, bedBuffer: MTLBuffer?, gridBuffer: MTLBuffer?
    var meshCount = 0, gridCount = 0
    var ranges: [[String:Any]] = []
    var selected: String?
    var selectedIds: Set<String> = []
    var showLabels = false
    var onLabels: (([ObjectLabelProjection]) -> Void)?
    let cutPlane = CutPlaneGizmo()
    var onCutPlane: ((CutPlaneDrawing?) -> Void)?
    let gizmo = TransformGizmo()
    var onGizmo: ((GizmoLayout?) -> Void)?
    private var labelAnchors: [ObjectLabelAnchor] = []
    var move: ObjectMove?
    var revision = 0
    var lastProjection = matrix_identity_float4x4
    var scale: Float = 1, rotation: Float = 0, bed: Float = 256, bedDepth: Float = 256
    var yaw: Float = 0.65, pitch: Float = 0.75, distance: Float = 450
    var modelHeight: Float = 0

    init(view: MTKView) throws {
        guard let device = view.device, let queue = device.makeCommandQueue() else { throw RendererError.unavailable }
        self.device = device; self.queue = queue
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        struct V { float4 position; float4 normal; float4 tint; };
        struct U { float4x4 projectionView; float4x4 model; float4 color; float4 cutPlane; float4 cutOptions; };
        struct Out { float4 position [[position]]; float3 normal; float4 color; float cutDistance; float cutEnabled; };
        vertex Out vertexMain(uint id [[vertex_id]], const device V* vertices [[buffer(0)]], constant U& u [[buffer(1)]]) {
            Out o; float4 world = u.model * vertices[id].position; o.position = u.projectionView * world; o.cutDistance = dot(u.cutPlane,world); o.cutEnabled = u.cutOptions.x;
            float3x3 normals = float3x3(cross(u.model[1].xyz,u.model[2].xyz), cross(u.model[2].xyz,u.model[0].xyz), cross(u.model[0].xyz,u.model[1].xyz));
            o.normal = normals * vertices[id].normal.xyz; o.color = vertices[id].tint.a > 0 ? vertices[id].tint : u.color; return o;
        }
        fragment float4 fragmentMain(Out in [[stage_in]], bool front [[front_facing]]) {
            float3 n = normalize(in.normal); if(!front) n = -n;
            float light = 0.40 + 0.60 * max(dot(n, normalize(float3(-0.4,0.9,0.5))), 0.0);
            float3 color = in.color.rgb;
            if(in.cutEnabled > 0.5) {
                color = in.cutDistance >= 0 ? float3(0.25,0.6,1) : float3(1,0.55,0.2);
                float width = max(fwidth(in.cutDistance)*1.3,0.06);
                color = mix(float3(1,0.9,0.2),color,smoothstep(width,width*1.6,abs(in.cutDistance)));
            }
            return float4(color * light, in.color.a);
        }
        """
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
        descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
        descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
        descriptor.depthAttachmentPixelFormat = view.depthStencilPixelFormat
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let depthDescriptor = MTLDepthStencilDescriptor(); depthDescriptor.depthCompareFunction = .lessEqual; depthDescriptor.isDepthWriteEnabled = true
        guard let depth = device.makeDepthStencilState(descriptor: depthDescriptor) else { throw RendererError.unavailable }
        self.depth = depth
        super.init(); rebuildBed()
    }
    func update(_ args: [String: Any], replaceMesh: Bool) {
        cancelPaint()
        configurePainting(args)
        cancelMove()
        gizmo.cancel()
        if args.keys.contains("cutPlane") { cutPlane.configure(args["cutPlane"]) } else if replaceMesh { cutPlane.configure(nil) }
        if let name = args["gizmoTool"] as? String { gizmo.tool = GizmoTool(rawValue:name) ?? .none }
        scale = (args["scale"] as? NSNumber)?.floatValue ?? scale
        rotation = ((args["rotation"] as? NSNumber)?.floatValue ?? 0) * .pi / 180
        let newBed = (args["bed"] as? NSNumber)?.floatValue ?? bed
        let newDepth = (args["depth"] as? NSNumber)?.floatValue ?? newBed
        let shape = (args["bedShape"] as? [[NSNumber]] ?? []).compactMap { p -> SIMD2<Float>? in
            guard p.count == 2, p[0].floatValue.isFinite, p[1].floatValue.isFinite else { return nil }
            return SIMD2(p[0].floatValue-newBed/2,newDepth/2-p[1].floatValue)
        }
        if newBed != bed || newDepth != bedDepth || shape != bedShape { bed = newBed; bedDepth = newDepth; bedShape = shape; rebuildBed() }
        ranges = args["objects"] as? [[String:Any]] ?? ranges
        selected = args["selected"] as? String
        if let ids = args["selectedIds"] as? [String] { selectedIds = Set(ids) }
        if let show = args["showLabels"] as? Bool { showLabels = show }
        guard replaceMesh else { return }
        revision = args["revision"] as? Int ?? revision
        meshBuffer = nil; meshCount = 0; modelHeight = 0; labelAnchors = []
        guard let data = (args["vertices"] as? FlutterStandardTypedData)?.data, !data.isEmpty,
              data.count % 36 == 0, data.count <= 600000*36 else { resetCamera(); return }
        var vertices = [MeshVertex](); vertices.reserveCapacity(data.count/12)
        data.withUnsafeBytes { bytes in
            for triangle in stride(from: 0, to: data.count, by: 36) {
                var p = [SIMD3<Float>]()
                for v in 0..<3 {
                    let offset = triangle + v*12
                    let x = bytes.loadUnaligned(fromByteOffset: offset, as: Float.self)
                    let y = bytes.loadUnaligned(fromByteOffset: offset+4, as: Float.self)
                    let z = bytes.loadUnaligned(fromByteOffset: offset+8, as: Float.self)
                    p.append(SIMD3(x,z,-y)); modelHeight = max(modelHeight,z)
                }
                let cross = simd_cross(p[1]-p[0],p[2]-p[0])
                let normal = simd_length_squared(cross) > 1e-12 ? simd_normalize(cross) : SIMD3<Float>(0,1,0)
                for point in p { vertices.append(MeshVertex(position: SIMD4(point,1), normal: SIMD4(normal,0))) }
            }
        }
        meshCount = vertices.count; meshBuffer = buffer(vertices)
        updatePaintColors()
        for range in ranges {
            let start = range["start"] as? Int ?? 0, count = range["count"] as? Int ?? 0
            guard let id = range["id"] as? String, let name = range["name"] as? String,
                  start >= 0, count > 0, start+count <= vertices.count else { continue }
            var minimum = SIMD3<Float>(repeating: .infinity), maximum = SIMD3<Float>(repeating: -.infinity)
            for index in start..<(start+count) {
                let v = vertices[index].position, point = SIMD3(v.x,v.y,v.z)
                minimum = simd_min(minimum, point); maximum = simd_max(maximum, point)
            }
            labelAnchors.append(ObjectLabelAnchor(id: id, name: name, point: (minimum+maximum)/2))
        }
        if meshCount == 0 { resetCamera() }
    }
    var viewportAspect: Float = 1
    func resetCamera() { yaw = 0.65; pitch = 0.75; distance = max(bed,bedDepth)*2.1 / min(1,max(0.25,viewportAspect)) }
    func setCamera(_ name: String) {
        switch name {
        case "top": yaw = 0; pitch = 1.569
        case "front": yaw = 0; pitch = 0.05
        case "rear": yaw = .pi; pitch = 0.05
        case "left": yaw = -.pi/2; pitch = 0.05
        case "right": yaw = .pi/2; pitch = 0.05
        default: resetCamera()
        }
    }
    func orbit(dx: Float, dy: Float) { yaw -= dx*0.008; pitch = min(1.48,max(0.10,pitch+dy*0.008)) }
    func zoom(_ factor: Float) { if factor > 0 { distance = min(1800,max(35,distance/factor)) } }
    private func buffer(_ vertices: [MeshVertex]) -> MTLBuffer? {
        vertices.withUnsafeBytes { b in guard let p = b.baseAddress else { return nil }; return device.makeBuffer(bytes: p, length: b.count, options: .storageModeShared) }
    }
    private var platePolygon: [SIMD2<Float>] {
        bedShape.count >= 3 ? bedShape : [SIMD2(-bed/2,-bedDepth/2),SIMD2(bed/2,-bedDepth/2),SIMD2(bed/2,bedDepth/2),SIMD2(-bed/2,bedDepth/2)]
    }
    private func plateContains(_ p: SIMD2<Float>) -> Bool {
        let polygon = platePolygon
        var inside = false
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i+1)%polygon.count]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x { inside.toggle() }
        }
        return inside
    }
    private func rebuildBed() {
        let polygon = platePolygon
        // Scanline trapezoids handle both round and concave desktop bed polygons.
        func crossings(_ y: Float, swapped: Bool = false) -> [(SIMD2<Float>,SIMD2<Float>)] {
            var edges = [(SIMD2<Float>,SIMD2<Float>)]()
            for i in polygon.indices {
                let a = swapped ? SIMD2(polygon[i].y,polygon[i].x) : polygon[i]
                let n = polygon[(i+1)%polygon.count]
                let b = swapped ? SIMD2(n.y,n.x) : n
                if (a.y > y) != (b.y > y) { edges.append((a,b)) }
            }
            return edges.sorted { xAt($0,y) < xAt($1,y) }
        }
        func xAt(_ edge: (SIMD2<Float>,SIMD2<Float>), _ y: Float) -> Float {
            edge.0.x+(edge.1.x-edge.0.x)*(y-edge.0.y)/(edge.1.y-edge.0.y)
        }
        func vertex(_ x: Float, _ y: Float, _ h: Float) -> MeshVertex {
            MeshVertex(position: SIMD4(x,h,y,1), normal: SIMD4(0,1,0,0))
        }
        var triangles = [MeshVertex](), grid = [MeshVertex]()
        let levels = Array(Set(polygon.map { $0.y })).sorted()
        for band in 0..<max(0,levels.count-1) {
            let lo = levels[band], hi = levels[band+1], edges = crossings((lo+hi)/2)
            for i in stride(from: 0, to: edges.count-1, by: 2) {
                let a=vertex(xAt(edges[i],lo),lo,-0.05), b=vertex(xAt(edges[i+1],lo),lo,-0.05)
                let c=vertex(xAt(edges[i+1],hi),hi,-0.05), d=vertex(xAt(edges[i],hi),hi,-0.05)
                triangles += [a,c,b,a,d,c]
            }
        }
        for swapped in [false,true] {
            let extent = swapped ? bed/2 : bedDepth/2
            for y in stride(from: -extent+0.001, through: extent, by: 10) {
                let edges = crossings(y,swapped:swapped)
                for i in stride(from: 0, to: max(0,edges.count-1), by: 2) {
                    for x in [xAt(edges[i],y),xAt(edges[i+1],y)] { grid.append(swapped ? vertex(y,x,0.05) : vertex(x,y,0.05)) }
                }
            }
        }
        for i in polygon.indices {
            for p in [polygon[i],polygon[(i+1)%polygon.count]] { grid.append(vertex(p.x,p.y,0.05)) }
        }
        bedCount=triangles.count; bedBuffer=buffer(triangles)
        gridCount=grid.count; gridBuffer=buffer(grid)
    }
    private var modelMatrix: simd_float4x4 {
        let c = cos(rotation)*scale, s = sin(rotation)*scale
        return simd_float4x4(columns:(SIMD4(c,0,-s,0), SIMD4(0,scale,0,0), SIMD4(s,0,c,0), SIMD4(0,0.1,0,1)))
    }
    private func ray(_ point: CGPoint, size: CGSize) -> (origin: SIMD3<Float>, direction: SIMD3<Float>)? {
        guard size.width > 0 && size.height > 0 else { return nil }
        let inverse=simd_inverse(lastProjection)
        let x=Float(point.x/size.width)*2-1, y=1-Float(point.y/size.height)*2
        let near=inverse*SIMD4<Float>(x,y,0,1), far=inverse*SIMD4<Float>(x,y,1,1)
        let origin=SIMD3(near.x,near.y,near.z)/near.w
        let direction=simd_normalize(SIMD3(far.x,far.y,far.z)/far.w-origin)
        guard (0..<3).allSatisfy({ origin[$0].isFinite && direction[$0].isFinite }) else { return nil }
        return (origin, direction)
    }
    func pick(_ point: CGPoint, size: CGSize, paintableOnly:Bool=false) -> MeshHit? {
        guard let buffer=meshBuffer, let (origin,direction)=ray(point,size:size) else {return nil}
        let vertices=buffer.contents().bindMemory(to:MeshVertex.self,capacity:meshCount)
        var closest=Float.infinity, hit:MeshHit?
        for range in ranges {
            guard let id=range["id"] as? String else {continue}
            if paintableOnly && (range["volumeType"] as? String ?? "part") != "part" {continue}
            let start=range["start"] as? Int ?? 0, count=range["count"] as? Int ?? 0
            if start<0 || count<3 || start+count>meshCount {continue}
            let model=modelMatrix(for:id)
            for i in stride(from:start,to:start+count,by:3) {
                func vertex(_ index:Int)->SIMD3<Float> {let p=model*vertices[index].position;return SIMD3(p.x,p.y,p.z)}
                let a=vertex(i),b=vertex(i+1),c=vertex(i+2),e1=b-a,e2=c-a
                let h=simd_cross(direction,e2),det=simd_dot(e1,h)
                if abs(det)<0.000001 {continue}
                let s=origin-a,u=simd_dot(s,h)/det
                if u<0 || u>1 {continue}
                let q=simd_cross(s,e1),v=simd_dot(direction,q)/det
                if v<0 || u+v>1 {continue}
                let t=simd_dot(e2,q)/det
                if t>0 && t<closest {closest=t;hit=MeshHit(id:id,point:origin+direction*t,facet:(i-start)/3)}
            }
        }
        return hit
    }
    var paintTool="none", paintValue=1, brushRadius:Float=4
    var paintStroke:PaintStroke?
    func configurePainting(_ args:[String:Any]) {
        if let tool=args["paintTool"] as? String {paintTool=tool}
        if let value=args["paintValue"] as? Int {paintValue=value}
        if let radius=args["brushRadius"] as? NSNumber {brushRadius=max(0.5,min(30,radius.floatValue))}
        cancelPaint()
    }
    func cancelPaint() {paintStroke=nil;updatePaintColors()}
    func beginPaint(_ point:CGPoint,size:CGSize) {
        guard paintTool != "none", let hit=pick(point,size:size,paintableOnly:true) else {return}
        paintStroke=PaintStroke(id:hit.id,revision:revision,tool:paintTool,value:paintValue)
        continuePaint(point,size:size)
    }
    func continuePaint(_ point:CGPoint,size:CGSize) {
        guard let stroke=paintStroke,let hit=pick(point,size:size,paintableOnly:true),hit.id==stroke.id,
              let range=ranges.first(where:{$0["id"] as? String == hit.id}),let buffer=meshBuffer,
              let ray=ray(point,size:size) else {return}
        let start=range["start"] as? Int ?? 0, count=range["count"] as? Int ?? 0
        let vertices=buffer.contents().bindMemory(to:MeshVertex.self,capacity:meshCount),model=modelMatrix(for:hit.id)
        paintStroke?.faces.insert(hit.facet)
        for i in stride(from:start,to:start+count,by:3) {
            func vertex(_ index:Int)->SIMD3<Float> {let p=model*vertices[index].position;return SIMD3(p.x,p.y,p.z)}
            let a=vertex(i),b=vertex(i+1),c=vertex(i+2),centre=(a+b+c)/3
            if simd_dot(simd_cross(b-a,c-a),ray.direction)>=0 {continue}
            if simd_distance_squared(centre,hit.point)<=brushRadius*brushRadius {paintStroke?.faces.insert((i-start)/3)}
        }
        updatePaintColors()
    }
    func updatePaintColors() {
        guard let buffer=meshBuffer else {return}
        let vertices=buffer.contents().bindMemory(to:MeshVertex.self,capacity:meshCount)
        let tool=paintTool == "none" ? "material" : paintTool
        let palette:[SIMD4<Float>]=[SIMD4(0.25,0.75,0.42,1),SIMD4(0.25,0.55,0.95,1),SIMD4(0.95,0.55,0.2,1),SIMD4(0.8,0.3,0.7,1)]
        for range in ranges {
            let start=range["start"] as? Int ?? 0,count=range["count"] as? Int ?? 0
            if start<0 || count<0 || start+count>meshCount {continue}
            var marks:[Int:Int]=[:]
            if let data=range["paint"] as? [String:Any],let rows=data[tool] as? [[Int]] {for row in rows where row.count==2 {marks[row[0]]=row[1]}}
            if let stroke=paintStroke,stroke.id==range["id"] as? String {for face in stroke.faces {marks[face]=stroke.value}}
            for i in stride(from:start,to:start+count,by:3) {
                let state=marks[(i-start)/3] ?? 0
                let tint:SIMD4<Float> = state==0 ? .zero : tool=="material" ? palette[max(0,state-1)%palette.count] : state==1 ? SIMD4(0.15,0.9,0.45,1) : SIMD4(1,0.2,0.2,1)
                for j in i..<min(i+3,meshCount) {vertices[j].tint=tint}
            }
        }
    }
    func beginMove(_ point: CGPoint, size: CGSize) -> String? {
        guard move == nil, let hit = pick(point, size: size) else { return nil }
        selected = hit.id
        move = ObjectMove(id: hit.id, ids: selectedIds.contains(hit.id) ? selectedIds : [hit.id], revision: revision, anchor: hit.point)
        return hit.id
    }
    func updateMove(_ point: CGPoint, size: CGSize) {
        guard let move, let (origin, direction) = ray(point, size: size), abs(direction.y) > 0.0001 else { return }
        // Metal uses Y up; the slicer uses Z up. Follow the grab point in a
        // horizontal plane so the object retains its original height.
        let t = (move.anchor.y-origin.y)/direction.y
        guard t > 0 && t.isFinite else { return }
        let position = origin + direction*t
        self.move?.offset = SIMD3(position.x-move.anchor.x, 0, position.z-move.anchor.z)
    }
    func cancelMove() { move = nil }
    func isOnBed(_ point: CGPoint, size: CGSize) -> Bool {
        guard let (origin, direction) = ray(point, size: size), abs(direction.y) > 0.0001 else { return false }
        let t = -origin.y / direction.y
        let p = origin + direction*t
        return t > 0 && plateContains(SIMD2(p.x,p.z))
    }
    private func modelMatrix(for id: String?) -> simd_float4x4 {
        var matrix = modelMatrix
        if let move, let id, move.ids.contains(id) { matrix.columns.3 += SIMD4(move.offset, 0) }
        if let drag = gizmo.drag, let id, drag.target.ids.contains(id) { matrix = drag.preview * matrix }
        return matrix
    }
    func cutPlaneLayout(size: CGSize) -> CutPlaneDrawing? {
        cutPlane.layout(projection:GizmoProjection(matrix:lastProjection,size:size))
    }
    func gizmoLayout(size: CGSize) -> GizmoLayout? {
        guard cutPlane.state == nil else { return nil }
        let ids = selectedIds.isEmpty ? Set(selected.map { [$0] } ?? []) : selectedIds
        guard let id = ids.sorted().first else { return nil }
        let selectedRanges = ranges.filter { ($0["id"] as? String).map { ids.contains($0) } ?? false }
        guard selectedRanges.count == ids.count else { return nil }
        let pivot: SIMD3<Float>
        var orientation = matrix_identity_float3x3
        if ids.count == 1 {
            let range = selectedRanges[0]
            guard let p = range["pivot"] as? [NSNumber], p.count == 3,
                  let a = range["rotation"] as? [NSNumber], a.count == 3,
                  p.allSatisfy({ $0.floatValue.isFinite }), a.allSatisfy({ $0.floatValue.isFinite }) else { return nil }
            pivot = SIMD3(p[0].floatValue,p[2].floatValue,-p[1].floatValue)
            orientation = simd_float3x3(
                simd_quatf(angle:a[2].floatValue * .pi/180,axis:gizmoAxes[2]) *
                simd_quatf(angle:a[1].floatValue * .pi/180,axis:gizmoAxes[1]) *
                simd_quatf(angle:a[0].floatValue * .pi/180,axis:gizmoAxes[0]))
        } else {
            var low = SIMD3<Float>(repeating:.infinity), high = SIMD3<Float>(repeating:-.infinity)
            for range in selectedRanges {
                guard let b = range["bounds"] as? [NSNumber], b.count == 6,
                      b.allSatisfy({ $0.floatValue.isFinite }),
                      (0..<3).allSatisfy({ b[$0].floatValue <= b[$0+3].floatValue }) else { return nil }
                low = simd_min(low,SIMD3(b[0].floatValue,b[2].floatValue,-b[4].floatValue))
                high = simd_max(high,SIMD3(b[3].floatValue,b[5].floatValue,-b[1].floatValue))
            }
            pivot = (low+high)/2
        }
        var p = modelMatrix * SIMD4(pivot,1)
        if let move, ids.isSubset(of:move.ids) { p += SIMD4(move.offset,0) }
        let target = GizmoTarget(id:id,ids:ids,revision:revision,pivot:SIMD3(p.x,p.y,p.z),orientation:orientation)
        return gizmo.layout(target:target,projection:GizmoProjection(matrix:lastProjection,size:size))
    }
    func projectedLabels(size: CGSize) -> [ObjectLabelProjection] {
        guard showLabels, size.width > 0, size.height > 0 else { return [] }
        return labelAnchors.compactMap { anchor in
            let clip = lastProjection * modelMatrix(for: anchor.id) * SIMD4(anchor.point, 1)
            guard clip.w > 0 else { return nil }
            let ndc = SIMD3(clip.x,clip.y,clip.z)/clip.w
            guard ndc.x.isFinite, ndc.y.isFinite, ndc.z.isFinite,
                  abs(ndc.x) <= 1, abs(ndc.y) <= 1, ndc.z >= 0, ndc.z <= 1 else { return nil }
            return ObjectLabelProjection(id: anchor.id, name: anchor.name,
                point: CGPoint(x: CGFloat((ndc.x+1)/2)*size.width, y: CGFloat((1-ndc.y)/2)*size.height),
                depth: ndc.z, selected: selectedIds.contains(anchor.id) || selected == anchor.id)
        }.sorted { a, b in a.selected == b.selected ? a.depth > b.depth : !a.selected }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        cancelMove()
        gizmo.cancel(); cutPlane.cancel()
        if size.height > 0 { viewportAspect = Float(size.width/size.height); resetCamera() }
        // Flutter finishes updating platform-view bounds after Metal's resize
        // callback. Redraw once that layout settles so the mesh and touch grips
        // use the same final viewport size, including after device rotation.
        DispatchQueue.main.async { [weak view] in view?.setNeedsDisplay() }
    }
    func draw(in view: MTKView) {
        guard view.drawableSize.height > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = queue.makeCommandBuffer(), let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        let target = SIMD3<Float>(0,min(modelHeight*scale/2,80),0)
        let eye = target + SIMD3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
        let projectionView = perspective(aspect: Float(view.drawableSize.width/view.drawableSize.height)) * lookAt(eye: eye, target: target)
        lastProjection = projectionView
        onLabels?(projectedLabels(size: view.bounds.size))
        onGizmo?(gizmoLayout(size:view.bounds.size))
        onCutPlane?(cutPlaneLayout(size:view.bounds.size))
        encoder.setRenderPipelineState(pipeline); encoder.setDepthStencilState(depth); encoder.setCullMode(.none)
        func draw(_ b: MTLBuffer?, count: Int, type: MTLPrimitiveType, model: simd_float4x4, color: SIMD4<Float>, start: Int = 0, cut: Bool = false) {
            guard let b, count > 0 else { return }
            var u = SceneUniforms(projectionView: projectionView, model: model, color: color)
            if cut, let plane = cutPlane.preview {
                u.cutPlane = SIMD4(plane.normal,-simd_dot(plane.normal,plane.origin)); u.cutOptions.x = 1
            }
            encoder.setVertexBuffer(b, offset: 0, index: 0); encoder.setVertexBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: type, vertexStart: start, vertexCount: count)
        }
        draw(bedBuffer,count:bedCount,type:.triangle,model:matrix_identity_float4x4,color:SIMD4(0.35,0.36,0.38,1))
        draw(gridBuffer,count:gridCount,type:.line,model:matrix_identity_float4x4,color:SIMD4(0.48,0.49,0.52,1))
        let model = modelMatrix
        let colors: [SIMD4<Float>] = [SIMD4(0.25,0.75,0.42,1),SIMD4(0.25,0.55,0.95,1),SIMD4(0.95,0.55,0.2,1),SIMD4(0.8,0.3,0.7,1)]
        if ranges.isEmpty { draw(meshBuffer,count:meshCount,type:.triangle,model:model,color:colors[0]) }
        else { for range in ranges {
            let start=range["start"] as? Int ?? 0, count=range["count"] as? Int ?? 0
            guard start>=0 && count>0 && start+count<=meshCount else { continue }
            var color=colors[max(0,(range["filament"] as? Int ?? 1)-1)%colors.count]
            if let id = range["id"] as? String, selectedIds.contains(id) || id == selected { color = simd_min(color*1.35,SIMD4<Float>(repeating:1));color.w=1 }
            let modifier=(range["volumeType"] as? String ?? "part") != "part"
            if modifier {color=SIMD4(1,0.65,0.15,1);encoder.setTriangleFillMode(.lines)}
            draw(meshBuffer,count:count,type:.triangle,model:modelMatrix(for:range["id"] as? String),color:color,start:start,cut:(range["id"] as? String) == cutPlane.state?.id)
            if modifier {encoder.setTriangleFillMode(.fill)}
        }}
        encoder.endEncoding(); command.present(drawable); command.commit()
    }
    private func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>) -> simd_float4x4 {
        let z = simd_normalize(eye-target), x = simd_normalize(simd_cross(SIMD3<Float>(0,1,0),z)), y = simd_cross(z,x)
        return simd_float4x4(columns:(SIMD4(x.x,y.x,z.x,0),SIMD4(x.y,y.y,z.y,0),SIMD4(x.z,y.z,z.z,0),SIMD4(-simd_dot(x,eye),-simd_dot(y,eye),-simd_dot(z,eye),1)))
    }
    private func perspective(aspect: Float) -> simd_float4x4 {
        let y: Float = 1/tan(0.65/2), z: Float = 4000/(1-4000)
        return simd_float4x4(columns:(SIMD4(y/aspect,0,0,0),SIMD4(0,y,0,0),SIMD4(0,0,z,-1),SIMD4(0,0,z,0)))
    }
}

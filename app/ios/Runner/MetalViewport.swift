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

final class MetalViewport: NSObject, FlutterPlatformView {
    private let metalView: MTKView
    private var renderer: PlateRenderer?
    private let channel: FlutterMethodChannel
    init(frame: CGRect, id: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
        metalView = MTKView(frame: frame, device: MTLCreateSystemDefaultDevice())
        channel = FlutterMethodChannel(name: "plate_studio/viewport/\(id)", binaryMessenger: messenger)
        super.init()
        metalView.isOpaque = true
        metalView.clearColor = MTLClearColor(red: 0.28, green: 0.29, blue: 0.31, alpha: 1)
        metalView.depthStencilPixelFormat = .depth32Float
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.preferredFramesPerSecond = 30
        metalView.isPaused = true
        metalView.enableSetNeedsDisplay = true
        metalView.accessibilityLabel = "3D-Druckplatte. Mit einem Finger drehen, mit zwei Fingern zoomen."
        do {
            renderer = try PlateRenderer(view: metalView)
            renderer?.update(args as? [String: Any] ?? [:], replaceMesh: true)
            metalView.delegate = renderer
        } catch { NSLog("Metal viewport: %@", error.localizedDescription) }
        metalView.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
        metalView.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        let reset = UITapGestureRecognizer(target: self, action: #selector(resetCamera))
        reset.numberOfTapsRequired = 2
        metalView.addGestureRecognizer(reset)
        let select = UITapGestureRecognizer(target:self,action:#selector(selectObject(_:)))
        select.require(toFail:reset);metalView.addGestureRecognizer(select)
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self else { result(nil); return }
            guard let renderer = self.renderer else {
                result(FlutterError(code: "metal_unavailable", message: "Die 3D-Ansicht konnte nicht initialisiert werden.", details: nil)); return
            }
            switch call.method {
            case "setMesh": renderer.update(call.arguments as? [String: Any] ?? [:], replaceMesh: true)
            case "setTransform": renderer.update(call.arguments as? [String: Any] ?? [:], replaceMesh: false)
            case "setSelection": renderer.selected = call.arguments as? String
            case "resetCamera": renderer.resetCamera()
            case "setCamera": renderer.setCamera(call.arguments as? String ?? "iso")
            default: result(FlutterMethodNotImplemented); return
            }
            self.metalView.setNeedsDisplay(); result(nil)
        }
    }
    func view() -> UIView { metalView }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        let delta = g.translation(in: metalView)
        renderer?.orbit(dx: Float(delta.x), dy: Float(delta.y))
        g.setTranslation(.zero, in: metalView); metalView.setNeedsDisplay()
    }
    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        renderer?.zoom(Float(g.scale)); g.scale = 1; metalView.setNeedsDisplay()
    }
    @objc private func selectObject(_ gesture: UITapGestureRecognizer) {
        if let id=renderer?.pick(gesture.location(in:metalView),size:metalView.bounds.size) { channel.invokeMethod("selected",arguments:id) }
    }
    @objc private func resetCamera() { renderer?.resetCamera(); metalView.setNeedsDisplay() }
    deinit { channel.setMethodCallHandler(nil) }
}

private struct MeshVertex { var position: SIMD4<Float>; var normal: SIMD4<Float> }
private struct SceneUniforms { var projectionView: simd_float4x4; var model: simd_float4x4; var color: SIMD4<Float> }
private enum RendererError: Error { case unavailable }

private final class PlateRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let depth: MTLDepthStencilState
    var meshBuffer: MTLBuffer?, bedBuffer: MTLBuffer?, gridBuffer: MTLBuffer?
    var meshCount = 0, gridCount = 0
    var ranges: [[String:Any]] = []
    var selected: String?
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
        struct V { float4 position; float4 normal; };
        struct U { float4x4 projectionView; float4x4 model; float4 color; };
        struct Out { float4 position [[position]]; float3 normal; float4 color; };
        vertex Out vertexMain(uint id [[vertex_id]], const device V* vertices [[buffer(0)]], constant U& u [[buffer(1)]]) {
            Out o; o.position = u.projectionView * u.model * vertices[id].position;
            o.normal = (u.model * vertices[id].normal).xyz; o.color = u.color; return o;
        }
        fragment float4 fragmentMain(Out in [[stage_in]], bool front [[front_facing]]) {
            float3 n = normalize(in.normal); if(!front) n = -n;
            float light = 0.40 + 0.60 * max(dot(n, normalize(float3(-0.4,0.9,0.5))), 0.0);
            return float4(in.color.rgb * light, in.color.a);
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
        scale = (args["scale"] as? NSNumber)?.floatValue ?? scale
        rotation = ((args["rotation"] as? NSNumber)?.floatValue ?? 0) * .pi / 180
        let newBed = (args["bed"] as? NSNumber)?.floatValue ?? bed
        let newDepth = (args["depth"] as? NSNumber)?.floatValue ?? newBed
        if newBed != bed || newDepth != bedDepth { bed = newBed; bedDepth = newDepth; rebuildBed() }
        ranges = args["objects"] as? [[String:Any]] ?? ranges
        selected = args["selected"] as? String
        guard replaceMesh else { return }
        meshBuffer = nil; meshCount = 0; modelHeight = 0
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
    private func rebuildBed() {
        let h = bed/2, d = bedDepth/2
        let a = SIMD3<Float>(-h,-0.05,-d), b = SIMD3<Float>(h,-0.05,-d), c = SIMD3<Float>(h,-0.05,d), last = SIMD3<Float>(-h,-0.05,d)
        bedBuffer = buffer([a,c,b,a,last,c].map { MeshVertex(position: SIMD4($0,1), normal: SIMD4(0,1,0,0)) })
        var grid = [MeshVertex]()
        func line(_ p: SIMD3<Float>, _ q: SIMD3<Float>) { for v in [p,q] { grid.append(MeshVertex(position: SIMD4(v,1), normal: SIMD4(0,1,0,0))) } }
        for i in stride(from: -h, through: h, by: 10) { line(SIMD3(i,0.05,-d),SIMD3(i,0.05,d)) }
        for i in stride(from: -d, through: d, by: 10) { line(SIMD3(-h,0.05,i),SIMD3(h,0.05,i)) }
        line(SIMD3(h,0.05,-d),SIMD3(h,0.05,d)); line(SIMD3(-h,0.05,d),SIMD3(h,0.05,d))
        gridCount = grid.count; gridBuffer = buffer(grid)
    }
    func pick(_ point: CGPoint, size: CGSize) -> String? {
        guard size.width>0 && size.height>0, let buffer=meshBuffer else { return nil }
        let inverse=simd_inverse(lastProjection)
        let x=Float(point.x/size.width)*2-1, y=1-Float(point.y/size.height)*2
        let near=inverse*SIMD4<Float>(x,y,0,1), far=inverse*SIMD4<Float>(x,y,1,1)
        let origin=SIMD3(near.x,near.y,near.z)/near.w
        let direction=simd_normalize(SIMD3(far.x,far.y,far.z)/far.w-origin)
        let vertices=buffer.contents().bindMemory(to:MeshVertex.self,capacity:meshCount)
        var closest=Float.infinity, hit:Int?
        for i in stride(from:0,to:meshCount,by:3) {
            func vertex(_ index:Int)->SIMD3<Float> { let p=vertices[index].position;return SIMD3(p.x,p.y+0.1,p.z) }
            let a=vertex(i),b=vertex(i+1),c=vertex(i+2),e1=b-a,e2=c-a
            let h=simd_cross(direction,e2),det=simd_dot(e1,h)
            if abs(det)<0.000001 { continue }
            let s=origin-a,u=simd_dot(s,h)/det
            if u<0 || u>1 {continue}
            let q=simd_cross(s,e1),v=simd_dot(direction,q)/det
            if v<0 || u+v>1 {continue}
            let t=simd_dot(e2,q)/det
            if t>0 && t<closest {closest=t;hit=i}
        }
        guard let hit else {return nil}
        return ranges.first { r in let start=r["start"] as? Int ?? 0;return hit>=start && hit<start+(r["count"] as? Int ?? 0) }?["id"] as? String
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if size.height > 0 { viewportAspect = Float(size.width/size.height); resetCamera() }
    }
    func draw(in view: MTKView) {
        guard view.drawableSize.height > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = queue.makeCommandBuffer(), let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        let target = SIMD3<Float>(0,min(modelHeight*scale/2,80),0)
        let eye = target + SIMD3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
        let projectionView = perspective(aspect: Float(view.drawableSize.width/view.drawableSize.height)) * lookAt(eye: eye, target: target)
        lastProjection = projectionView
        encoder.setRenderPipelineState(pipeline); encoder.setDepthStencilState(depth); encoder.setCullMode(.none)
        func draw(_ b: MTLBuffer?, count: Int, type: MTLPrimitiveType, model: simd_float4x4, color: SIMD4<Float>, start: Int = 0) {
            guard let b, count > 0 else { return }
            var u = SceneUniforms(projectionView: projectionView, model: model, color: color)
            encoder.setVertexBuffer(b, offset: 0, index: 0); encoder.setVertexBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: type, vertexStart: start, vertexCount: count)
        }
        draw(bedBuffer,count:6,type:.triangle,model:matrix_identity_float4x4,color:SIMD4(0.35,0.36,0.38,1))
        draw(gridBuffer,count:gridCount,type:.line,model:matrix_identity_float4x4,color:SIMD4(0.48,0.49,0.52,1))
        let c = cos(rotation)*scale, s = sin(rotation)*scale
        let model = simd_float4x4(columns:(SIMD4(c,0,-s,0), SIMD4(0,scale,0,0), SIMD4(s,0,c,0), SIMD4(0,0.1,0,1)))
        let colors: [SIMD4<Float>] = [SIMD4(0.25,0.75,0.42,1),SIMD4(0.25,0.55,0.95,1),SIMD4(0.95,0.55,0.2,1),SIMD4(0.8,0.3,0.7,1)]
        if ranges.isEmpty { draw(meshBuffer,count:meshCount,type:.triangle,model:model,color:colors[0]) }
        else { for range in ranges {
            let start=range["start"] as? Int ?? 0, count=range["count"] as? Int ?? 0
            guard start>=0 && count>0 && start+count<=meshCount else { continue }
            var color=colors[max(0,(range["filament"] as? Int ?? 1)-1)%colors.count]
            if range["id"] as? String == selected { color = simd_min(color*1.35,SIMD4<Float>(repeating:1));color.w=1 }
            draw(meshBuffer,count:count,type:.triangle,model:model,color:color,start:start)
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

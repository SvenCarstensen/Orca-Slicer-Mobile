import UIKit
import simd

enum GizmoTool: String { case none, move, rotate, scale }
let gizmoAxes: [SIMD3<Float>] = [SIMD3(1,0,0), SIMD3(0,0,-1), SIMD3(0,1,0)]

func gizmoTranslation(_ v: SIMD3<Float>) -> simd_float4x4 {
    var m = matrix_identity_float4x4; m.columns.3 = SIMD4(v,1); return m
}
func gizmoMatrix(_ m: simd_float3x3) -> simd_float4x4 {
    simd_float4x4(columns: (SIMD4(m.columns.0,0), SIMD4(m.columns.1,0), SIMD4(m.columns.2,0), SIMD4(0,0,0,1)))
}
struct GizmoTarget {
    let id: String
    let ids: Set<String>
    let revision: Int
    let pivot: SIMD3<Float>
    let orientation: simd_float3x3
    init(id: String, ids: Set<String>? = nil, revision: Int, pivot: SIMD3<Float>, orientation: simd_float3x3) {
        self.id = id; self.ids = ids ?? [id]; self.revision = revision
        self.pivot = pivot; self.orientation = orientation
    }
}
struct GizmoProjection {
    let matrix: simd_float4x4
    let size: CGSize
    func project(_ p: SIMD3<Float>) -> CGPoint? {
        let c = matrix * SIMD4(p,1)
        guard c.w > 0 else { return nil }
        let v = SIMD3(c.x,c.y,c.z)/c.w
        guard v.x.isFinite, v.y.isFinite, v.z.isFinite, v.z >= 0, v.z <= 1 else { return nil }
        return CGPoint(x: CGFloat((v.x+1)/2)*size.width, y: CGFloat((1-v.y)/2)*size.height)
    }
    func unproject(_ p: CGPoint, depth: Float) -> SIMD3<Float> {
        let c = simd_inverse(matrix) * SIMD4(Float(p.x/size.width)*2-1, 1-Float(p.y/size.height)*2, depth, 1)
        return SIMD3(c.x,c.y,c.z)/c.w
    }
    func angle(_ p: CGPoint, pivot: SIMD3<Float>, axis: Int) -> Float? {
        let o = unproject(p,depth:0), d = simd_normalize(unproject(p,depth:1)-o)
        let normal = gizmoAxes[axis], denominator = simd_dot(d,normal)
        // Edge-on rings use their projected tangent instead of an unstable ray.
        guard abs(denominator) > 0.15 else { return nil }
        let t = simd_dot(pivot-o,normal)/denominator, v = o+d*t-pivot
        guard t > 0, simd_length_squared(v) > 0.000001 else { return nil }
        return atan2(simd_dot(v,gizmoAxes[(axis+2)%3]),simd_dot(v,gizmoAxes[(axis+1)%3]))
    }
}
struct GizmoHandle {
    let axis: Int // -1 is the uniform scale handle
    let points: [CGPoint]
    let tip: CGPoint
    let worldLength: Float
    let fallback: Bool
}
struct GizmoLayout {
    let target: GizmoTarget
    let projection: GizmoProjection
    let tool: GizmoTool
    let origin: CGPoint
    let handles: [GizmoHandle]
    let activeAxis: Int?
    let readout: String?

    func hit(_ p: CGPoint) -> GizmoHandle? {
        // Endpoint squares/arrows have 44 pt hit areas, independent of zoom.
        if let tip = handles.filter({ hypot($0.tip.x-p.x,$0.tip.y-p.y) <= 22 })
            .min(by: { hypot($0.tip.x-p.x,$0.tip.y-p.y) < hypot($1.tip.x-p.x,$1.tip.y-p.y) }) { return tip }
        var best: (GizmoHandle,CGFloat)?
        for handle in handles where handle.axis >= 0 {
            let points = handle.points
            for i in 1..<points.count {
                // Leave the central part of axis lines free for object gestures.
                let a = tool == .rotate ? points[i-1] : CGPoint(x: origin.x+(handle.tip.x-origin.x)*0.45, y: origin.y+(handle.tip.y-origin.y)*0.45)
                let b = points[i], dx = b.x-a.x, dy = b.y-a.y, length = dx*dx+dy*dy
                guard length > 0.001 else { continue }
                let t = max(0,min(1,((p.x-a.x)*dx+(p.y-a.y)*dy)/length))
                let distance = hypot(p.x-a.x-t*dx,p.y-a.y-t*dy)
                if distance <= 22 && (best == nil || distance < best!.1) { best = (handle,distance) }
            }
        }
        return best?.0
    }
}

struct GizmoDrag {
    let token = UUID()
    let target: GizmoTarget
    let tool: GizmoTool
    let handle: GizmoHandle
    let projection: GizmoProjection
    let start: CGPoint
    let screenAxis: SIMD2<Float>
    let pixelsPerUnit: Float
    let tangent: SIMD2<Float>
    var lastAngle: Float?
    var amount: Float = 0
    var committed = false

    var delta: [Double] {
        var values = [Double](repeating: tool == .scale ? 1 : 0, count: 3)
        if handle.axis == -1 { return [Double](repeating: Double(exp(amount)),count:3) }
        values[handle.axis] = Double(tool == .scale ? exp(amount) : tool == .rotate ? amount*180 / .pi : amount)
        return values
    }
    var preview: simd_float4x4 {
        if tool == .move { return gizmoTranslation(gizmoAxes[handle.axis]*amount) }
        let change: simd_float3x3
        if tool == .rotate {
            change = simd_float3x3(simd_quatf(angle:amount,axis:gizmoAxes[handle.axis]))
        } else {
            let v = delta.map(Float.init)
            // A single object's local axes; groups use the identity basis and
            // scale all selected geometry around their shared world pivot.
            let local = simd_float3x3(diagonal:SIMD3(v[0],v[2],v[1]))
            change = target.orientation * local * target.orientation.transpose
        }
        return gizmoTranslation(target.pivot) * gizmoMatrix(change) * gizmoTranslation(-target.pivot)
    }
    var readout: String {
        let axis = handle.axis < 0 ? "XYZ" : ["X","Y","Z"][handle.axis]
        switch tool {
        case .move: return String(format:"%@  %+.2f mm",axis,amount)
        case .rotate: return String(format:"%@  %+.1f°",axis,amount*180 / .pi)
        case .scale: return String(format:"%@  %.1f %%",axis,exp(amount)*100)
        default: return ""
        }
    }
}

/// Projection, hit testing and a GPU-only drag preview. Flutter receives one
/// revision-checked delta at release, never a stream of large mesh buffers.
final class TransformGizmo {
    var tool = GizmoTool.none { didSet { if oldValue != tool { cancel() } } }
    var enabled = true { didSet { if !enabled { cancel() } } }
    var drag: GizmoDrag?
    func cancel() { drag = nil }

    func layout(target: GizmoTarget?, projection: GizmoProjection) -> GizmoLayout? {
        guard enabled, tool != .none, let target,
              projection.size.width > 0, projection.size.height > 0 else { return nil }
        var pivot = target.pivot
        if let drag, drag.target.ids == target.ids {
            let p = drag.preview * SIMD4(pivot,1); pivot = SIMD3(p.x,p.y,p.z)
        }
        guard let origin = projection.project(pivot), origin.x >= 0, origin.y >= 0,
              origin.x <= projection.size.width, origin.y <= projection.size.height else { return nil }
        let clip = projection.matrix * SIMD4(pivot,1)
        let onePoint = projection.unproject(CGPoint(x:origin.x+1,y:origin.y),depth:clip.z/clip.w)
        let unit = simd_length(onePoint-pivot)
        guard unit.isFinite, unit > 0.00001 else { return nil }
        let length = unit * (tool == .rotate ? 88 : 96)
        var handles = [GizmoHandle]()
        for axis in 0..<3 {
            if tool == .rotate {
                let u = gizmoAxes[(axis+1)%3], v = gizmoAxes[(axis+2)%3]
                let points = (0...96).compactMap { i -> CGPoint? in
                    let a = Float(i)*2 * .pi/96
                    return projection.project(pivot+(u*cos(a)+v*sin(a))*length)
                }
                guard points.count == 97 else { continue }
                handles.append(GizmoHandle(axis:axis,points:points,tip:points[[12,44,76][axis]],worldLength:length,fallback:false))
            } else {
                let direction = tool == .scale ? target.orientation * gizmoAxes[axis] : gizmoAxes[axis]
                guard var tip = projection.project(pivot+direction*length) else { continue }
                let fallback = hypot(tip.x-origin.x,tip.y-origin.y) < 30
                if fallback {
                    // An axis aimed at the camera still has a usable handle.
                    let offsets = [CGPoint(x:96,y:0),CGPoint(x:-80,y:55),CGPoint(x:0,y:-96),CGPoint(x:80,y:55),CGPoint(x:-80,y:-55),CGPoint(x:0,y:96)]
                    let otherTips = handles.map { $0.tip } + (0..<3).filter { $0 != axis }.compactMap { other -> CGPoint? in
                        let v = tool == .scale ? target.orientation * gizmoAxes[other] : gizmoAxes[other]
                        guard let point = projection.project(pivot+v*length), hypot(point.x-origin.x,point.y-origin.y) >= 30 else { return nil }
                        return point
                    }
                    func clearance(_ offset: CGPoint) -> CGFloat {
                        otherTips.map { hypot(origin.x+offset.x-$0.x,origin.y+offset.y-$0.y) }.min() ?? 96
                    }
                    let offset = offsets.max { clearance($0) < clearance($1) }!
                    tip = CGPoint(x:origin.x+offset.x,y:origin.y+offset.y)
                }
                handles.append(GizmoHandle(axis:axis,points:[origin,tip],tip:tip,worldLength:length,fallback:fallback))
            }
        }
        if tool == .scale { handles.append(GizmoHandle(axis:-1,points:[],tip:origin,worldLength:length,fallback:false)) }
        return GizmoLayout(target:target,projection:projection,tool:tool,origin:origin,handles:handles,
                           activeAxis:drag?.handle.axis,readout:drag?.readout)
    }
    @discardableResult
    func begin(_ p: CGPoint, layout: GizmoLayout) -> Bool {
        guard enabled, drag == nil, let handle = layout.hit(p) else { return false }
        let difference = SIMD2(Float(handle.tip.x-layout.origin.x),Float(handle.tip.y-layout.origin.y))
        let pixels = max(1,simd_length(difference))
        var tangent = SIMD2<Float>(1,0)
        if layout.tool == .rotate {
            let points = handle.points
            let index = (0..<points.count-1).min { a,b in
                hypot(points[a].x-p.x,points[a].y-p.y) < hypot(points[b].x-p.x,points[b].y-p.y)
            } ?? 0
            let a = points[index], b = points[index+1]
            let d = SIMD2(Float(b.x-a.x),Float(b.y-a.y))
            if simd_length(d) > 0.001 { tangent = simd_normalize(d) }
        }
        drag = GizmoDrag(target:layout.target,tool:layout.tool,handle:handle,projection:layout.projection,start:p,
                         screenAxis:difference/pixels,pixelsPerUnit:pixels/handle.worldLength,tangent:tangent,
                         lastAngle:layout.tool == .rotate ? layout.projection.angle(p,pivot:layout.target.pivot,axis:handle.axis) : nil)
        return true
    }
    func update(_ p: CGPoint) {
        guard var d = drag, !d.committed else { return }
        let offset = SIMD2(Float(p.x-d.start.x),Float(p.y-d.start.y))
        switch d.tool {
        case .move: d.amount = min(100000,max(-100000,simd_dot(offset,d.screenAxis)/d.pixelsPerUnit))
        case .scale:
            let distance = d.handle.axis < 0 ? (offset.x-offset.y)/sqrt(2) : simd_dot(offset,d.screenAxis)
            d.amount = min(log(100),max(log(0.01),distance/100))
        case .rotate:
            if let last = d.lastAngle, let angle = d.projection.angle(p,pivot:d.target.pivot,axis:d.handle.axis) {
                var change = angle-last
                if change > .pi { change -= 2 * .pi }; if change < -.pi { change += 2 * .pi }
                d.amount = min(20 * .pi,max(-20 * .pi,d.amount+change)); d.lastAngle = angle
            } else if d.lastAngle == nil {
                d.amount = min(20 * .pi,max(-20 * .pi,simd_dot(offset,d.tangent)/88))
            }
        case .none: break
        }
        if d.amount.isFinite { drag = d }
    }
    func finish() -> GizmoDrag? {
        guard var d = drag, !d.committed else { return nil }
        if abs(d.amount) < 0.000001 { cancel(); return nil }
        d.committed = true; drag = d; return d
    }
}

/// Screen-space strokes stay legible and touchable at every camera distance.
/// The overlay never consumes touches; native recognizers arbitrate with orbit.
final class TransformGizmoView: UIView {
    var connectors: ConnectorDrawing? { didSet { setNeedsDisplay() } }
    var plane: [CGPoint] = [] { didSet { setNeedsDisplay() } }
    var drawing: GizmoLayout? { didSet { setNeedsDisplay() } }
    override init(frame: CGRect) {
        super.init(frame:frame); isOpaque = false; isUserInteractionEnabled = false
        backgroundColor = .clear; contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if plane.count == 4 {
            let path = UIBezierPath(); path.move(to:plane[0]); for p in plane.dropFirst() { path.addLine(to:p) }; path.close()
            UIColor.systemYellow.withAlphaComponent(0.14).setFill(); path.fill()
            UIColor.systemYellow.withAlphaComponent(0.9).setStroke(); path.lineWidth = 2; path.stroke()
        }
        connectors?.draw()
        guard let d = drawing else { return }
        let colors: [UIColor] = [.systemRed,.systemGreen,.systemBlue]
        for h in d.handles {
            let active = d.activeAxis == h.axis, color = active ? UIColor.systemYellow : h.axis < 0 ? .white : colors[h.axis]
            let path = UIBezierPath()
            if let start = h.points.first {
                path.move(to:start); for p in h.points.dropFirst() { path.addLine(to:p) }
                ctx.saveGState()
                if h.fallback { ctx.setLineDash(phase:0,lengths:[5,4]) }
                UIColor.black.withAlphaComponent(0.7).setStroke(); path.lineWidth = active ? 7 : 6; path.stroke()
                color.setStroke(); path.lineWidth = active ? 4 : 3; path.stroke(); ctx.restoreGState()
            }
            let marker: UIBezierPath
            if d.tool == .move {
                let a = atan2(h.tip.y-d.origin.y,h.tip.x-d.origin.x), v = CGFloat(13), side = CGFloat(8)
                marker = UIBezierPath(); marker.move(to:CGPoint(x:h.tip.x+cos(a)*v,y:h.tip.y+sin(a)*v))
                marker.addLine(to:CGPoint(x:h.tip.x-cos(a)*v-sin(a)*side,y:h.tip.y-sin(a)*v+cos(a)*side))
                marker.addLine(to:CGPoint(x:h.tip.x-cos(a)*v+sin(a)*side,y:h.tip.y-sin(a)*v-cos(a)*side)); marker.close()
            } else if d.tool == .rotate { marker = UIBezierPath(ovalIn:CGRect(x:h.tip.x-8,y:h.tip.y-8,width:16,height:16)) }
            else { marker = UIBezierPath(roundedRect:CGRect(x:h.tip.x-9,y:h.tip.y-9,width:18,height:18),cornerRadius:2) }
            color.setFill(); marker.fill(); UIColor.black.withAlphaComponent(0.8).setStroke(); marker.lineWidth = 1.5; marker.stroke()
            let text = h.axis < 0 ? "XYZ" : ["X","Y","Z"][h.axis]
            let attrs: [NSAttributedString.Key:Any] = [.font:UIFont.boldSystemFont(ofSize:14),.foregroundColor:color,
                .strokeColor:UIColor.black,.strokeWidth:-3]
            (text as NSString).draw(at:CGPoint(x:h.tip.x+12,y:h.tip.y-22),withAttributes:attrs)
        }
        if let text = d.readout {
            let attrs: [NSAttributedString.Key:Any] = [.font:UIFont.monospacedDigitSystemFont(ofSize:15,weight:.semibold),.foregroundColor:UIColor.white]
            let size = (text as NSString).size(withAttributes:attrs)
            let box = CGRect(x:max(4,min(bounds.width-size.width-20,d.origin.x-size.width/2-8)),
                             y:max(4,min(bounds.height-36,d.origin.y-128)),width:size.width+16,height:32)
            UIColor.black.withAlphaComponent(0.85).setFill(); UIBezierPath(roundedRect:box,cornerRadius:6).fill()
            (text as NSString).draw(at:CGPoint(x:box.minX+8,y:box.minY+7),withAttributes:attrs)
        }
    }
}

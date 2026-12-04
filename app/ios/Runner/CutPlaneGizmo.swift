import UIKit
import simd

struct CutPlaneState {
    let id: String
    let revision: Int
    let version: Int
    var origin: SIMD3<Float>
    var normal: SIMD3<Float>
    let radius: Float
}
struct CutPlaneDrawing {
    let points: [CGPoint]
    let grips: GizmoLayout?
    var connectors: ConnectorDrawing? = nil
    func hit(_ p: CGPoint) -> Bool { grips?.hit(p) != nil || connectors?.hit(p) != nil }
}

/// Owns only a temporary plane, never an object transform or mesh buffer.
/// Uses the same 44-point grip targets and camera-parallel fallbacks as models.
final class CutPlaneGizmo {
    var state: CutPlaneState?
    let grips = TransformGizmo()
    let connectors = CutConnectorGizmo()
    func configure(_ args: Any?) {
        cancel()
        connectors.configure(args as? [String:Any] ?? [:])
        guard let a = args as? [String:Any], let id = a["id"] as? String,
              let revision = a["revision"] as? Int, let version = a["version"] as? Int,
              let p = a["origin"] as? [NSNumber], p.count == 3,
              let n = a["normal"] as? [NSNumber], n.count == 3,
              let radius = a["radius"] as? NSNumber,
              (p+n+[radius]).allSatisfy({ $0.floatValue.isFinite && abs($0.floatValue) <= 100000 }) else {
            state = nil; return
        }
        let normal = SIMD3(n[0].floatValue,n[2].floatValue,-n[1].floatValue)
        guard simd_length(normal) > 0.000001, radius.floatValue > 0 else { state = nil; return }
        state = CutPlaneState(id:id,revision:revision,version:version,
            origin:SIMD3(p[0].floatValue,p[2].floatValue+0.1,-p[1].floatValue),
            normal:simd_normalize(normal),radius:radius.floatValue)
        grips.enabled = a["enabled"] as? Bool ?? false
        grips.tool = a["tool"] as? String == "rotate" ? .rotate : .move
    }
    func cancel() { grips.cancel(); connectors.cancel() }
    var preview: CutPlaneState? {
        guard var plane = state else { return nil }
        if let drag = grips.drag {
            let p = drag.preview * SIMD4(plane.origin,1)
            let n = drag.preview * SIMD4(plane.normal,0)
            plane.origin = SIMD3(p.x,p.y,p.z)
            plane.normal = simd_normalize(SIMD3(n.x,n.y,n.z))
        }
        return plane
    }
    func layout(projection: GizmoProjection) -> CutPlaneDrawing? {
        guard let plane = state, let shown = preview else { return nil }
        let target = GizmoTarget(id:plane.id,revision:plane.revision,
            pivot:plane.origin,orientation:matrix_identity_float3x3)
        var layout = connectors.interactive ? nil : grips.layout(target:target,projection:projection)
        if let d = layout, d.tool == .rotate {
            // X and Y already provide both degrees of freedom of a plane normal.
            layout = GizmoLayout(target:d.target,projection:d.projection,tool:d.tool,
                origin:d.origin,handles:d.handles.filter { $0.axis != 2 },
                activeAxis:d.activeAxis,readout:d.readout)
        }
        let (axisU,axisV) = cutBasis(shown.normal)
        let u = axisU*shown.radius, v = axisV*shown.radius
        let points = [shown.origin-u-v,shown.origin+u-v,shown.origin+u+v,shown.origin-u+v].compactMap(projection.project)
        return CutPlaneDrawing(points:points.count == 4 ? points : [],grips:layout,connectors:connectors.layout(plane:shown,projection:projection))
    }
    func message() -> [String:Any]? {
        guard let plane = preview else { return nil }
        return ["id":plane.id,"revision":plane.revision,"version":plane.version,
                "origin":[Double(plane.origin.x),Double(-plane.origin.z),Double(plane.origin.y-0.1)],
                "normal":[Double(plane.normal.x),Double(-plane.normal.z),Double(plane.normal.y)]]
    }
}

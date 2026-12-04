import UIKit
import simd

// Canonical cut-local UV frame, shared with CutPlaneDraft.axisU/axisV.
// The slicer receives this same X axis explicitly, including for downward normals.
func cutBasis(_ renderNormal: SIMD3<Float>) -> (SIMD3<Float>, SIMD3<Float>) {
    let n=SIMD3(renderNormal.x,-renderNormal.z,renderNormal.y)
    let u: SIMD3<Float>
    if n.z > -0.999999 { u=simd_normalize(SIMD3(1-n.x*n.x/(1+n.z),-n.x*n.y/(1+n.z),-n.x)) }
    else { u=simd_normalize(SIMD3(1-n.x*n.x,-n.x*n.y,-n.x*n.z)) }
    let v=simd_cross(n,u)
    return (SIMD3(u.x,u.z,-u.y),SIMD3(v.x,v.z,-v.y))
}
struct ConnectorHandle {
    enum Kind { case center, u, v, rotation }
    let kind: Kind
    let index: Int
    let point: CGPoint
    let anchor: CGPoint
    let worldLength: Float
    let fallback: Bool
}
struct ConnectorOutline { let index: Int; let points: [CGPoint]; let closed: Bool }
struct ConnectorDrawing {
    let projection: GizmoProjection
    let plane: CutPlaneState
    let handles: [ConnectorHandle]
    let outlines: [ConnectorOutline]
    let positions: [SIMD2<Float>]
    let selected: Int
    let interactive: Bool
    let readout: String?
    func hit(_ p: CGPoint) -> ConnectorHandle? {
        guard interactive else { return nil }
        return handles.filter { hypot($0.point.x-p.x,$0.point.y-p.y) <= 22 }
            .min { a,b in
                let da=hypot(a.point.x-p.x,a.point.y-p.y), db=hypot(b.point.x-p.x,b.point.y-p.y)
                return abs(da-db)<0.1 ? a.index == selected && b.index != selected : da<db
            }
    }
    func planePoint(_ p: CGPoint) -> SIMD2<Float>? {
        let origin=projection.unproject(p,depth:0), direction=simd_normalize(projection.unproject(p,depth:1)-origin)
        let denominator=simd_dot(direction,plane.normal)
        guard abs(denominator)>0.1 else { return nil }
        let t=simd_dot(plane.origin-origin,plane.normal)/denominator
        guard t>0 && t.isFinite else { return nil }
        let point=origin+direction*t-plane.origin, (u,v)=cutBasis(plane.normal)
        return SIMD2(simd_dot(point,u),simd_dot(point,v))
    }
    func draw() {
        for outline in outlines where outline.points.count>1 {
            let path=UIBezierPath();path.move(to:outline.points[0]);for p in outline.points.dropFirst(){path.addLine(to:p)}
            if outline.closed {path.close()}
            UIColor.black.withAlphaComponent(0.65).setStroke();path.lineWidth=5;path.stroke()
            (outline.index == selected ? UIColor.systemCyan : UIColor.white).setStroke();path.lineWidth=2;path.stroke()
        }
        for h in handles {
            let color:UIColor = h.kind == .rotation ? .systemOrange : h.kind == .u ? .systemRed : h.kind == .v ? .systemGreen : h.index == selected ? .systemCyan : .white
            if h.kind != .center {
                let path=UIBezierPath();path.move(to:h.anchor);path.addLine(to:h.point)
                if h.fallback {path.setLineDash([5,4],count:2,phase:0)}
                UIColor.black.withAlphaComponent(0.65).setStroke();path.lineWidth=5;path.stroke()
                color.setStroke();path.lineWidth=2;path.stroke()
            }
            let r:CGFloat = h.kind == .center ? 10 : 9
            let marker=UIBezierPath(ovalIn:CGRect(x:h.point.x-r,y:h.point.y-r,width:2*r,height:2*r))
            color.setFill();marker.fill();UIColor.black.setStroke();marker.lineWidth=2;marker.stroke()
            let text=h.kind == .center ? "\(h.index+1)" : h.kind == .u ? "U" : h.kind == .v ? "V" : "↻"
            let attrs:[NSAttributedString.Key:Any]=[.font:UIFont.boldSystemFont(ofSize:14),.foregroundColor:UIColor.white,.strokeColor:UIColor.black,.strokeWidth:-3]
            (text as NSString).draw(at:CGPoint(x:h.point.x+12,y:h.point.y-20),withAttributes:attrs)
        }
        if let text=readout,let center=handles.first(where:{$0.kind == .center && $0.index == selected}) {
            let attrs:[NSAttributedString.Key:Any]=[.font:UIFont.monospacedDigitSystemFont(ofSize:14,weight:.semibold),.foregroundColor:UIColor.white]
            let size=(text as NSString).size(withAttributes:attrs)
            let x=max(4,min(projection.size.width-size.width-20,center.point.x-size.width/2-8)),y=max(4,min(projection.size.height-36,center.point.y-150))
            UIColor.black.withAlphaComponent(0.85).setFill();UIBezierPath(roundedRect:CGRect(x:x,y:y,width:size.width+16,height:32),cornerRadius:5).fill()
            (text as NSString).draw(at:CGPoint(x:x+8,y:y+7),withAttributes:attrs)
        }
    }
}
struct ConnectorDrag {
    let token=UUID()
    let drawing: ConnectorDrawing
    let handle: ConnectorHandle
    let start: CGPoint
    let original: SIMD2<Float>
    let startPlanePoint: SIMD2<Float>?
    let initialDirection: Float
    var position: SIMD2<Float>
    var direction: Float
    var lastAngle: Float?
    var committed=false
}
final class CutConnectorGizmo {
    var kind="none", enabled=false, interactive=false
    var selected=0, positions=[SIMD2<Float>]()
    var diameter:Float=4, depth:Float=4, clearance:Float=0.2
    var width:Float=4, flank:Float=60, direction:Float=0
    var drag: ConnectorDrag?
    func cancel(){drag=nil}
    func configure(_ args:[String:Any]) {
        cancel()
        let options=args["connectors"] as? [String:Any] ?? [:]
        kind=options["connectorType"] as? String ?? "none"
        enabled=args["enabled"] as? Bool ?? false
        interactive=args["tool"] as? String == "connector"
        func number(_ key:String,_ fallback:Float)->Float {
            let v=(options[key] as? NSNumber)?.floatValue ?? fallback
            return v.isFinite ? v : fallback
        }
        diameter=max(1,min(30,number("connectorDiameter",4)));clearance=max(0,min(1,number("connectorClearance",0.2)))
        depth=max(1,min(30,number(kind == "dowel" ? "connectorDepth" : "dovetailDepth",4)))
        width=max(2,min(100,number("dovetailWidth",4)));flank=max(30,min(80,number("dovetailAngle",60)))
        direction=number("dovetailDirection",0)
        if kind == "dovetail" {positions=[SIMD2(number("dovetailX",0),number("dovetailY",0))]}
        else if kind == "dowel" {
            let rows=options["connectorPositions"] as? [[NSNumber]] ?? [[0,0]]
            positions=rows.prefix(16).compactMap { p in
                guard p.count==2,p.allSatisfy({$0.floatValue.isFinite}) else {return nil}
                return SIMD2(p[0].floatValue,p[1].floatValue)
            }
        } else {positions=[]}
        selected=max(0,min(positions.count-1,args["selectedConnector"] as? Int ?? 0))
    }
    func layout(plane:CutPlaneState, projection:GizmoProjection)->ConnectorDrawing? {
        guard kind != "none", !positions.isEmpty else {return nil}
        let (u,v)=cutBasis(plane.normal)
        var shown=positions
        if let drag {shown[drag.handle.index]=drag.position}
        let index=drag?.handle.index ?? selected, angle=(drag?.direction ?? direction) * .pi/180
        let across=u*cos(angle)+v*sin(angle), along = -u*sin(angle)+v*cos(angle)
        var outlines=[ConnectorOutline](),handles=[ConnectorHandle]()
        func outline(_ points:[SIMD3<Float>],_ i:Int,_ closed:Bool=true) {
            let projected=points.compactMap(projection.project)
            if projected.count == points.count {outlines.append(ConnectorOutline(index:i,points:projected,closed:closed))}
        }
        for (i,p) in shown.enumerated() {
            let center=plane.origin+u*p.x+v*p.y
            if kind == "dowel" {
                for height in [-depth,Float(0),depth] {
                    outline((0..<48).map { j in
                        let a=Float(j)*2 * .pi/48
                        return center+(u*cos(a)+v*sin(a))*(diameter+clearance)/2+plane.normal*height
                    },i)
                }
                for axis in [u,-u,v,-v] {outline([center+axis*(diameter+clearance)/2-plane.normal*depth,center+axis*(diameter+clearance)/2+plane.normal*depth],i,false)}
            } else {
                // Full-length guide with its actual narrow/wide cross sections.
                let top=width/2, bottom=top+depth/tan(flank * .pi/180)
                let length=plane.radius*1.5
                for sign in [Float(-1),Float(1)] {
                    outline([center-across*top+along*length*sign+plane.normal*depth/2,
                             center+across*top+along*length*sign+plane.normal*depth/2,
                             center+across*bottom+along*length*sign-plane.normal*depth/2,
                             center-across*bottom+along*length*sign-plane.normal*depth/2],i)
                }
                for sign in [Float(-1),Float(1)] {
                    outline([center+across*top*sign-along*length+plane.normal*depth/2,center+across*top*sign+along*length+plane.normal*depth/2],i,false)
                    outline([center+across*bottom*sign-along*length-plane.normal*depth/2,center+across*bottom*sign+along*length-plane.normal*depth/2],i,false)
                }
            }
            guard let point=projection.project(center) else {continue}
            handles.append(ConnectorHandle(kind:.center,index:i,point:point,anchor:point,worldLength:0,fallback:false))
            guard i==index,interactive,enabled else {continue}
            let clip=projection.matrix*SIMD4(center,1)
            let unit=simd_length(projection.unproject(CGPoint(x:point.x+1,y:point.y),depth:clip.z/clip.w)-center)
            guard unit.isFinite,unit>0.00001 else {continue}
            for (j,axis) in [u,v].enumerated() {
                let length=unit*96
                guard var tip=projection.project(center+axis*length) else {continue}
                let fallback=hypot(tip.x-point.x,tip.y-point.y)<35
                if fallback {
                    let offsets=[CGPoint(x:96,y:0),CGPoint(x:0,y:-96),CGPoint(x:-96,y:0),CGPoint(x:0,y:96)]
                    let other=projection.project(center+(j==0 ? v:u)*length)
                    tip=offsets.map {CGPoint(x:point.x+$0.x,y:point.y+$0.y)}.max { a,b in
                        func distance(_ p:CGPoint)->CGFloat {
                            (handles.filter{$0.kind != .center}.map{$0.point} + (other.map{[$0]} ?? [])).map{hypot(p.x-$0.x,p.y-$0.y)}.min() ?? 96
                        }
                        return distance(a)<distance(b)
                    }!
                }
                handles.append(ConnectorHandle(kind:j==0 ? .u:.v,index:i,point:tip,anchor:point,worldLength:length,fallback:fallback))
            }
            if kind == "dovetail",var tip=projection.project(center+across*unit*140) {
                let fallback=hypot(tip.x-point.x,tip.y-point.y)<50
                if fallback {tip=CGPoint(x:point.x-100,y:point.y-100)}
                handles.append(ConnectorHandle(kind:.rotation,index:i,point:tip,anchor:point,worldLength:unit*140,fallback:fallback))
            }
        }
        let readout=drag.map {d in String(format:"%@  U %.2f · V %.2f mm%@",kind == "dowel" ? "Stift \(d.handle.index+1)":"Schwalbenschwanz",d.position.x,d.position.y,kind == "dovetail" ? String(format:" · %.1f°",d.direction):"")}
        return ConnectorDrawing(projection:projection,plane:plane,handles:handles,outlines:outlines,positions:shown,selected:index,interactive:enabled && interactive,readout:readout)
    }
    func begin(_ p:CGPoint,drawing:ConnectorDrawing)->Bool {
        guard drag==nil,enabled,interactive,let h=drawing.hit(p) else {return false}
        let uv=drawing.planePoint(p),position=positions[h.index]
        let angle=uv.map {atan2($0.y-position.y,$0.x-position.x)}
        drag=ConnectorDrag(drawing:drawing,handle:h,start:p,original:position,startPlanePoint:uv,
                           initialDirection:direction,position:position,direction:direction,lastAngle:angle)
        return true
    }
    func update(_ p:CGPoint) {
        guard var d=drag,!d.committed else {return}
        let offset=SIMD2(Float(p.x-d.start.x),Float(p.y-d.start.y))
        let vector=SIMD2(Float(d.handle.point.x-d.handle.anchor.x),Float(d.handle.point.y-d.handle.anchor.y))
        let pixels=max(1,simd_length(vector)),axis=vector/pixels
        switch d.handle.kind {
        case .center:
            if let start=d.startPlanePoint,let uv=d.drawing.planePoint(p) {d.position=d.original+uv-start}
            else if d.startPlanePoint == nil {
                // At an edge-on plane only its visible axis can be dragged freely;
                // the separate U/V handles expose the hidden degree of freedom.
                let (u,v)=cutBasis(d.drawing.plane.normal)
                let center=d.drawing.plane.origin+u*d.original.x+v*d.original.y
                if let origin=d.drawing.projection.project(center) {
                    let axes=[u,v].map {a -> SIMD2<Float> in
                        guard let point=d.drawing.projection.project(center+a) else {return .zero}
                        return SIMD2(Float(point.x-origin.x),Float(point.y-origin.y))
                    }
                    let j=simd_length_squared(axes[0])>=simd_length_squared(axes[1]) ? 0:1
                    if simd_length_squared(axes[j])>0.0001 {d.position[j]=d.original[j]+simd_dot(offset,axes[j])/simd_length_squared(axes[j])}
                }
            }
        case .u,.v:
            let j=d.handle.kind == .u ? 0:1
            d.position[j]=d.original[j]+simd_dot(offset,axis)*d.handle.worldLength/pixels
        case .rotation:
            if let last=d.lastAngle,let uv=d.drawing.planePoint(p) {
                let angle=atan2(uv.y-d.original.y,uv.x-d.original.x)
                var delta=angle-last
                if delta > .pi {delta-=2 * .pi};if delta < -.pi {delta+=2 * .pi}
                d.direction+=delta*180 / .pi;d.lastAngle=angle
            } else if d.lastAngle==nil {d.direction=d.initialDirection+simd_dot(offset,SIMD2(-axis.y,axis.x))/100*180 / .pi}
        }
        d.position=simd_clamp(d.position,SIMD2(repeating:-10000),SIMD2(repeating:10000))
        d.direction=(d.direction+180).truncatingRemainder(dividingBy:360);if d.direction<0 {d.direction+=360};d.direction-=180
        if d.position.x.isFinite && d.position.y.isFinite && d.direction.isFinite {drag=d}
    }
    func finish()->(UUID,[String:Any])? {
        guard var d=drag,!d.committed else {return nil}
        d.committed=true;drag=d
        return (d.token,["id":d.drawing.plane.id,"revision":d.drawing.plane.revision,"version":d.drawing.plane.version,
                         "kind":kind,"index":d.handle.index,"position":[Double(d.position.x),Double(d.position.y)],"direction":Double(d.direction)])
    }
}

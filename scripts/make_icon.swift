#!/usr/bin/env swift
import AppKit

// Original geometric icon; no upstream logo or image assets.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let output = root.appendingPathComponent("app/ios/Runner/Assets.xcassets/AppIcon.appiconset")
let contents = try JSONSerialization.jsonObject(with: Data(contentsOf: output.appendingPathComponent("Contents.json"))) as! [String: Any]
let images = contents["images"] as! [[String: String]]
for spec in images {
    let size = Int(Double(spec["size"]!.components(separatedBy: "x")[0])! * Double(spec["scale"]!.dropLast())!)
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size*4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size)/1024, y: CGFloat(size)/1024)
    ctx.setFillColor(NSColor(red: 0.025, green: 0.10, blue: 0.12, alpha: 1).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    for (index, y) in [300.0, 430.0, 560.0].enumerated() {
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 512, y: y+185))
        ctx.addLine(to: CGPoint(x: 820, y: y+40))
        ctx.addLine(to: CGPoint(x: 512, y: y-105))
        ctx.addLine(to: CGPoint(x: 204, y: y+40))
        ctx.closePath()
        ctx.setFillColor(NSColor(red: 0.03+Double(index)*0.20, green: 0.47+Double(index)*0.17, blue: 0.43+Double(index)*0.20, alpha: 1).cgColor)
        ctx.fillPath()
    }
    let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(spec["filename"]!))
}
print("Generated original layered-plate app icon")

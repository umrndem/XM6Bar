#!/usr/bin/env swift
import AppKit

guard CommandLine.arguments.count == 2, CommandLine.arguments[1].hasSuffix(".iconset") else {
    fputs("Usage: swift make_icon.swift AppIcon.iconset\n", stderr)
    exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ n: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat((n >> 16) & 255)/255,
        CGFloat((n >> 8) & 255)/255, CGFloat(n & 255)/255, a])!
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x:x, y:y) }
func canvas(_ px: Int) -> CGContext {
    CGContext(data:nil, width:px, height:px, bitsPerComponent:8, bytesPerRow:0,
              space:space, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
}
let ctx = canvas(2048)
ctx.translateBy(x:0, y:2048)
ctx.scaleBy(x:2, y:-2)
func fill(_ path: CGPath, _ c: CGColor) {
    ctx.addPath(path); ctx.setFillColor(c); ctx.fillPath()
}
func gradient(_ path: CGPath, _ colors: [Int], _ start: CGPoint, _ end: CGPoint) {
    let cg = CGGradient(colorsSpace:space, colors:colors.map { color($0) } as CFArray, locations:nil)!
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(cg, start:start, end:end, options:[.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}
func light(_ at: CGPoint, _ radius: CGFloat, _ c: Int, _ alpha: CGFloat) {
    let g = CGGradient(colorsSpace:space, colors:[color(c,alpha), color(c,0)] as CFArray, locations:nil)!
    ctx.drawRadialGradient(g, startCenter:at, startRadius:0, endCenter:at, endRadius:radius, options:[])
}
// Continuous corners at the standard macOS inset.
func tile(_ inset: CGFloat) -> CGPath {
    let p=CGMutablePath()
    let half:CGFloat=412-inset
    let r:CGFloat=272-inset
    p.move(to:point(512,512-half))
    for i in 0..<4 {
        let t=CGAffineTransform(translationX:512, y:512).rotated(by:CGFloat(i)*CGFloat.pi/2)
        func a(_ x: CGFloat, _ y: CGFloat) -> CGPoint { point(half-x*r, -half+y*r).applying(t) }
        p.addLine(to:a(1,0))
        p.addCurve(to:a(0.18,0.18),control1:a(0.49,0),control2:a(0.32,0.035))
        p.addCurve(to:a(0,1),control1:a(0.035,0.32),control2:a(0,0.49))
    }
    p.closeSubpath()
    return p
}
ctx.saveGState()
ctx.setShadow(offset:CGSize(width:0,height:-12),blur:28,color:color(0x030713,0.38))
fill(tile(0),color(0x1b293d))
ctx.restoreGState()
gradient(tile(0),[0xf3f8ff,0xb2c7e1,0x7897bd],point(380,100),point(627,925))
ctx.saveGState()
ctx.addPath(tile(0)); ctx.clip()
light(point(579,411),430,0xffffff,0.72)
ctx.restoreGState()

// A self-contained headphone glyph keeps the signed app independent of Sony's CDN.
let arch=CGMutablePath()
arch.move(to:point(245,580))
arch.addLine(to:point(245,485))
arch.addCurve(to:point(779,485),control1:point(245,124),control2:point(779,124))
arch.addLine(to:point(779,580))
ctx.saveGState()
ctx.setShadow(offset:CGSize(width:0,height:-8),blur:17,color:color(0x10213a,0.28))
ctx.setLineCap(.round)
ctx.setLineWidth(70)
ctx.setStrokeColor(color(0x182234))
ctx.addPath(arch)
ctx.strokePath()
for side:CGFloat in [-1,1] {
    ctx.saveGState()
    ctx.translateBy(x:512+side*217,y:643)
    ctx.rotate(by:side*0.23)
    let cup=CGPath(roundedRect:CGRect(x:-98,y:-144,width:196,height:288),
                   cornerWidth:86,cornerHeight:86,transform:nil)
    fill(cup,color(0x121b2b))
    ctx.setShadow(offset:.zero,blur:0,color:nil)
    gradient(cup,[0x43516a,0x192437,0x101829],point(-70,-168),point(88,135))
    ctx.restoreGState()
}
ctx.restoreGState()

let source=ctx.makeImage()!
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=size*scale
        let small=canvas(n)
        small.interpolationQuality = .high
        small.draw(source, in:CGRect(x:0,y:0,width:n,height:n))
        let png=NSBitmapImageRep(cgImage:small.makeImage()!).representation(using:.png,properties:[:])!
        let file="icon_\(size)x\(size)" + (scale==2 ? "@2x" : "") + ".png"
        try png.write(to:output.appendingPathComponent(file), options:.atomic)
    }
}

import AppKit

let directory = URL(fileURLWithPath: ".build/AppIcon.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
func box(_ x:CGFloat, _ y:CGFloat, _ w:CGFloat, _ h:CGFloat, _ radius:CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
}
func draw() {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 32
    shadow.shadowOffset = NSSize(width:0,height:-18)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.set()
    NSColor.white.setFill()
    let base = box(85,85,854,854,192)
    base.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting:NSColor(srgbRed:0.04,green:0.30,blue:0.41,alpha:1),
               ending:NSColor(srgbRed:0.03,green:0.76,blue:0.62,alpha:1))!.draw(in:base,angle:62)
    NSColor.white.setFill()
    box(199,233,285,558,58).fill()
    box(540,233,285,558,58).fill()
    for x:CGFloat in [249,590] {
        NSColor(srgbRed:0.55,green:0.69,blue:0.75,alpha:1).setFill()
        box(x,672,182,46,23).fill()
        box(x,584,126,46,23).fill()
        box(x,306,174,46,23).fill()
    }
    NSColor(srgbRed:0.93,green:0.29,blue:0.37,alpha:1).setFill()
    box(264,445,155,52,26).fill()
    NSColor(srgbRed:0,green:0.61,blue:0.45,alpha:1).setFill()
    box(605,445,155,52,26).fill()
    box(656.5,393.5,52,155,26).fill()
}
for dim in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let size = dim * multiplier
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,
                                      samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                                      bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.current = ctx
        let scale = CGFloat(size)/1024
        ctx.cgContext.scaleBy(x:scale,y:scale)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(dim)x\(dim)" + (multiplier == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(file))
    }
}

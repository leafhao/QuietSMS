import AppKit
let rect = CGRect(x:0, y:0,width:1024,height:1024)
let space = CGColorSpace(name:CGColorSpace.sRGB)!
let ctx = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ h:Int)->CGColor { CGColor(srgbRed:CGFloat(h >> 16)/255,green:CGFloat((h >> 8)&255)/255,blue:CGFloat(h&255)/255,alpha:1) }
func fill(_ values:[Int], _ a:CGPoint,_ b:CGPoint) {
    ctx.drawLinearGradient(CGGradient(colorsSpace:space,colors:values.map(color) as CFArray,locations:nil)!,start:a,end:b,options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
}
func piece(_ path:CGPath,_ colors:[Int], _ a:CGPoint,_ b:CGPoint){
    ctx.saveGState();ctx.addPath(path);ctx.clip();fill(colors,a,b);ctx.restoreGState()
}
func p(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:1024-y)}
fill([0x26B4A2,0x08796D,0x004842],p(145,10),p(880,1030))
let base = CGMutablePath()
base.move(to:p(158,411)); base.addLine(to:p(485,647)); base.addQuadCurve(to:p(542,646),control:p(512,668))
base.addLine(to:p(866,411));base.addLine(to:p(866,692));base.addQuadCurve(to:p(763,795),control:p(866,795));base.addLine(to:p(261,795));base.addQuadCurve(to:p(158,692),control:p(158,795));base.closeSubpath()
ctx.saveGState();ctx.setShadow(offset:CGSize(width:0,height:-26),blur:48,color:color(0x055F55));ctx.addPath(base);ctx.setFillColor(color(0xB1EBDB));ctx.fillPath();ctx.restoreGState()
piece(base,[0x9DDFCC,0xF1FFF9],p(610,610),p(688,795))
let fold = CGMutablePath()
fold.move(to:p(186,761)); fold.addQuadCurve(to:p(261,795),control:p(211,795));fold.addLine(to:p(763,795));fold.addQuadCurve(to:p(839,761),control:p(813,795));fold.addLine(to:p(601,603));fold.addLine(to:p(542,646));fold.addQuadCurve(to:p(485,647),control:p(512,667));fold.addLine(to:p(421,601));fold.closeSubpath()
piece(fold,[0xE5FEF6,0xFFFFFF],p(512,660),p(510,819))
let leaf = CGMutablePath()
leaf.move(to:p(166,349));leaf.addQuadCurve(to:p(262,279),control:p(193,279));leaf.addLine(to:p(572,279));leaf.addQuadCurve(to:p(717,176),control:p(666,279));leaf.addCurve(to:p(512,595),control1:p(735,346),control2:p(643,499));leaf.closeSubpath()
piece(leaf,[0xFFFFFF,0xE5FFF3],p(305,265),p(532,590))
ctx.setFillColor(color(0xFFD679));ctx.fillEllipse(in:CGRect(x:756,y:1024-370,width:120,height:120))
let rep=NSBitmapImageRep(cgImage:ctx.makeImage()!)
try rep.representation(using:.png, properties:[:])!.write(to:URL(fileURLWithPath:"App/Images.xcassets/AppIcon.appiconset/Icon.png"))

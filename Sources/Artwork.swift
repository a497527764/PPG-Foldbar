import SwiftUI

extension Color {
    init(hex: Int, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

struct FoldLogo: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width/1024, y: size.height/1024)
            let box = CGRect(x:100,y:100,width:824,height:824)
            let tile = Path(roundedRect:box,cornerRadius:188,style:.continuous)
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color:.black.opacity(0.27), radius:18, x:0,y:14))
                layer.fill(tile, with:.color(Color(hex:0x103743)))
            }
            ctx.fill(tile, with:.linearGradient(
                Gradient(colors:[Color(hex:0x459d9a),Color(hex:0x1a626f),Color(hex:0x0a273b)]),
                startPoint:CGPoint(x:255,y:75), endPoint:CGPoint(x:744,y:932)))
            ctx.stroke(tile, with:.color(.white.opacity(0.32)), lineWidth:5)
            func band(_ points: [CGPoint], _ a: Int, _ b: Int) {
                var p = Path()
                p.move(to:points[0])
                for v in points.dropFirst() { p.addLine(to:v) }
                p.closeSubpath()
                ctx.fill(p, with:.linearGradient(Gradient(colors:[Color(hex:a),Color(hex:b)]),
                    startPoint:points[0],endPoint:points[2]))
            }
            band([.init(x:192,y:541),.init(x:377,y:293),.init(x:474,y:424),.init(x:289,y:672)],0xffda86,0xfff6cf)
            band([.init(x:377,y:293),.init(x:610,y:605),.init(x:513,y:735),.init(x:280,y:423)],0xdffff1,0x51b6b6)
            band([.init(x:513,y:735),.init(x:416,y:605),.init(x:666,y:270),.init(x:763,y:400)],0x6ccfca,0xffffff)
            band([.init(x:666,y:270),.init(x:832,y:492),.init(x:735,y:622),.init(x:569,y:400)],0x9be6da,0x2b91a0)
        }
    }
}

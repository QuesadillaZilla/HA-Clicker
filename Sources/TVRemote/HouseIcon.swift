import SwiftUI

/// Concept H3 from the design canvas: a rounded house with an arched door,
/// drawn on its 24-unit grid with a 2-unit stroke.
struct HouseIcon: View {
    var size: CGFloat = 20

    var body: some View {
        HouseShape()
            .stroke(style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

private struct HouseShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 24 * rect.width, y: rect.minY + y / 24 * rect.height)
        }
        var path = Path()
        // Outline, with rounded eaves, apex and base corners.
        path.move(to: p(4, 10.2))
        path.addQuadCurve(to: p(4.6, 9), control: p(4, 9.45))
        path.addLine(to: p(11.1, 4))
        path.addQuadCurve(to: p(12.9, 4), control: p(12, 3.3))
        path.addLine(to: p(19.4, 9))
        path.addQuadCurve(to: p(20, 10.2), control: p(20, 9.45))
        path.addLine(to: p(20, 19))
        path.addQuadCurve(to: p(18.5, 20.5), control: p(20, 20.5))
        path.addLine(to: p(5.5, 20.5))
        path.addQuadCurve(to: p(4, 19), control: p(4, 20.5))
        path.closeSubpath()
        // Arched door.
        path.move(to: p(10, 20.5))
        path.addLine(to: p(10, 16))
        path.addArc(center: p(12, 16), radius: rect.width / 12,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: p(14, 20.5))
        return path
    }
}

import SwiftUI

private struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 12, y: 11))
        p.addCurve(to: CGPoint(x: 35, y: 5), control1: CGPoint(x: 15, y: -1), control2: CGPoint(x: 25, y: -4))
        p.addCurve(to: CGPoint(x: 52, y: 22), control1: CGPoint(x: 46, y: 2), control2: CGPoint(x: 55, y: 10))
        p.addCurve(to: CGPoint(x: 46, y: 45), control1: CGPoint(x: 61, y: 31), control2: CGPoint(x: 58, y: 42))
        p.addCurve(to: CGPoint(x: 23, y: 52), control1: CGPoint(x: 42, y: 58), control2: CGPoint(x: 32, y: 60))
        p.addCurve(to: CGPoint(x: 5, y: 35), control1: CGPoint(x: 10, y: 55), control2: CGPoint(x: 2, y: 48))
        p.addCurve(to: CGPoint(x: 12, y: 11), control1: CGPoint(x: -4, y: 26), control2: CGPoint(x: -1, y: 14))
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 57, y: rect.height / 57))
    }
}

struct KernelAvatar: View {
    let animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var blink = false
    @State private var float = false

    private var eye: some View {
        Capsule().fill(Color(white: 0.13)).frame(width: 13.6, height: 22)
            .overlay {
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: 5, y: 0.4))
                        path.addQuadCurve(to: CGPoint(x: 9.6, y: 5), control: CGPoint(x: 6.4, y: 3.5))
                        path.addQuadCurve(to: CGPoint(x: 5, y: 9.6), control: CGPoint(x: 6.4, y: 6.5))
                        path.addQuadCurve(to: CGPoint(x: 0.4, y: 5), control: CGPoint(x: 3.5, y: 6.5))
                        path.addQuadCurve(to: CGPoint(x: 5, y: 0.4), control: CGPoint(x: 3.5, y: 3.5))
                    }.fill().frame(width: 10, height: 10).offset(y: -3.5)
                    Circle().frame(width: 3.1, height: 3.1).offset(x: 3, y: 2.2)
                }.foregroundStyle(.white).opacity(blink ? 0 : 1)
            }.scaleEffect(x: 1, y: blink ? 0.22 : 1)
    }
    var body: some View {
        CloudShape()
            .fill(
                RadialGradient(
                    colors: [
                        .white, Color(red: 0.92, green: 0.93, blue: 0.97), Color(red: 0.85, green: 0.88, blue: 0.94),
                    ], center: UnitPoint(x: 0.25, y: 0.17), startRadius: 0, endRadius: 47)
            )
            .overlay(
                CloudShape().stroke(Color(red: 0.48, green: 0.54, blue: 0.64).opacity(0.34), lineWidth: 3).blur(
                    radius: 2.6
                ).clipShape(CloudShape())
            )
            .frame(width: 57, height: 57)
            .overlay {
                HStack(spacing: 4.5) {
                    eye; eye
                }.offset(y: -7)
            }
            .offset(y: float ? -1.5 : 1)
            .task(id: animated && !reduce) {
                guard animated && !reduce else { blink = false; float = false; return }
                withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) { float = true }
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(3.6))
                        withAnimation(.easeIn(duration: 0.09)) { blink = true }
                        try await Task.sleep(for: .milliseconds(160))
                        withAnimation(.easeOut(duration: 0.12)) { blink = false }
                    } catch { return }
                }
            }
    }
}

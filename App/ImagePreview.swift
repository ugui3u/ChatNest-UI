import SwiftUI

/// The dots stay on their lattice. Moving pools of light control radius and opacity.
struct ImageDotField: View {
    var demo = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : 1 / 30)) { tick in
            let age = max(0, tick.date.timeIntervalSince(start))
            let percent = min(90, Int(5 + 85 * pow(age / ImageDemo.duration, 0.78)))
            Canvas { context, size in
                let t = reduceMotion ? 3.0 : age
                let a = CGPoint(x: 0.5 + 0.31 * sin(t * 1.62), y: 0.46 + 0.32 * cos(t * 1.17))
                let b = CGPoint(x: 0.5 + 0.32 * cos(t * 1.38), y: 0.54 + 0.33 * sin(t * 1.44))
                let scale = size.width / 300
                let phase = 0.74 + 0.22 * sin(t * 1.8 - 1)
                let blue = Color(red: 0.05, green: 0.68, blue: 0.96)
                for row in 0..<30 {
                    for column in 0..<22 {
                        let x = (10 + Double(column) * 280 / 21) / 300
                        let y = (7 + Double(row) * 386 / 29) / 400
                        func light(_ center: CGPoint) -> Double {
                            let dx = x - center.x, dy = y - center.y
                            return exp(-7 * dx * dx - 10 * dy * dy)
                        }
                        let power = min(1, (light(a) + light(b)) * phase)
                        let radius = (0.7 + 2.1 * power) * scale
                        let rect = CGRect(x: x * size.width - radius, y: y * size.height - radius,
                                          width: 2 * radius, height: 2 * radius)
                        context.fill(Path(ellipseIn: rect), with: .color(blue.opacity(0.14 + 0.82 * power)))
                    }
                }
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .frame(maxWidth: 300)
            .overlay(alignment: .bottomTrailing) {
                if demo {
                    Text("\(percent)%").font(.system(size: 15, weight: .medium)).monospacedDigit()
                    .foregroundStyle(.secondary).frame(width: 58, height: 36)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 15, y: 5)
                    .padding(20)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(demo ? "图像生成预览" : "正在生成图像")
            .accessibilityValue(demo ? "\(percent)%" : "")
            .accessibilityIdentifier("imageProgress")
        }
    }
}

struct ImageLoadingCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var sweep = false
    @Namespace private var zoom

    private var card: some View {
        Button { open = true } label: {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(uiColor: Nest.pair(0xededf0, 0x222225)))
                .aspectRatio(4 / 5, contentMode: .fit)
                .frame(maxWidth: 320)
                .overlay {
                    if !reduceMotion {
                        GeometryReader { proxy in
                            LinearGradient(colors: [.clear, .white.opacity(0.23), .clear],
                                           startPoint: .top, endPoint: .bottom)
                                .scaleEffect(x: 2.5, y: 1)
                                .rotationEffect(.degrees(-36))
                                .offset(y: proxy.size.height * (sweep ? 1.25 : -1.25))
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .onAppear {
                            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { sweep = true }
                        }
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看图像，正在加载")
        .accessibilityIdentifier("imageCard")
    }
    var body: some View {
        if #available(iOS 18, *), !reduceMotion {
            card.matchedTransitionSource(id: "image", in: zoom)
                .fullScreenCover(isPresented: $open) {
                    ImageLoadingViewer().navigationTransition(.zoom(sourceID: "image", in: zoom))
                }
        } else {
            card.fullScreenCover(isPresented: $open) { ImageLoadingViewer() }
        }
    }
}

private struct ImageLoadingViewer: View {
    @Environment(\.dismiss) private var dismiss
    @State private var unavailable = false
    private func control(_ title: String, _ symbol: String, large: Bool = false) -> some View {
        Button {
            if title == "关闭" { dismiss() } else { unavailable = true }
        } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: large ? 20 : 18, weight: .medium))
                    .frame(width: large ? 52 : 44, height: large ? 52 : 44)
                    .background(.white.opacity(0.095), in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.10), lineWidth: 0.75))
                if large { Text(title).font(.system(size: 12)) }
            }
        }.accessibilityLabel(title)
    }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ProgressView().tint(.white).accessibilityLabel("图像加载中")
                .frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()
            VStack {
                HStack(spacing: 8) {
                    control("关闭", "xmark").accessibilityIdentifier("closeImage")
                    Spacer()
                    control("更多", "ellipsis")
                    control("下载", "square.and.arrow.down")
                    Button { unavailable = true } label: {
                        Text("分享").font(.system(size: 17, weight: .medium))
                            .frame(width: 66, height: 44).foregroundStyle(.black).background(.white, in: Capsule())
                    }
                }.padding(.horizontal, 14).padding(.top, 10)
                Spacer()
                HStack(spacing: 0) {
                    control("编辑", "plus.message", large: true).frame(maxWidth: .infinity)
                    control("调整大小", "rectangle.2.swap", large: true).frame(maxWidth: .infinity)
                    control("标注", "scribble", large: true).frame(maxWidth: .infinity)
                    control("移除", "eraser", large: true).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 14).padding(.bottom, 12)
                .background(LinearGradient(colors: [.clear, .white.opacity(0.09)],
                                           startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            }
        }
        .foregroundStyle(.white).buttonStyle(.plain).preferredColorScheme(.dark)
        .alert("图像尚未加载", isPresented: $unavailable) {
            Button("好", role: .cancel) {}
        } message: { Text("本地预览只演示加载界面，暂时没有可操作的图片。") }
    }
}

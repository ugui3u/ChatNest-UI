import SwiftUI
import UIKit

struct GeneratedImageCard: View {
    let photo: String
    @State private var image: UIImage?
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoom

    var body: some View {
        Group {
            if let image {
                let card = Button { open = true } label: {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(maxWidth: 320, maxHeight: 480)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看生成的图像")
                .accessibilityIdentifier("generatedImage")
                if #available(iOS 18, *), !reduceMotion {
                    card.matchedTransitionSource(id: "photo", in: zoom)
                        .fullScreenCover(isPresented: $open) {
                            GeneratedViewer(image: image).navigationTransition(.zoom(sourceID: "photo", in: zoom))
                        }
                } else {
                    card.fullScreenCover(isPresented: $open) { GeneratedViewer(image: image) }
                }
            } else {
                Text("正在载入图像…").foregroundStyle(.secondary)
            }
        }
        .task(id: photo) {
            let prefix = "data:image/jpeg;base64,"
            guard photo.hasPrefix(prefix), let bytes = Data(base64Encoded: String(photo.dropFirst(prefix.count))),
                  let decoded = UIImage(data: bytes) else { return }
            image = decoded
        }
    }
}

struct GeneratedViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false
    @State private var enlarged = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geo in
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: geo.size.width * (enlarged ? 2 : 1),
                               height: geo.size.height * (enlarged ? 2 : 1))
                        .onTapGesture(count: 2) { enlarged.toggle() }
                }.defaultScrollAnchor(.center)
            }
        }
        .safeAreaInset(edge: .top) {
            HStack(spacing: 16) {
                Button("关闭", systemImage: "xmark") { dismiss() }
                Spacer()
                Menu("更多", systemImage: "ellipsis") {
                    Button("复制图像", systemImage: "doc.on.doc") { UIPasteboard.general.image = image }
                    Button(enlarged ? "还原" : "放大", systemImage: enlarged ? "minus.magnifyingglass" : "plus.magnifyingglass") {
                        enlarged.toggle()
                    }
                }
                Button("分享或保存", systemImage: "square.and.arrow.up") { sharing = true }
            }
            .labelStyle(.iconOnly).font(.system(size: 19, weight: .medium)).foregroundStyle(.white)
            .buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.large).padding(.horizontal)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $sharing) { ImageShareSheet(image: image) }
    }
}

private struct ImageShareSheet: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

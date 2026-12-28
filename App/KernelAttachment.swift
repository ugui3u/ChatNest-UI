import PhotosUI
import SwiftUI

/// The demo retains a downsampled photo or the display name, never a security-scoped URL.
struct KernelAttachment {
    let title: String
    var photo: UIImage?

    nonisolated static func thumbnail(_ data: Data) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 640,
        ]
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0,
            let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct KernelPicker: ViewModifier {
    @ObservedObject var model: Workspace
    @Binding var photos: Bool
    @Binding var files: Bool
    @State private var picked: PhotosPickerItem?
    @State private var failed = false

    func body(content: Content) -> some View {
        content.photosPicker(isPresented: $photos, selection: $picked, matching: .images)
            .task(id: picked) {
                guard let item = picked else { return }
                let data = try? await item.loadTransferable(type: Data.self)
                guard !Task.isCancelled else { return }
                if let data, let image = await KernelAttachment.thumbnail(data) {
                    guard !Task.isCancelled else { return }
                    model.pending = KernelAttachment(title: "照片", photo: image)
                } else {
                    failed = true
                }
                picked = nil
            }
            .fileImporter(isPresented: $files, allowedContentTypes: [.item]) { result in
                switch result {
                case .success(let url): model.pending = KernelAttachment(title: url.lastPathComponent)
                case .failure: failed = true
                }
            }
            .alert("无法读取所选附件", isPresented: $failed) { Button("好", role: .cancel) {} }
    }
}

struct AttachmentChip: View {
    let item: KernelAttachment
    var clear: (() -> Void)?
    var body: some View {
        if let photo = item.photo, clear == nil {
            Image(uiImage: photo).resizable().scaledToFit()
                .frame(maxWidth: 200, maxHeight: 192)
                .clipShape(RoundedRectangle(cornerRadius: 18)).accessibilityLabel("本地照片")
        } else {
            HStack(spacing: 8) {
                if let photo = item.photo {
                    Image(uiImage: photo).resizable().scaledToFill().frame(width: 32, height: 32).clipShape(
                        RoundedRectangle(cornerRadius: 6))
                } else {
                    Image(uiImage: ChatIcon.paperclip)
                }
                Text(item.title).lineLimit(1).truncationMode(.middle)
                if let clear {
                    Button(action: clear) { Image(.sdkXCrossed).frame(width: 40, height: 40) }.accessibilityLabel(
                        "移除附件")
                }
            }.font(.subheadline)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(Color(uiColor: Nest.expanded), in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.08)))
        }
    }
}

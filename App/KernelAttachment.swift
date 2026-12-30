import PhotosUI
import PDFKit
import UniformTypeIdentifiers
import SwiftUI

/// The demo retains a downsampled photo or the display name, never a security-scoped URL.
struct KernelAttachment {
    let title: String
    var photo: UIImage?
    var payload: ChatAttachment?

    nonisolated static func thumbnail(_ data: Data, maximum: Int = 640) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximum,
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
                let endpoint = model.connection?.endpoint
                if let data, let item = await KernelAttachment.readPhoto(data, live: endpoint != nil),
                   !Task.isCancelled, model.connection?.endpoint == endpoint {
                    model.pending = item
                } else { failed = true }
                picked = nil
            }
            .fileImporter(isPresented: $files, allowedContentTypes: [.item]) { result in
                switch result {
                case .success(let url):
                    guard let endpoint = model.connection?.endpoint else {
                        model.pending = KernelAttachment(title: url.lastPathComponent)
                        return
                    }
                    Task {
                        let item = await KernelAttachment.readFile(url)
                        guard model.connection?.endpoint == endpoint else { return }
                        if let item { model.pending = item } else { failed = true }
                    }
                case .failure: failed = true
                }
            }
            .alert("无法读取附件，请选择照片、可提取文字的 PDF 或 UTF-8 文本（最多 10 万字符）", isPresented: $failed) { Button("好", role: .cancel) {} }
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

extension KernelAttachment {
    init(_ payload: ChatAttachment) {
        self.init(title: payload.name, payload: payload)
        if let url = payload.photo, url.hasPrefix("data:image/jpeg;base64,"),
           let data = Data(base64Encoded: String(url.dropFirst(23))) {
            photo = UIImage(data: data)
        }
    }

    nonisolated static func readPhoto(_ data: Data, live: Bool) async -> KernelAttachment? {
        guard data.count <= 25_000_000, let image = await thumbnail(data, maximum: live ? 1800 : 640)
        else { return nil }
        if !live { return KernelAttachment(title: "照片", photo: image) }
        for quality: CGFloat in [0.85, 0.67, 0.45] {
            if let jpeg = image.jpegData(compressionQuality: quality), jpeg.count <= 1_300_000 {
                let file = ChatAttachment(name: "照片.jpg", photo: "data:image/jpeg;base64," + jpeg.base64EncodedString())
                return KernelAttachment(title: file.name, photo: image, payload: file)
            }
        }
        return nil
    }

    nonisolated static func readFile(_ url: URL) async -> KernelAttachment? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 25_000_000,
              let data = try? Data(contentsOf: url), data.count <= 25_000_000 else { return nil }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
            return await readPhoto(data, live: true)
        }
        var text = ""
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.allowsCopying, pdf.pageCount <= 300 else { return nil }
            for i in 0..<pdf.pageCount {
                guard let page = pdf.page(at:i)?.string, !page.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { return nil }
                text += "【第\(i+1)页】\n" + page + "\n"
                if text.utf16.count > 100000 { return nil }
            }
        } else {
            guard data.count <= 400000, let source = String(data: data, encoding: .utf8),
                  !source.contains("\0") else { return nil }
            text = source
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf16.count <= 100000 else { return nil }
        return KernelAttachment(ChatAttachment(name: url.lastPathComponent, text: text))
    }
}

extension ChatController: PHPickerViewControllerDelegate, UIDocumentPickerDelegate {
    func chooseAttachment(_ option: String) {
        guard ["照片","文件"].contains(option), workspace.connection != nil else { placeholder(option); return }
        guard workspace.canAttach() else { attachmentProblem("此模型未启用附件。"); return }
        guard !store.active else { attachmentProblem("请等本轮回复结束。"); return }
        composer.editor.resignFirstResponder()
        if option == "照片" {
            var settings = PHPickerConfiguration()
            settings.filter = .images
            settings.selectionLimit = 1
            let picker = PHPickerViewController(configuration: settings)
            picker.delegate = self
            present(picker, animated: true)
        } else {
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image, .text, .pdf, .json, .commaSeparatedText])
            picker.delegate = self
            present(picker, animated: true)
        }
    }
    private func attachmentProblem(_ message: String) {
        let alert = UIAlertController(title: "附件", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
    private func accept(_ item: KernelAttachment?, thread: UUID) {
        guard store.selected == thread, workspace.canAttach() else { return }
        guard let payload = item?.payload else {
            attachmentProblem("请选择 25 MB 以内的照片、文字版 PDF 或 UTF-8 文本。文件提取后限 10 万字符，扫描件请改发截图。")
            return
        }
        composer.file = payload
        composer.focus()
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let id = store.selected
        Task { self.accept(await KernelAttachment.readFile(url), thread: id) }
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        let id = store.selected
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
            Task { @MainActor in
                let item = await KernelAttachment.readPhoto(data ?? Data(), live: true)
                self?.accept(item, thread: id)
            }
        }
    }
}

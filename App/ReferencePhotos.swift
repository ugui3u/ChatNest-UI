import SwiftUI
import PhotosUI
import AVFoundation

extension Workspace {
    // Keep reference images outside the chat archive and its folder backups.
    var referenceDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "ReferencePhotos", directoryHint: .isDirectory)
            .appending(path: sessionURL?.deletingPathExtension().lastPathComponent ?? "local",
                       directoryHint: .isDirectory)
    }
}

struct ReferencePhotos: View {
    static let intro = "这些照片可帮助 ChatGPT 创建更像你本人的图像。"
    let directory: URL
    private enum Slot: String, CaseIterable {
        case face, body
        var title: String { self == .face ? "面部照片" : "全身照片" }
        var hint: String { self == .face ? "选择一张清晰的本人正面照片" : "选择一张清晰的本人全身照片。" }
        func file(in directory: URL) -> URL { directory.appending(path: rawValue + ".jpg") }
    }
    @State private var slot: Slot = .face
    @State private var photos: [Slot: UIImage] = [:]
    @State private var adding = false
    @State private var library = false
    @State private var camera = false
    @State private var picked: PhotosPickerItem?
    @State private var error = ""

    static func count(in directory: URL) -> Int {
        Slot.allCases.filter { FileManager.default.fileExists(atPath: $0.file(in: directory).path) }.count
    }

    var body: some View {
        SettingsPage(title: "参考照片") {
            GeneralGroup(title: Self.intro, footer: "使用近期在光线良好的环境下拍摄的清晰照片。") {
                row(.face)
                Divider().padding(.leading, 20)
                row(.body)
            }
        }
        .onAppear {
            for item in Slot.allCases {
                photos[item] = UIImage(contentsOfFile: item.file(in: directory).path)
            }
        }
        .alert((photos[slot] == nil ? "添加" : "更换") + slot.title, isPresented: $adding) {
            Button("选择照片") { library = true }
            Button("拍照") { takePhoto() }
            if photos[slot] != nil {
                Button("移除照片", role: .destructive) {
                    do {
                        try FileManager.default.removeItem(at: slot.file(in: directory))
                        photos[slot] = nil
                    } catch { self.error = "无法移除这张照片。" }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { Text(slot.hint) }
        .photosPicker(isPresented: $library, selection: $picked, matching: .images)
        .task(id: picked) {
            guard let item = picked else { return }
            let target = slot
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            await save(data, to: target)
            picked = nil
        }
        .fullScreenCover(isPresented: $camera) {
            ReferenceCamera { image in
                camera = false
                if let image {
                    let target = slot
                    Task { await save(image.jpegData(compressionQuality: 0.95), to: target) }
                }
            }.ignoresSafeArea()
        }
        .alert(error, isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) {
            Button("好", role: .cancel) {}
        }
    }

    private func row(_ item: Slot) -> some View {
        Button {
            slot = item
            adding = true
        } label: {
            HStack {
                Text(item.title)
                Spacer()
                if let image = photos[item] {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text("添加").foregroundStyle(.secondary)
                }
            }.padding(.leading, 20).padding(.trailing, 16).frame(height: 54).contentShape(Rectangle())
        }.accessibilityIdentifier("reference-" + item.rawValue)
    }

    private func takePhoto() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            error = "此设备无法使用相机。"
            return
        }
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) {
                camera = true
            } else {
                error = "可在系统设置中允许小窝访问相机。"
            }
        }
    }

    private func save(_ data: Data?, to target: Slot) async {
        guard let data, let image = await KernelAttachment.thumbnail(data, maximum: 1800),
              let jpg = image.jpegData(compressionQuality: 0.9) else {
            error = "无法读取这张照片。"
            return
        }
        guard !Task.isCancelled else { return }
        do {
            var folder = directory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var resources = URLResourceValues()
            resources.isExcludedFromBackup = true
            try folder.setResourceValues(resources)
            try jpg.write(to: target.file(in: folder), options: [.atomic, .completeFileProtection])
            photos[target] = image
        } catch { self.error = "无法将照片保存到本机。" }
    }
}

private struct ReferenceCamera: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let finish: (UIImage?) -> Void
        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}

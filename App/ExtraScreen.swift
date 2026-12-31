import SwiftUI

extension Workspace {
    var barBottom: CGFloat { keyboardUp ? 12 : max(18, insets.bottom) + (modern ? 48 : 10) }
}

struct RoundControl: View {
    let icon: UIImage
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(uiImage: icon).renderingMode(.template).frame(width: 44, height: 44)
                .background(Color(uiColor: Nest.bar).opacity(0.94), in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
        }.accessibilityLabel(title)
    }
}

struct ExtraScreen: View {
    @ObservedObject var model: Workspace
    @State private var attachments = false
    @State private var photos = false
    @State private var files = false
    @State private var inputHeight: CGFloat = 46
    @FocusState private var focused: Bool
    private var kernel: Bool { model.tab == .kernel }
    private var field: Binding<String> { kernel ? $model.draft : $model.query }
    private var hasText: Bool { !field.wrappedValue.isEmpty || (kernel && model.pending != nil) }
    private var placeholder: String { kernel ? "给 " + model.name + " 发消息" : "搜索" }
    var body: some View {
        ZStack {
            Color(uiColor: Nest.canvas)
            if model.tab != .home {
                if kernel { KernelChat(model: model, inputHeight: inputHeight) } else { ToolGrid(model: model) }
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color(uiColor: Nest.nav), Color(uiColor: Nest.nav).opacity(0.87), .clear],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: model.insets.top + 94)
                    Spacer()
                    if !model.sortingTools {
                        Rectangle().fill(.regularMaterial)
                            .overlay(Color(uiColor: Nest.canvas).opacity(kernel ? 0.62 : 0.88))
                            .frame(height: model.barBottom + 72)
                            .mask(
                                VStack(spacing: 0) {
                                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(
                                        height: 50)
                                    Color.black
                                })
                    }
                }.allowsHitTesting(false)
                header
                if !model.sortingTools {
                    VStack {
                        Spacer()
                        VStack(spacing: 6) {
                            if kernel, let pending = model.pending {
                                AttachmentChip(item: pending) { model.pending = nil }
                            }
                            input
                        }
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            inputHeight = $0
                        }
                        .padding(.horizontal, 20).padding(.bottom, model.barBottom)
                    }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if kernel && attachments {
                    attachmentChoices.transition(.scale(scale: 0.75, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
        }
        .modifier(KernelPicker(model: model, photos: $photos, files: $files))
        .onChange(of: model.sortingTools) { focused = false }
        .onChange(of: model.tab) {
            focused = false; attachments = false
        }
        .foregroundStyle(Color(uiColor: Nest.ink)).buttonStyle(.plain)
    }

    private var header: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                HStack {
                    if model.sortingTools {
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.24)) { model.sortingTools = false }
                        } label: {
                            Text("完成").font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Color(uiColor: model.chatAccent.buttonInk))
                                .frame(width: 66, height: 44)
                                .background(Color(uiColor: model.chatAccent.send), in: Capsule())
                        }.transition(.blurReplace)
                    } else {
                        RoundControl(icon: ChatIcon.menu, title: "历史会话") { model.drawer?() }.accessibilityIdentifier(
                            "extraDrawer")
                        Spacer()
                        RoundControl(
                            icon: kernel ? UIImage(resource: .sdkPhone) : ChatIcon.settings, title: kernel ? "通话" : "设置"
                        ) {
                            if kernel { model.notice?("通话") } else { model.settings?() }
                        }.accessibilityIdentifier(kernel ? "kernelCall" : "toolsSettings")
                    }
                }.padding(.horizontal, 16)
                if kernel {
                    Button {
                        model.profile?()
                    } label: {
                        VStack(spacing: -2) {
                            KernelAvatar(animated: model.animated).zIndex(1)
                            Text(model.name).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                                .padding(.horizontal, 14).frame(height: 38)
                                .background(Color(uiColor: Nest.nav), in: Capsule())
                                .overlay(Capsule().strokeBorder(.white.opacity(0.48)))
                                .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
                        }.frame(maxWidth: 200)
                    }.accessibilityIdentifier("kernelProfile")
                }
            }.padding(.top, model.insets.top)
            Spacer()
        }
    }

    private var input: some View {
        HStack(spacing: 0) {
            Button {
                if kernel { withAnimation(.easeOut(duration: 0.2)) { attachments.toggle() } } else { focused = true }
            } label: {
                Image(uiImage: kernel ? ChatIcon.attachment : ChatIcon.search).frame(width: 46, height: 46)
            }.accessibilityLabel(kernel ? "附件" : "搜索").accessibilityIdentifier("extraAction")
            TextField("", text: field, axis: .vertical)
                .autocorrectionDisabled(!model.general.autocorrect)
                .font(.system(size: 17)).lineLimit(1...5).focused($focused)
                .overlay {
                    if !hasText && !focused {
                        Text(placeholder).foregroundStyle(Color(uiColor: Nest.placeholder)).allowsHitTesting(false)
                    }
                }
                .accessibilityLabel(placeholder).accessibilityIdentifier(kernel ? "kernelInput" : "toolSearch")
            Button {
                if kernel && model.thinking && model.connection != nil {
                    model.stopKernel()
                } else if !hasText {
                    model.dictate?()
                } else if kernel {
                    model.send()
                } else {
                    model.query = ""
                }
            } label: {
                if kernel && model.thinking && model.connection != nil {
                    Image(systemName: "stop.circle.fill").font(.title).frame(width: 46, height: 46)
                } else if kernel && hasText {
                    Image(uiImage: ChatIcon.send).renderingMode(.template).chatSendButton(model.chatAccent)
                } else {
                    Image(uiImage: hasText ? UIImage(resource: .sdkXCrossed) : ChatIcon.mic).frame(
                        width: 46, height: 46)
                }
            }.disabled(kernel && model.thinking && model.connection == nil).accessibilityIdentifier("extraSubmit")
                .accessibilityLabel(kernel && model.thinking ? "停止生成" : hasText ? (kernel ? "发送" : "清空") : "语音输入")
        }
        .opacity(model.dictation == nil ? 1 : 0)
        .allowsHitTesting(model.dictation == nil)
        .accessibilityHidden(model.dictation != nil)
        .overlay {
            if model.tab != .home, let session = model.dictation { DictationBar(session: session, accent: model.chatAccent) }
        }
        .padding(.vertical, hasText ? 2 : 0)
            .background(Color(uiColor: Nest.bar).opacity(0.88), in: RoundedRectangle(cornerRadius: 23))
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 23))
            .shadow(color: .black.opacity(0.065), radius: 18, y: 4)
    }

    private var attachmentChoices: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.opacity(0.001).onTapGesture { attachments = false }
            VStack(spacing: 0) {
                attachment("相机", ChatIcon.camera)
                attachment("照片", ChatIcon.photo)
                attachment("文件", ChatIcon.paperclip)
            }.padding(.vertical, 10).frame(width: 256)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 44))
                .overlay(RoundedRectangle(cornerRadius: 44).strokeBorder(.white.opacity(0.45)))
                .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
                .padding(.leading, 13).padding(.bottom, model.barBottom - 7)
        }
    }
    private func attachment(_ title: String, _ image: UIImage) -> some View {
        Button {
            attachments = false
            switch title {
            case "照片": photos = true
            case "文件": files = true
            default: model.notice?(title)
            }
        } label: {
            HStack(spacing: 14) {
                Image(uiImage: image).frame(width: 40, height: 40).background(.primary.opacity(0.06), in: Circle())
                Text(title)
                Spacer()
            }.padding(.leading, 22).frame(height: 63).contentShape(Rectangle())
        }
    }
}

private struct EndPosition: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct KernelChat: View {
    @ObservedObject var model: Workspace
    let inputHeight: CGFloat
    @State private var away = false
    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    ScrollView {
                        VStack(spacing: 16) {
                            ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, message in
                                let user = message.author == .user
                                VStack(alignment: user ? .trailing : .leading, spacing: 4) {
                                    if let file = message.attachment { AttachmentChip(item: KernelAttachment(file)) }
                                    else if let item = model.sentAttachments[message.id] { AttachmentChip(item: item) }
                                    if let record = message.activity { SearchActivityView(record: record) }
                                    if !message.text.isEmpty {
                                        Group {
                                            if message.activity != nil {
                                                MarkdownBody(
                                                    message.text,
                                                    streaming: model.thinking && index == model.messages.count - 1)
                                            } else {
                                                Text(verbatim: message.text).font(.system(size: 17)).lineSpacing(2.5)
                                            }
                                        }
                                        .padding(.horizontal, 16).padding(.vertical, 12)
                                        .foregroundStyle(Color(uiColor: user ? model.chatAccent.bubbleInk : Nest.ink))
                                        .background(
                                            user
                                                ? Color(uiColor: model.chatAccent.bubble)
                                                : Color(uiColor: Nest.pair(0xf1f1f1, 0x242424)),
                                            in: RoundedRectangle(cornerRadius: user ? 26 : 24)
                                        )
                                        .contextMenu {
                                            Button("复制", image: .sdkCopy) {
                                                UIPasteboard.general.string = message.text
                                            }
                                        }
                                    }
                                    if user && message.id == model.messages.last(where: { $0.author == .user })?.id {
                                        Text("已读").font(.system(size: 12)).foregroundStyle(.secondary).padding(
                                            .trailing, 6)
                                    }
                                }
                                .frame(maxWidth: geo.size.width * 0.75, alignment: user ? .trailing : .leading)
                                .frame(maxWidth: .infinity, alignment: user ? .trailing : .leading)
                                .padding(
                                    .top, !user && index > 0 && model.messages[index - 1].author == .assistant ? -12 : 0
                                )
                            }
                            if model.thinking && model.messages.last?.author == .user {
                                if let record = model.kernelState.pending {
                                    SearchActivityView(record: record)
                                } else {
                                    ThinkingLabel(label: model.kernelState.progress).frame(
                                        maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            if let error = model.kernelError {
                                Text(error).font(.footnote).foregroundStyle(.secondary)
                            }
                            Color.clear.frame(height: model.barBottom + inputHeight - 2).id("end")
                                .background(
                                    GeometryReader { end in
                                        Color.clear.preference(
                                            key: EndPosition.self, value: end.frame(in: .named("kernelScroll")).maxY)
                                    })
                        }.padding(.horizontal, 20).padding(.top, model.insets.top + 120)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .defaultScrollAnchor(.bottom)
                    .coordinateSpace(name: "kernelScroll")
                    .accessibilityIdentifier("kernelChat")
                    .onTapGesture {
                        if model.keyboardUp {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                    }
                    .onPreferenceChange(EndPosition.self) { y in away = y > geo.size.height + 60 }
                    .onChange(of: model.messages.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                    .onChange(of: model.messages.last?.text) { if !away { proxy.scrollTo("end", anchor: .bottom) } }
                    .onChange(of: inputHeight) { if !away { proxy.scrollTo("end", anchor: .bottom) } }
                    .onChange(of: model.keyboardUp) { if !away { proxy.scrollTo("end", anchor: .bottom) } }
                    if away {
                        Button {
                            withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                        } label: {
                            Image(uiImage: ChatIcon.jump).frame(width: 36, height: 36)
                                .background(Color(uiColor: Nest.bar), in: Circle()).shadow(
                                    color: .black.opacity(0.16), radius: 12)
                        }.padding(.bottom, model.barBottom + inputHeight + 12).accessibilityLabel("回到底部")
                    }
                }
            }
        }
    }
}

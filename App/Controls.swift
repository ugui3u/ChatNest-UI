import UIKit
import SwiftUI
import AVFoundation

extension ChatController {
    func installControls() {
        leftGlass.isUserInteractionEnabled = false
        right.contentView.addSubview(voice)
        right.contentView.addSubview(more)
        if #available(iOS 26.0, *) {
            var config = UIButton.Configuration.glass()
            config.image = ChatIcon.jump
            config.contentInsets = .zero
            config.baseForegroundColor = Nest.icon
            jump.configuration = config
        } else {
            jump.backgroundColor = Nest.bar
            jump.floating(18, strength: 0.17)
        }
        jump.addAction(UIAction { [weak self] _ in self?.scrollToEnd() }, for: .touchUpInside)
        left.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                if self.inProjectChat { self.returnToProject(); return }
                self.workspace.dictation?.cancel()
                self.history.update(self.store)
                self.history.show(true)
            }, for: .touchUpInside)
        more.addAction(
            UIAction { [weak self] _ in
                if self?.store.current.messages.isEmpty == true { self?.placeholder("临时聊天") }
            }, for: .touchUpInside)
        more.showsMenuAsPrimaryAction = true
        more.menu = UIMenu(children: [
            UIAction(title: "新建聊天", image: ChatIcon.compose) { [weak self] _ in
                guard let self else { return }
                if self.inProjectChat, let key = self.store.current.projectKey {
                    self.store.newChat(project: key)
                    self.composer.focus()
                } else {
                    self.store.newChat()
                }
            },
            UIDeferredMenuElement.uncached { [weak self] done in
                guard let self else { done([]); return }
                let prefs=self.workspace.preferences.value
                let id=self.store.selected
                var choices=prefs.projectIDs.map { key in
                    UIAction(title:prefs.info(key).name,state:self.store.current.projectKey==key ? .on : .off) { [weak self] _ in self?.store.assignProject(key,to:id) }
                }
                if self.store.current.projectKey != nil {
                    choices.append(UIAction(title:"移出项目"){ [weak self] _ in self?.store.assignProject(nil,to:id) })
                }
                done(choices.isEmpty ? [] : [UIMenu(title:"移动到项目",image:UIImage(systemName:"folder"),children:choices)])
            },
            UIAction(title: "置顶或取消置顶", image: ChatIcon.pin) { [weak self] _ in
                guard let self else { return }
                self.store.togglePin(self.store.selected)
            },
        ])
        voice.addAction(UIAction { [weak self] _ in self?.placeholder("语音对话") }, for: .touchUpInside)
        composer.mic.addAction(UIAction { [weak self] _ in self?.dictate() }, for: .touchUpInside)
        composer.attachment.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                let model = self.workspace.connection?.models.first { $0.id == self.store.model }
                AttachmentMenu(canGenerate: model?.imageGeneration == true) { [weak self] option in
                    if option == "生成图像" { self?.composer.prepareImagePrompt() }
                    else { self?.chooseAttachment(option) }
                }.show(over: self.composer)
            }, for: .touchUpInside)
        history.onSwipeOpen = { [weak self] in
            guard let self else { return }
            self.workspace.dictation?.cancel()
            self.history.update(self.store)
        }
        history.action = { [weak self] event in
            guard let self else { return }
            switch event {
            case .pin(let id): self.store.togglePin(id); return
            case .shareProfile(let text):
                self.present(
                    UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
                return
            case .details(let title, let summary):
                let info = UIAlertController(title: title, message: summary, preferredStyle: .alert)
                info.addAction(UIAlertAction(title: "好", style: .default))
                self.present(info, animated: true)
                return
            case .rename(let id, let title):
                self.renameThread(id, title: title)
                return
            case .archive(let id): self.store.toggleArchive(id); return
            case .delete(let id):
                self.confirmDelete(id)
                return
            case .create: self.showTab(.home); self.store.newChat()
            case .select(let id): self.showTab(.home); self.store.select(id)
            case .navigate(let tab): self.showTab(tab)
            case .settings: self.openSettings(); return
            case .search(let archived): self.openHistorySearch(archived: archived); return
            case .placeholder(let title): self.placeholder(title); return
            case .close: break
            }
            self.history.show(false)
        }
        composer.model.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if self.effort.levels.isEmpty { self.openModelPicker() }
            else { self.toggleEffort(true) }
        }, for: .touchUpInside)
        effort.models.addAction(UIAction { [weak self] _ in self?.openModelPicker() }, for: .touchUpInside)
        effort.dismiss = { [weak self] in self?.toggleEffort(false) }
        effort.onChange = { [weak self] level in
            self?.store.effort = level
            self?.updateModelTitle()
        }
        updateModel()
    }
    private func renameThread(_ id: UUID, title: String) {
        let dialog = UIAlertController(title: "重命名", message: nil, preferredStyle: .alert)
        dialog.addTextField { $0.text = title }
        dialog.addAction(UIAlertAction(title: "取消", style: .cancel))
        dialog.addAction(
            UIAlertAction(title: "保存", style: .default) { [weak self, weak dialog] _ in
                self?.store.rename(id, to: dialog?.textFields?.first?.text ?? "")
            })
        present(dialog, animated: true)
    }

    private func confirmDelete(_ id: UUID) {
        let dialog = UIAlertController(title: "删除这条聊天？", message: "删除后无法恢复。", preferredStyle: .alert)
        dialog.addAction(UIAlertAction(title: "取消", style: .cancel))
        dialog.addAction(
            UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in self?.store.deleteThread(id) })
        present(dialog, animated: true)
    }

    private func updateModelTitle() {
        let title = NSMutableAttributedString(string: ChatPresentation.modelTitle(store.model),
                                              attributes: [.foregroundColor: Nest.icon])
        title.append(NSAttributedString(string: " " + effort.levelTitle, attributes: [.foregroundColor: UIColor.secondaryLabel]))
        let compact = NSMutableAttributedString(string: effort.isFast ? " " : "")
        compact.append(title)
        title.append(NSAttributedString(string: " "))
        // Avoid cross-fading the entire model name at every stop during a drag.
        UIView.performWithoutAnimation {
            composer.model.setImage(effort.isFast ? ChatIcon.boltSmall : nil, for: .normal)
            composer.model.setAttributedTitle(compact, for: .normal)
            effort.models.setAttributedTitle(title, for: .normal)
            composer.model.layoutIfNeeded()
            effort.models.layoutIfNeeded()
        }
    }
    var modelChoices: [HarnessModel] {
        workspace.connection?.models ?? ["6.3 Astra", "GPT-5.5", "GPT-5.4 mini", "gpt-5.1", "gpt-4o"].map {
            HarnessModel(id: $0, search: false, adjustable: $0 != "gpt-4o")
        }
    }
    var usesDefaultModel: Bool {
        followsDefaultModel ?? (store.model == modelChoices.first?.id)
    }

    func updateModel() {
        let adjustable = modelChoices.first { $0.id == store.model }?.adjustable == true
        let levels = store.model == "gpt-5.1" ? Array(EffortPanel.standardLevels.prefix(3)) : EffortPanel.standardLevels
        effort.configure(levels: adjustable ? levels : [], selection: store.effort)
        updateModelTitle()
        if !adjustable && !effort.isHidden { toggleEffort(false) }
    }

    func selectModel(_ id: String?) {
        let choices = modelChoices
        guard let target = id ?? choices.first?.id, choices.contains(where: { $0.id == target }) else { return }
        followsDefaultModel = id == nil
        store.model = target
        updateModel()
        saveSession()
    }

    private func openModelPicker() {
        guard !openingModelPicker, presentedViewController == nil else { return }
        openingModelPicker = true
        let editing = composer.editor.isFirstResponder
        let chat = store.selected
        let show = { [weak self] in
            guard let self else { return }
            self.openingModelPicker = false
            guard self.store.selected == chat, self.view.window != nil, self.presentedViewController == nil else { return }
            let sheet = ModelPickerController(options: self.modelChoices,
                                              selection: self.usesDefaultModel ? nil : self.store.model)
            sheet.onFinish = { [weak self] confirmed, id in
                guard let self, self.store.selected == chat else { return }
                if confirmed { self.selectModel(id) }
                if editing && self.view.window != nil && self.presentedViewController == nil {
                    self.composer.focus()
                }
            }
            self.composer.suspendEditingForModelSheet()
            self.present(sheet, animated: true)
        }
        if effort.isHidden { show() } else { toggleEffort(false, completion: show) }
    }

    private func toggleEffort(_ visible: Bool, completion: (() -> Void)? = nil) {
        if visible {
            guard !effort.levels.isEmpty, !openingModelPicker else { return }
            effort.isHidden = false
            view.layoutIfNeeded()
            effort.setExpanded(false, from: composer.model)
            updateTabVisibility()
        }
        UIView.animate(
            withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : (visible ? 0.25 : 0.17),
            delay: 0, options: [.curveEaseOut, .beginFromCurrentState],
            animations: {
                self.effort.setExpanded(visible, from: self.composer.model)
                self.composer.alpha = visible ? 0.30 : 1
                self.jump.alpha = visible ? 0 : 1
            }, completion: { _ in
                self.effort.isHidden = self.effort.alpha == 0
                self.updateTabVisibility()
                completion?()
            })
    }
    func placeholder(_ title: String) {
        let alert = UIAlertController(title: title, message: "此功能尚未接入。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
    func reply(_ action: ReplyAction) {
        workspace.dictation?.cancel()
        switch action {
        case .usage(let message):
            let sheet = UIHostingController(rootView: UsageScreen(model: workspace, reply: message))
            sheet.sheetPresentationController?.detents = [.medium(), .large()]
            sheet.sheetPresentationController?.prefersGrabberVisible = true
            present(sheet, animated: true)
        case .retry(let id, let search): store.retry(at: id, search: search)
        case .branch(let id): store.branch(at: id)
        case .parent(let id): if !store.active { store.select(id) }
        case .quote(let text):
            beginQuote(text)
        case .selectText(let text):
            let sheet = UIViewController()
            sheet.title = "选择文本"
            let body = UITextView()
            body.font = .preferredFont(forTextStyle: .body)
            body.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 20, right: 16)
            body.isEditable = false
            body.text = text
            sheet.view = body
            sheet.navigationItem.leftBarButtonItem = UIBarButtonItem(
                systemItem: .cancel, primaryAction: UIAction { [weak sheet] _ in sheet?.dismiss(animated: true) })
            sheet.navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "引用", primaryAction: UIAction { [weak self, weak sheet, weak body] _ in
                    guard let body else { return }
                    let selected = body.selectedTextRange.flatMap { body.text(in: $0) } ?? ""
                    let snippet = selected.isEmpty ? body.text ?? "" : selected
                    sheet?.dismiss(animated: true) { self?.beginQuote(snippet) }
                })
            present(UINavigationController(rootViewController: sheet), animated: true)
        case .share(let text):
            present(UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
        case .speak(let text):
            if speech.isSpeaking { speech.stopSpeaking(at: .immediate); return }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            speech.speak(utterance)
        }
    }
}

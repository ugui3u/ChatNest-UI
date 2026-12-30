import Accelerate
import AVFoundation
import SwiftUI

/// The input tap owns its converter. Only PCM and level samples cross queues.
final class PCMEncoder: @unchecked Sendable {
    private let converter: AVAudioConverter
    init?(_ source: AVAudioFormat) {
        guard let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24000, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: source, to: target) else { return nil }
        self.converter = converter
        converter.primeMethod = .none
    }
    func encode(_ input: AVAudioPCMBuffer) -> Data? {
        let capacity = AVAudioFrameCount(ceil(Double(input.frameLength) * 24000 / input.format.sampleRate)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
        var available = true
        var error: NSError?
        let result = converter.convert(to: output, error: &error) { _, status in
            guard available else { status.pointee = .noDataNow; return nil }
            available = false
            status.pointee = .haveData
            return input
        }
        guard result != .error, let samples = output.int16ChannelData else { return nil }
        return Data(bytes: samples.pointee, count: Int(output.frameLength) * 2)
    }
}

@MainActor final class DictationSession: ObservableObject {
    enum Phase: Equatable { case preparing, listening, finishing, ended }
    @Published private(set) var phase: Phase = .preparing
    private(set) var waveform = WaveformHistory()
    private var transcript = ""
    private var sendWhenReady = false
    var preview: ((String) -> Void)?
    var done: ((String?, Bool, String?) -> Void)?
    private let engine = AVAudioEngine()
    var connection: HarnessConnection?
    var showPartial = false
    private var socket: URLSessionWebSocketTask?
    private var upload: Task<Void, Never>?
    private var receive: Task<Void, Never>?
    private let frames = AsyncStream<Data>.makeStream(bufferingPolicy: .bufferingOldest(600))
    private var timer: Task<Void, Never>?
    private var sessionActive = false
    private var tapped = false
    private let unavailable = "云端转写中断，原草稿已保留。请检查网络后重试。"

    func start() async {
        guard phase == .preparing else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test") {
            if ProcessInfo.processInfo.arguments.contains("-delayed-meter") {
                try? await Task.sleep(for: .milliseconds(450))
                guard phase == .preparing else { return }
            }
            phase = .listening
            transcript = "今天天气怎么样？"
            if showPartial { preview?("今天天气") }
            let now = CACurrentMediaTime()
            waveform = WaveformHistory(start: now - 4)
            for (i, peak) in [0.1, 0.3, 0.15, 0, 0, 0.25, 0.95, 0.48, 0.15, 0.09].enumerated() {
                waveform.record(peak, at: now - 2.5 + Double(i) * 0.2)
            }
            return
        }
        #endif
        guard let connection, let socket = try? connection.voiceSocket() else {
            fail("请先连接已开启云端听写的小窝服务。")
            return
        }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard phase == .preparing, !Task.isCancelled else { return }
        guard granted else { fail("请在系统设置中允许 ChatNest 使用麦克风。"); return }
        // Dismissing a permission dialog can briefly leave the app inactive.
        for _ in 0..<20 where UIApplication.shared.applicationState == .inactive {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        }
        guard phase == .preparing, !Task.isCancelled else { return }
        guard UIApplication.shared.applicationState == .active else { fail("请回到前台后重试。"); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            sessionActive = true
            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                fail("没有可用的麦克风，请检查音频设备。")
                return
            }
            guard let encoder = PCMEncoder(format) else { fail("麦克风音频格式不可用。"); return }
            self.socket = socket
            Self.connect(node, format, encoder, frames.continuation) { [weak self] value in
                Task { @MainActor in
                    guard let self, self.phase == .listening else { return }
                    self.waveform.record(value, at: CACurrentMediaTime())
                }
            }
            tapped = true
            engine.prepare()
            try engine.start()
            waveform = WaveformHistory()
            phase = .listening
            stream(socket, token: connection.token)
            schedule(seconds: 55)
        } catch { fail("麦克风启动失败，请检查是否正在通话或使用其他录音应用。") }
    }

    nonisolated private static func connect(_ node: AVAudioInputNode, _ format: AVAudioFormat,
                                            _ encoder: PCMEncoder, _ frames: AsyncStream<Data>.Continuation,
                                            level: @escaping @Sendable (CGFloat) -> Void) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            guard let data = encoder.encode(buffer) else { frames.finish(); return }
            if !data.isEmpty, case .dropped = frames.yield(data) { frames.finish() }
            guard let samples = buffer.floatChannelData?.pointee, buffer.frameLength > 0 else { return }
            var rms: Float = 0
            vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
            let db = 20 * log10f(max(rms, 0.00001))
            level(CGFloat(min(1, max(0, (db + 52) / 36))))
        }
    }

    private func stream(_ socket: URLSessionWebSocketTask, token: String) {
        socket.resume()
        upload = Task { [weak self, frames = frames.stream] in
            do {
                try await socket.send(.string(token))
                var batch = Data()
                for await frame in frames {
                    try Task.checkCancellation()
                    batch.append(frame)
                    if batch.count >= 3840 {
                        try await socket.send(.data(batch))
                        batch.removeAll(keepingCapacity: true)
                    }
                }
                guard self?.phase == .finishing else { throw CancellationError() }
                if !batch.isEmpty { try await socket.send(.data(batch)) }
                try await socket.send(.string("commit"))
            } catch { if let self, !Task.isCancelled { self.fail(self.unavailable) } }
        }
        receive = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    guard let self, self.phase != .ended else { return }
                    guard case .string(let json) = message else { throw URLError(.cannotParseResponse) }
                    let event = try JSONDecoder().decode([String:String].self, from: Data(json.utf8))
                    if let final = event["final"], self.phase == .finishing {
                        self.transcript = final
                        self.complete(confirmed: true)
                        return
                    }
                    if let delta = event["partial"], self.showPartial {
                        self.transcript += delta
                        self.preview?(self.transcript)
                    }
                }
            } catch { if let self, !Task.isCancelled { self.fail(self.unavailable) } }
        }
    }

    private func schedule(seconds: Int) {
        timer?.cancel()
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self else { return }
            if self.phase == .listening { self.stop() }
            else if self.phase == .finishing { self.fail(self.unavailable) }
        }
    }

    func stop(send: Bool = false) {
        if phase == .finishing && send {
            sendWhenReady = true
            return
        }
        guard phase == .listening else { return }
        sendWhenReady = send
        phase = .finishing
        stopInput()
        if socket == nil {
            #if DEBUG
            timer = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
                self?.complete(confirmed: true)
            }
            #endif
        } else { schedule(seconds: 18) }
    }

    private func stopInput() {
        if engine.isRunning { engine.stop() }
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        frames.continuation.finish()
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
    }

    private func complete(confirmed: Bool = false) {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { fail("没有识别到文字，请重新点麦克风。"); return }
        end(text: text, send: sendWhenReady && confirmed)
    }

    private func fail(_ reason: String) { end(error: reason) }
    func cancel() { end() }

    private func end(text: String? = nil, send: Bool = false, error: String? = nil) {
        guard phase != .ended else { return }
        phase = .ended
        releaseAudio()
        let callback = done
        done = nil
        callback?(text, send, error)
    }

    private func releaseAudio() {
        timer?.cancel()
        timer = nil
        stopInput()
        upload?.cancel()
        receive?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
    }
}

/// Meter samples and display frames use the same monotonic time base. One column
/// holds a peak for 200 ms, but the whole row moves on every display refresh.
struct WaveformHistory {
    static let pitch: CGFloat = 6
    static let speed: CGFloat = 30
    private struct Slot {
        var index = Int.min
        var peak: CGFloat = 0
    }
    private var slots = Array(repeating: Slot(), count: 96)
    private let start: CFTimeInterval

    init(start: CFTimeInterval = CACurrentMediaTime()) {
        self.start = start
    }

    func position(at time: CFTimeInterval) -> (index: Int, offset: CGFloat) {
        let distance = max(0, time - start) * Self.speed
        let index = Int(distance / Self.pitch)
        return (index, distance - CGFloat(index) * Self.pitch)
    }

    mutating func record(_ level: CGFloat, at time: CFTimeInterval) {
        let index = position(at: time).index
        let i = index % slots.count
        if slots[i].index != index { slots[i] = Slot(index: index) }
        slots[i].peak = max(slots[i].peak, min(1, level))
    }

    func level(at index: Int) -> CGFloat {
        guard index >= 0 else { return 0 }
        let slot = slots[index % slots.count]
        return slot.index == index ? slot.peak : 0
    }
}

private struct Meter: UIViewRepresentable {
    @ObservedObject var session: DictationSession
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    func makeUIView(context: Context) -> MeterView { MeterView() }
    func updateUIView(_ view: MeterView, context: Context) {
        view.configure(session, reduced: reduceMotion)
    }
    static func dismantleUIView(_ view: MeterView, coordinator: ()) { view.stop() }
}

private final class MeterView: UIView {
    private weak var session: DictationSession?
    private var link: CADisplayLink?
    private var time = CACurrentMediaTime()
    private var reduced = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ session: DictationSession, reduced: Bool) {
        self.session = session
        self.reduced = reduced
        updateClock()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateClock()
    }

    private func updateClock() {
        guard let window, session?.phase == .listening else { stop(); return }
        let maximum = Float(window.screen.maximumFramesPerSecond)
        let rate: Float = reduced ? 5 : maximum
        let clock = link ?? CADisplayLink(target: self, selector: #selector(frameTick(_:)))
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, rate), maximum: rate, preferred: rate)
        if link == nil {
            link = clock
            clock.add(to: .main, forMode: .common)
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func frameTick(_ clock: CADisplayLink) {
        guard session?.phase == .listening else { stop(); return }
        time = clock.targetTimestamp
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let session, let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
        let position = session.waveform.position(at: time)
        let ink = UIColor.label.resolvedColor(with: traitCollection).cgColor
        context.setStrokeColor(ink)
        context.setLineWidth(3)
        context.setLineCap(.round)
        let offset = reduced ? WaveformHistory.pitch / 2 : position.offset
        for age in 0...Int(ceil(bounds.width / WaveformHistory.pitch)) {
            let x = bounds.width - offset - CGFloat(age) * WaveformHistory.pitch
            let length = max(0.01, 25 * session.waveform.level(at: position.index - age))
            // Light dots are the empty history. The darker front follows the
            // first recorded sample, including silence, all the way to the left.
            context.setAlpha(age <= position.index && session.phase != .preparing ? 0.55 : 0.22)
            context.move(to: CGPoint(x: x, y: bounds.midY - length / 2))
            context.addLine(to: CGPoint(x: x, y: bounds.midY + length / 2))
            context.strokePath()
        }
    }
}

private struct TranscriptionRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinning = false

    var body: some View {
        Circle()
            .stroke(AngularGradient(colors: [.clear, .primary.opacity(0.46)], center: .center), lineWidth: 2)
            .frame(width: 16, height: 16)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .onAppear {
                if !reduceMotion {
                    withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) { spinning = true }
                }
            }
    }
}

struct DictationBar: View {
    @ObservedObject var session: DictationSession
    let accent: ChatAccent
    var rotatingPlus = false
    private let fill = Color(uiColor: Nest.ink).opacity(0.06)

    var body: some View {
        HStack(spacing: 0) {
            Button { session.cancel() } label: {
                Image(uiImage: UIImage(resource: .sdkXCrossed)).renderingMode(.template).opacity(rotatingPlus ? 0 : 1)
                    .frame(width: 32, height: 32).background(fill, in: Circle())
                    .frame(width: 46, height: 46).contentShape(Rectangle())
            }.accessibilityIdentifier("dictationCancel").accessibilityLabel("取消听写")
            Meter(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 6).accessibilityHidden(true)
            Button { session.stop() } label: {
                Group {
                    if session.phase == .listening || session.phase == .ended {
                        Image(uiImage: ChatIcon.stop).renderingMode(.template)
                    } else {
                        TranscriptionRing()
                    }
                }.frame(width: 32, height: 32).background(fill, in: Circle())
                    .frame(width: 44, height: 46).contentShape(Rectangle())
            }
            .allowsHitTesting(session.phase == .listening)
            .accessibilityLabel(session.phase == .listening ? "停止听写" : "正在转写")
            .accessibilityIdentifier("dictationStop")
            Button { session.stop(send: true) } label: {
                Image(uiImage: ChatIcon.send).renderingMode(.template).chatSendButton(accent)
            }
            .disabled(session.phase == .preparing)
            .accessibilityLabel("转写并发送").accessibilityIdentifier("dictationSend")
        }
        .frame(height: 46)
        .foregroundStyle(Color(uiColor: Nest.ink)).buttonStyle(.plain)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            session.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
            session.stop()
        }
    }
}

extension ChatController {
    func dictate() {
        guard presentedViewController == nil, workspace.dictation == nil,
              composer.editor.markedTextRange == nil else { return }
        let tab = workspace.tab
        let thread = store.selected
        let session = DictationSession()
        session.connection = workspace.connection
        session.showPartial = tab == .home && !composer.draftText.isEmpty
        speech.stopSpeaking(at: .immediate)
        session.done = { [weak self, weak session] text, send, error in
            guard let self, self.workspace.dictation === session else { return }
            self.workspace.dictation = nil
            self.voice.isEnabled = true
            if tab == .home {
                if let text, self.workspace.tab == tab, self.store.selected == thread {
                    // Commit before releasing the preview so a new draft never collapses for one frame.
                    self.composer.appendDictation(text, focusAfter: false)
                }
                self.composer.showDictation(nil)
            }
            guard self.workspace.tab == tab else { return }
            if let error, self.presentedViewController == nil {
                let alert = UIAlertController(title: "暂时无法听写", message: error, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "好", style: .default))
                self.present(alert, animated: true)
                return
            }
            guard let text else { return }
            switch tab {
            case .home:
                guard self.store.selected == thread else { return }
                if send && !self.store.active { self.composer.onSend?(self.composer.draftText) }
            case .kernel:
                self.workspace.draft += text
                if send { self.workspace.send() }
            case .tools:
                self.workspace.query += text
            }
        }
        workspace.dictation = session
        voice.isEnabled = false
        if tab == .home { composer.showDictation(session) }
        Task { await session.start() }
    }
}

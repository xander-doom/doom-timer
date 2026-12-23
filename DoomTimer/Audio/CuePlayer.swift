import AVFoundation
import UIKit
import DoomTimerCore
import os

private let log = Logger(subsystem: "com.doomtimer.DoomTimer", category: "audio")

/// What a workout's cues should sound like. Read from settings when a workout starts.
struct CueConfig {
    var mode: SoundMode
    var duckMusic: Bool
    /// 0...2. 2 plays cues at full scale (as loud as they can go without distorting); 1 is half of that.
    var volume: Double
    /// Voice identifier for Voice mode; empty picks the best installed voice.
    var voice: String

    static func from(_ s: TimerSettings) -> CueConfig {
        CueConfig(mode: s.sound, duckMusic: s.duckMusic, volume: s.cueVolume, voice: s.voice)
    }
}

/// Plays timer cues and keeps the app alive in the background.
///
/// In the sound modes a silent buffer loops while a workout is running, so iOS treats the app as playing audio and
/// keeps it running between cues while the phone is locked. Muted and Haptic modes make no sound in the background,
/// so they don't touch audio at all: iOS suspends the app when it's closed, the Live Activity keeps counting on its
/// own, and the timer catches up from the clock when the app comes back. Cue tones are synthesized, and voice cues are rendered from the system voice into
/// buffers when a workout starts, so every cue plays through the same engine, volume and ducking.
///
/// All AVAudioSession and AVAudioEngine work runs on one private serial queue: switching the session in and out of
/// ducking blocks for a noticeable moment, and doing that on the main thread froze the UI. State marked
/// "queue only" is touched only on `q`. Public methods are called from the main thread and never wait on `q`.
///
/// Nothing touches the audio hardware until a workout (or a settings preview) starts, and the session always mixes
/// with other audio, so opening the app never pauses the user's music.
final class CuePlayer: @unchecked Sendable {
    private let q = DispatchQueue(label: "com.doomtimer.audio", qos: .userInteractive)

    // Queue only
    private var engine: AVAudioEngine?
    private let silence = AVAudioPlayerNode()
    private let cues = AVAudioPlayerNode()
    private var speech: AVSpeechSynthesizer?
    private lazy var renderer = AVSpeechSynthesizer()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    /// Rendered voice cues, keyed by phrase, for the voice they were rendered with.
    private var voiceBuffers: [String: AVAudioPCMBuffer] = [:]
    private var renderedVoiceID: String?
    private var workoutActive = false
    private var previewing = false
    private var previewEnd: DispatchWorkItem?
    private var isDucked = false
    private var unduckWork: DispatchWorkItem?
    private var config = CueConfig(mode: .beep, duckMusic: true, volume: 1, voice: "")

    // Main thread only
    private var mainMode: SoundMode = .beep

    init() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.q.async { self?.recover(reason: "interruption ended") }
        }
        nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.q.async {
                // The old engine is dead after a reset; build a new one on demand.
                self?.engine = nil
                self?.recover(reason: "media services reset")
            }
        }
    }

    // MARK: Lifecycle

    /// Acquire audio for a running workout. `ducked` starts the session already ducking other audio, so a cue that
    /// plays straight away doesn't wait on a mode switch. Safe to call when already active.
    @MainActor
    func start(_ config: CueConfig, ducked: Bool) {
        mainMode = config.mode
        q.async { [self] in
            self.config = config
            endPreview()
            guard config.mode.usesAudio else { return }
            let wasActive = workoutActive
            workoutActive = true
            if !wasActive {
                let duck = config.duckMusic && ducked
                configureSession(ducking: duck)
                isDucked = duck
                if duck { scheduleUnduck(after: Self.startHold) }
            }
            startEngineIfNeeded()
            if config.mode == .voice { renderVoiceIfNeeded() }
        }
    }

    /// Release audio so iOS can suspend the app. Used when the workout stops, finishes or is paused.
    @MainActor
    func stop() {
        q.async { [self] in
            guard workoutActive else { return }
            workoutActive = false
            release()
            log.debug("audio released")
        }
    }

    /// Duck other audio ahead of a cue that's about to play, so the cue itself isn't delayed by the switch.
    func prepareForCue() {
        q.async { [self] in
            guard workoutActive, config.duckMusic else { return }
            duckAround(seconds: 0, hold: Self.holdAfterCue)
        }
    }

    /// Play a sample cue from Settings so the volume or voice can be judged. Does nothing during a workout.
    @MainActor
    func preview(_ config: CueConfig) {
        if config.mode == .haptic {
            haptic(.count(3))
            return
        }
        guard config.mode != .muted else { return }
        q.async { [self] in
            guard !workoutActive else { return }
            self.config = config
            if !previewing {
                previewing = true
                configureSession(ducking: false)
            }
            startEngineIfNeeded()
            switch config.mode {
            case .voice:
                speakFallback("3, 2, 1, Go")
            case .ding:
                playBuffer("bellHigh", hold: 0)
            default:
                playBuffer("goHigh", hold: 0)
            }
            previewEnd?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.endPreview() }
            previewEnd = work
            q.asyncAfter(deadline: .now() + (config.mode == .voice ? 3 : 2), execute: work)
        }
    }

    private func endPreview() {
        previewEnd?.cancel()
        previewEnd = nil
        guard previewing else { return }
        previewing = false
        if !workoutActive { release() }
    }

    private func release() {
        unduckWork?.cancel()
        unduckWork = nil
        isDucked = false
        speech?.stopSpeaking(at: .immediate)
        silence.stop()
        cues.stop()
        engine?.stop()
        attempt("deactivate session") { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    // MARK: Cues

    @MainActor
    func play(_ kind: CueKind) {
        switch mainMode {
        case .muted:
            return
        case .haptic:
            // Haptics only fire while the app is open, which is the only time this mode runs.
            haptic(kind)
            return
        default:
            break
        }
        q.async { [self] in playOnQueue(kind) }
    }

    /// How long other audio stays lowered after a cue ends. Any cue inside the window extends it, so a 1-second
    /// countdown holds the duck from "3" through to the final beep, which then lets the music back quickly.
    private static let holdAfterCue = 1.5
    private static let holdAfterFinalBeep = 0.5
    /// Lowered for about this long when a workout starts (its opening tone plus holdAfterFinalBeep lands at the same point).
    private static let startHold = 1.0

    private func playOnQueue(_ kind: CueKind) {
        guard workoutActive else { return }
        var hold = Self.holdAfterCue
        if case .transition = kind { hold = Self.holdAfterFinalBeep }
        switch config.mode {
        case .muted, .haptic:
            return
        case .beep:
            switch kind {
            case .count: playBuffer("beep", hold: hold)
            case .transition(let next): playBuffer(next == nil ? "finish" : (next == .work ? "goHigh" : "goLow"), hold: hold)
            case .fifteenSeconds: playBuffer("double", hold: hold)
            case .halfway: playBuffer("halfway", hold: hold)
            }
        case .ding:
            switch kind {
            case .count: playBuffer("tick", hold: hold)
            case .transition(let next): playBuffer(next == nil ? "bellFinish" : (next == .work ? "bellHigh" : "bellLow"), hold: hold)
            case .fifteenSeconds: playBuffer("tickDouble", hold: hold)
            case .halfway: playBuffer("chime", hold: hold)
            }
        case .voice:
            say(Self.phrase(for: kind), hold: hold)
        }
    }

    private static func phrase(for kind: CueKind) -> String {
        switch kind {
        case .count(let n): return "\(n)"
        case .transition(let next): return word(for: next)
        case .fifteenSeconds: return "15 seconds"
        case .halfway: return "Halfway"
        }
    }

    private static func word(for phase: Phase?) -> String {
        switch phase {
        case nil: return "Done"
        case .work: return "Go"
        case .rest: return "Rest"
        case .setBreak: return "Set break"
        case .switchSides: return "Switch"
        case .warmup: return "Warm up"
        case .cooldown: return "Cool down"
        }
    }

    private static let allPhrases: [String] =
        ["1", "2", "3", "15 seconds", "Halfway"] + ([nil] + Phase.allCases.map { Optional($0) }).map { word(for: $0) }

    private func playBuffer(_ name: String, hold: Double) {
        ensureBuffers()
        guard let b = buffers[name] ?? voiceBuffers[name] else { return }
        play(b, hold: hold)
    }

    private func play(_ b: AVAudioPCMBuffer, hold: Double) {
        duckAround(seconds: Double(b.frameLength) / format.sampleRate, hold: hold)
        startEngineIfNeeded()
        // Never call play() on a node whose engine is stopped: that raises an exception.
        guard let engine, engine.isRunning else {
            log.error("cue dropped: engine not running")
            return
        }
        cues.volume = Float(max(0, min(2, config.volume)) / 2)
        cues.scheduleBuffer(b, at: nil, options: .interrupts)
        if !cues.isPlaying { cues.play() }
    }

    private func say(_ text: String, hold: Double) {
        if let b = voiceBuffers[text] {
            play(b, hold: hold)
        } else {
            // Not rendered (yet): speak it live instead.
            duckAround(seconds: 0.9, hold: hold)
            startEngineIfNeeded()
            speakFallback(text)
        }
    }

    private func speakFallback(_ text: String) {
        let synth = speech ?? AVSpeechSynthesizer()
        speech = synth
        let u = AVSpeechUtterance(string: text)
        u.voice = VoiceCatalog.voice(for: config.voice)
        u.rate = 0.55
        u.volume = Float(max(0, min(2, config.volume)) / 2)
        synth.stopSpeaking(at: .immediate)
        synth.speak(u)
    }

    @MainActor
    private func haptic(_ kind: CueKind) {
        switch kind {
        case .count:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .transition(let next):
            let g = UINotificationFeedbackGenerator()
            g.notificationOccurred(next == nil ? .success : (next == .work ? .warning : .success))
        case .fifteenSeconds, .halfway:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
    }

    // MARK: Voice rendering (queue only)

    /// Render every voice cue into a buffer, one phrase at a time. Until a phrase is ready it's spoken live.
    private func renderVoiceIfNeeded() {
        guard let voice = VoiceCatalog.voice(for: config.voice) else { return }
        guard renderedVoiceID != voice.identifier else { return }
        renderedVoiceID = voice.identifier
        voiceBuffers = [:]
        renderPhrases(Self.allPhrases, voice: voice)
    }

    private func renderPhrases(_ remaining: [String], voice: AVSpeechSynthesisVoice) {
        guard let text = remaining.first, renderedVoiceID == voice.identifier else { return }
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = 0.55
        var chunks: [AVAudioPCMBuffer] = []
        var finished = false
        renderer.write(u) { [weak self] buffer in
            guard let self else { return }
            let pcm = buffer as? AVAudioPCMBuffer
            self.q.async {
                guard !finished else { return }
                if let pcm, pcm.frameLength > 0 {
                    // write() may reuse its buffer, so keep a copy.
                    if let copy = Self.copy(pcm) { chunks.append(copy) }
                    return
                }
                // A zero-length buffer marks the end of the utterance.
                finished = true
                if let b = self.convertSpeech(chunks) {
                    self.voiceBuffers[text] = b
                } else {
                    log.error("voice cue could not be rendered; it will be spoken live")
                }
                self.renderPhrases(Array(remaining.dropFirst()), voice: voice)
            }
        }
    }

    /// Join the synthesizer's chunks, convert to the engine's format, trim the silence around the words and normalize,
    /// so voice cues start on time and match the tones' loudness.
    private func convertSpeech(_ chunks: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let first = chunks.first else { return nil }
        let inFormat = first.format
        let total = chunks.reduce(0) { $0 + $1.frameLength }
        guard total > 0, let joined = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: total),
              let converter = AVAudioConverter(from: inFormat, to: format) else { return nil }
        let bytesPerFrame = Int(inFormat.streamDescription.pointee.mBytesPerFrame)
        var offset = 0
        for c in chunks {
            let src = c.audioBufferList.pointee.mBuffers
            let dst = joined.mutableAudioBufferList.pointee.mBuffers
            guard let s = src.mData, let d = dst.mData else { return nil }
            memcpy(d.advanced(by: offset * bytesPerFrame), s, Int(c.frameLength) * bytesPerFrame)
            offset += Int(c.frameLength)
        }
        joined.frameLength = total

        let capacity = AVAudioFrameCount(Double(total) * format.sampleRate / inFormat.sampleRate) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return joined
        }
        if let error {
            log.error("voice conversion failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return trimmedAndNormalized(out)
    }

    private static func copy(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let out = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength) else { return nil }
        out.frameLength = b.frameLength
        let src = b.audioBufferList.pointee.mBuffers
        let dst = out.mutableAudioBufferList.pointee.mBuffers
        guard let s = src.mData, let d = dst.mData else { return nil }
        memcpy(d, s, Int(min(src.mDataByteSize, dst.mDataByteSize)))
        return out
    }

    private func trimmedAndNormalized(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let n = Int(b.frameLength)
        guard n > 0, let ch = b.floatChannelData?[0] else { return nil }
        var peak: Float = 0
        for i in 0..<n { peak = max(peak, abs(ch[i])) }
        guard peak > 0 else { return nil }
        let threshold = peak * 0.02
        var start = 0, end = n - 1
        while start < n && abs(ch[start]) < threshold { start += 1 }
        while end > start && abs(ch[end]) < threshold { end -= 1 }
        start = max(0, start - Int(0.005 * format.sampleRate))
        end = min(n - 1, end + Int(0.03 * format.sampleRate))
        let len = end - start + 1
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(len)) else { return nil }
        out.frameLength = AVAudioFrameCount(len)
        let gain = Self.fullScale / peak
        for i in 0..<len { out.floatChannelData![0][i] = ch[start + i] * gain }
        return out
    }

    // MARK: Session (queue only)

    private func configureSession(ducking: Bool) {
        let t0 = CFAbsoluteTimeGetCurrent()
        var opts: AVAudioSession.CategoryOptions = [.mixWithOthers]
        if ducking { opts.insert(.duckOthers) }
        let s = AVAudioSession.sharedInstance()
        attempt("set category (ducking: \(ducking))") { try s.setCategory(.playback, mode: .default, options: opts) }
        attempt("activate session") { try s.setActive(true) }
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        log.debug("session configured (ducking: \(ducking)) in \(ms) ms")
    }

    /// Lower other apps' music while cues play. Holding .duckOthers all workout would duck music the whole time, so
    /// the duck is held across a run of cues and released `hold` seconds after the last one ends. Releasing needs a
    /// brief session deactivation, which means pausing the engine for a moment.
    private func duckAround(seconds: Double, hold: Double) {
        guard config.duckMusic, workoutActive else { return }
        unduckWork?.cancel()
        if !isDucked {
            configureSession(ducking: true)
            isDucked = true
        }
        scheduleUnduck(after: seconds + hold)
    }

    private func scheduleUnduck(after delay: Double) {
        unduckWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.unduck() }
        unduckWork = work
        q.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func unduck() {
        guard isDucked, workoutActive else { return }
        if speech?.isSpeaking == true {
            scheduleUnduck(after: Self.holdAfterFinalBeep)
            return
        }
        let t0 = CFAbsoluteTimeGetCurrent()
        engine?.pause()
        attempt("deactivate to unduck") { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        configureSession(ducking: false)
        isDucked = false
        startEngineIfNeeded()
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        log.debug("unducked in \(ms) ms")
    }

    /// Build the engine on first use rather than at launch, so the app doesn't touch audio until it needs to.
    private func ensureEngine() -> AVAudioEngine {
        if let engine { return engine }
        let e = AVAudioEngine()
        e.attach(silence)
        e.attach(cues)
        e.connect(silence, to: e.mainMixerNode, format: format)
        e.connect(cues, to: e.mainMixerNode, format: format)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in
            // iOS stops the engine itself when the route changes (earbuds, calls, Siri).
            self?.q.async { self?.recover(reason: "engine configuration change") }
        }
        engine = e
        return e
    }

    private func startEngineIfNeeded() {
        guard workoutActive || previewing else { return }
        ensureBuffers()
        let engine = ensureEngine()
        guard !engine.isRunning else { return }
        do {
            try engine.start()
            if let silent = buffers["silence"], !silence.isPlaying {
                silence.scheduleBuffer(silent, at: nil, options: .loops)
                silence.play()
            } else if !silence.isPlaying {
                silence.play()
            }
            log.debug("audio engine started")
        } catch {
            log.error("audio engine failed to start: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func recover(reason: String) {
        guard workoutActive else { return }
        log.info("recovering audio: \(reason, privacy: .public)")
        configureSession(ducking: isDucked)
        startEngineIfNeeded()
    }

    private func attempt(_ what: String, _ body: () throws -> Void) {
        do { try body() } catch {
            log.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Synthesis (queue only)

    /// Every cue is normalized to this peak, so the volume slider's 200% is the loudest a cue can play cleanly and
    /// 100% (the default) is half of it.
    private static let fullScale: Float = 0.98

    private func ensureBuffers() {
        guard buffers.isEmpty else { return }
        var b: [String: AVAudioPCMBuffer] = [:]
        b["beep"] = tone([880], duration: 0.14)
        b["goHigh"] = tone([1320], duration: 0.5)
        b["goLow"] = tone([660], duration: 0.5)
        b["double"] = concat([tone([1000], duration: 0.09), make(duration: 0.08) { _ in 0 }, tone([1000], duration: 0.09)])
        b["halfway"] = concat([tone([660], duration: 0.12), tone([990], duration: 0.16)])
        b["finish"] = concat([tone([1320], duration: 0.16), make(duration: 0.07) { _ in 0 },
                              tone([1320], duration: 0.16), make(duration: 0.07) { _ in 0 },
                              tone([1760], duration: 0.6)])
        b["tick"] = click(freq: 2400)
        b["tickDouble"] = concat([click(freq: 3000), make(duration: 0.09) { _ in 0 }, click(freq: 3000)])
        b["chime"] = concat([bell(base: 1318, duration: 0.18), bell(base: 1760, duration: 0.9)])
        b["bellHigh"] = bell(base: 1046, duration: 1.6)
        b["bellLow"] = bell(base: 698, duration: 1.6)
        b["bellFinish"] = concat([bell(base: 1046, duration: 0.35), bell(base: 1318, duration: 0.35), bell(base: 1568, duration: 1.8)])
        for v in b.values { normalize(v) }
        b["silence"] = make(duration: 1.0) { _ in 0 }
        buffers = b
    }

    private func normalize(_ b: AVAudioPCMBuffer) {
        let ch = b.floatChannelData![0]
        var peak: Float = 0
        for i in 0..<Int(b.frameLength) { peak = max(peak, abs(ch[i])) }
        guard peak > 0 else { return }
        let g = Self.fullScale / peak
        for i in 0..<Int(b.frameLength) { ch[i] *= g }
    }


    private func make(duration: Double, _ sample: (Double) -> Float) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(duration * format.sampleRate)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        let ch = b.floatChannelData![0]
        for i in 0..<Int(n) { ch[i] = sample(Double(i) / format.sampleRate) }
        return b
    }

    private func tone(_ freqs: [Double], duration: Double) -> AVAudioPCMBuffer {
        make(duration: duration) { t in
            let attack = min(1, t / 0.005), release = min(1, (duration - t) / 0.02)
            let env = Float(max(0, min(attack, release)))
            let v = freqs.reduce(0.0) { $0 + sin(2 * .pi * $1 * t) } / Double(freqs.count)
            return Float(v) * env
        }
    }

    private func bell(base: Double, duration: Double) -> AVAudioPCMBuffer {
        make(duration: duration) { t in
            let partials: [(Double, Double, Double)] = [(1, 1, 2.2), (2.76, 0.45, 3.5), (5.4, 0.25, 5), (8.9, 0.12, 7)]
            var v = 0.0
            for (ratio, a, decay) in partials { v += a * exp(-decay * t) * sin(2 * .pi * base * ratio * t) }
            let attack = min(1, t / 0.003)
            let release = min(1, (duration - t) / 0.02)
            return Float(v * attack * max(0, release))
        }
    }

    private func click(freq: Double) -> AVAudioPCMBuffer {
        make(duration: 0.04) { t in
            Float(sin(2 * .pi * freq * t) * exp(-t * 140))
        }
    }

    private func concat(_ parts: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer {
        let total = parts.reduce(0) { $0 + $1.frameLength }
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: total)!
        b.frameLength = total
        var offset = 0
        for p in parts {
            let n = Int(p.frameLength)
            b.floatChannelData![0].advanced(by: offset).update(from: p.floatChannelData![0], count: n)
            offset += n
        }
        return b
    }
}

/// The system voices offered for Voice mode, best first.
enum VoiceCatalog {
    struct Entry: Identifiable, Hashable {
        var id: String
        var name: String
        var detail: String
    }

    /// Voices in the user's language, excluding novelty voices, sorted Premium → Enhanced → Default.
    static func voices() -> [AVSpeechSynthesisVoice] {
        let lang = Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "en"
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(lang) && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .sorted { a, b in
                if a.quality.rawValue != b.quality.rawValue { return a.quality.rawValue > b.quality.rawValue }
                if rank(a) != rank(b) { return rank(a) > rank(b) }
                // Prefer the user's exact region (e.g. en-US) before other accents.
                let region = Locale.preferredLanguages.first ?? ""
                if (a.language == region) != (b.language == region) { return a.language == region }
                return a.name < b.name
            }
    }

    /// Apple's current voices first; the old Mac-era voices (Fred, Albert…) and Eloquence voices sound robotic.
    private static func rank(_ v: AVSpeechSynthesisVoice) -> Int {
        if v.identifier.hasPrefix("com.apple.voice.") || v.identifier.hasPrefix("com.apple.ttsbundle.") { return 2 }
        if v.identifier.hasPrefix("com.apple.eloquence.") { return 0 }
        if v.identifier.hasPrefix("com.apple.speech.synthesis.voice.") { return 0 }
        return 1
    }

    static func entries() -> [Entry] {
        voices().map { v in
            let q: String
            switch v.quality {
            case .premium: q = "Premium"
            case .enhanced: q = "Enhanced"
            default: q = "Default"
            }
            let region = Locale.current.localizedString(forIdentifier: v.language) ?? v.language
            return Entry(id: v.identifier, name: v.name, detail: "\(q) · \(region)")
        }
    }

    /// The chosen voice if it's still installed, otherwise the best one available.
    static func voice(for identifier: String) -> AVSpeechSynthesisVoice? {
        if !identifier.isEmpty, let v = AVSpeechSynthesisVoice(identifier: identifier) { return v }
        return voices().first ?? AVSpeechSynthesisVoice(language: nil)
    }
}

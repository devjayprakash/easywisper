import Foundation
import AppKit
import Combine

/// The central controller. Owns the recorder, hotkey, transcription service and settings,
/// and drives the hold-to-record → transcribe → paste pipeline. Observed by the UI.
@MainActor
final class AppState: ObservableObject {

    static let shared = AppState()

    enum Status: Equatable {
        case idle
        case recording
        case transcribing
    }

    // MARK: Published UI state

    @Published private(set) var status: Status = .idle
    @Published private(set) var lastTranscript: String = ""
    @Published var errorMessage: String?

    @Published private(set) var micAuthorized = false
    @Published private(set) var inputMonitoringAuthorized = false
    @Published private(set) var accessibilityAuthorized = false

    @Published private(set) var availableInputDevices: [AudioInputDevice] = []

    // MARK: Settings (persisted)

    @Published var selectedModelID: String {
        didSet { defaults.set(selectedModelID, forKey: Keys.model); Task { await loadSelectedModel() } }
    }
    @Published var hotkeyID: Int {
        didSet { defaults.set(hotkeyID, forKey: Keys.hotkey); applyHotkey() }
    }
    @Published var languageCode: String {
        didSet { defaults.set(languageCode, forKey: Keys.language) }
    }
    @Published var autoPaste: Bool {
        didSet { defaults.set(autoPaste, forKey: Keys.autoPaste) }
    }
    @Published var translateToEnglish: Bool {
        didSet { defaults.set(translateToEnglish, forKey: Keys.translate) }
    }
    @Published var inputDeviceUID: String {
        didSet { defaults.set(inputDeviceUID, forKey: Keys.device); applyInputDevice() }
    }

    // MARK: Collaborators

    let modelManager = ModelManager()
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyManager()
    private let service = TranscriptionService()
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let model = "selectedModelID"
        static let hotkey = "hotkeyID"
        static let language = "languageCode"
        static let autoPaste = "autoPaste"
        static let translate = "translateToEnglish"
        static let device = "inputDeviceUID"
    }

    private init() {
        selectedModelID = defaults.string(forKey: Keys.model) ?? "base.en"
        hotkeyID = defaults.object(forKey: Keys.hotkey) as? Int ?? 0
        languageCode = defaults.string(forKey: Keys.language) ?? WhisperLanguage.auto.rawValue
        autoPaste = defaults.object(forKey: Keys.autoPaste) as? Bool ?? true
        translateToEnglish = defaults.bool(forKey: Keys.translate)
        inputDeviceUID = defaults.string(forKey: Keys.device) ?? ""
    }

    // MARK: - Lifecycle

    func bootstrap() {
        hotkey.onPress = { [weak self] in self?.handlePress() }
        hotkey.onRelease = { [weak self] in self?.handleRelease() }
        applyHotkey()
        refreshPermissions()
        refreshInputDevices()
        applyInputDevice()

        if inputMonitoringAuthorized {
            _ = hotkey.start()
        }
        Task { await loadSelectedModel() }
    }

    // MARK: - Permissions

    func refreshPermissions() {
        micAuthorized = Permissions.microphoneAuthorized
        inputMonitoringAuthorized = Permissions.inputMonitoringAuthorized
        accessibilityAuthorized = Permissions.accessibilityAuthorized
    }

    func requestMicrophone() {
        Task {
            _ = await Permissions.requestMicrophone()
            refreshPermissions()
        }
    }

    func requestInputMonitoring() {
        Permissions.requestInputMonitoring()
        // The tap can only be created once granted; re-check shortly and (re)start.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshPermissions()
            if self?.inputMonitoringAuthorized == true { self?.hotkey.restart() }
        }
    }

    func requestAccessibility() {
        _ = Permissions.requestAccessibility(prompt: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshPermissions()
        }
    }

    // MARK: - Models

    var selectedModel: ModelManager.Model? {
        modelManager.model(withID: selectedModelID)
    }

    var isSelectedModelReady: Bool {
        guard let model = selectedModel else { return false }
        return modelManager.isDownloaded(model)
    }

    private func loadSelectedModel() async {
        guard let model = selectedModel, modelManager.isDownloaded(model) else {
            await service.unload()
            return
        }
        do {
            try await service.loadModel(at: modelManager.localURL(for: model))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func downloadSelectedModel() {
        guard let model = selectedModel else { return }
        Task {
            await modelManager.download(model)
            await loadSelectedModel()
        }
    }

    func download(_ model: ModelManager.Model) {
        Task {
            await modelManager.download(model)
            if model.id == selectedModelID { await loadSelectedModel() }
        }
    }

    // MARK: - Input devices

    func refreshInputDevices() {
        availableInputDevices = AudioDevices.inputDevices()
    }

    private func applyInputDevice() {
        if inputDeviceUID.isEmpty {
            recorder.inputDeviceID = nil
        } else {
            recorder.inputDeviceID = AudioDevices.deviceID(forUID: inputDeviceUID)
        }
    }

    // MARK: - Hotkey

    var currentHotkey: HotkeyManager.HotKey {
        HotkeyManager.presets.first { $0.id == hotkeyID } ?? HotkeyManager.presets[0]
    }

    private func applyHotkey() {
        hotkey.hotKey = currentHotkey
        if hotkey.isRunning { hotkey.restart() }
    }

    // MARK: - Recording pipeline

    /// Click-to-record toggle used by the menu UI.
    func toggleRecording() {
        switch status {
        case .idle: handlePress()
        case .recording: handleRelease()
        case .transcribing: break
        }
    }

    private func handlePress() {
        guard status == .idle else { return }
        errorMessage = nil

        guard isSelectedModelReady else {
            errorMessage = "Download and select a model first."
            return
        }
        guard Permissions.microphoneAuthorized else {
            requestMicrophone()
            errorMessage = "Microphone access is required."
            return
        }

        do {
            try recorder.start()
            status = .recording
            NSSound(named: NSSound.Name("Tink"))?.play()
        } catch {
            errorMessage = error.localizedDescription
            status = .idle
        }
    }

    private func handleRelease() {
        guard status == .recording else { return }
        let frames = recorder.stop()

        // Ignore accidental taps that are too short to contain speech.
        guard frames.count > 16_000 / 4 else {   // < ~0.25s
            status = .idle
            return
        }

        status = .transcribing
        let code = languageCode
        let translate = translateToEnglish

        Task {
            do {
                let text = try await service.transcribe(
                    frames: frames, languageCode: code, translateToEnglish: translate)
                await MainActor.run { self.finishTranscription(text) }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.status = .idle
                }
            }
        }
    }

    private func finishTranscription(_ text: String) {
        status = .idle
        guard !text.isEmpty else { return }
        lastTranscript = text

        if autoPaste && Permissions.accessibilityAuthorized {
            TextInjector.paste(text)
        } else {
            TextInjector.copyToClipboard(text)
            if autoPaste && !Permissions.accessibilityAuthorized {
                errorMessage = "Copied to clipboard — grant Accessibility to auto-paste."
            }
        }
    }

    // MARK: - Derived UI

    var menuBarSymbol: String {
        switch status {
        case .idle: return "mic"
        case .recording: return "mic.fill"
        case .transcribing: return "waveform"
        }
    }

    var statusText: String {
        switch status {
        case .idle: return isSelectedModelReady ? "Ready" : "No model"
        case .recording: return "Recording… (release \(currentHotkey.name))"
        case .transcribing: return "Transcribing…"
        }
    }
}

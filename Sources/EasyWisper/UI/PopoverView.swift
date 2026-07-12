import SwiftUI
import SwiftWhisper

struct PopoverView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var models: ModelManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            recordButton

            if !state.lastTranscript.isEmpty {
                transcriptPreview
            }
            if let error = state.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            modelSection
            Divider()
            settingsSection

            if needsPermissions {
                Divider()
                permissionsSection
            }

            Divider()
            footer
        }
        .padding(14)
        .frame(width: 320)
        .onAppear {
            state.refreshPermissions()
            state.refreshInputDevices()
            models.refresh()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Image(systemName: state.menuBarSymbol)
                .foregroundStyle(statusColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("EasyWisper").font(.headline)
                Text(state.statusText).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Circle().fill(statusColor).frame(width: 9, height: 9)
        }
    }

    private var statusColor: Color {
        switch state.status {
        case .idle: return state.isSelectedModelReady ? .green : .secondary
        case .recording: return .red
        case .transcribing: return .blue
        }
    }

    // MARK: Record button

    private var recordButton: some View {
        Button(action: { state.toggleRecording() }) {
            HStack {
                Image(systemName: state.status == .recording ? "stop.circle.fill" : "record.circle")
                Text(recordLabel)
                Spacer()
            }
            .padding(.vertical, 6).padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .disabled(state.status == .transcribing || !state.isSelectedModelReady)
        .help("Or hold \(state.currentHotkey.name) anywhere to dictate.")
    }

    private var recordLabel: String {
        switch state.status {
        case .idle: return "Record  (hold \(state.currentHotkey.name))"
        case .recording: return "Stop & transcribe"
        case .transcribing: return "Transcribing…"
        }
    }

    // MARK: Transcript preview

    private var transcriptPreview: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Last transcript").font(.caption2).foregroundStyle(.secondary)
            ScrollView {
                Text(state.lastTranscript)
                    .font(.caption)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 70)
            Button("Copy") { TextInjector.copyToClipboard(state.lastTranscript) }
                .font(.caption).buttonStyle(.link)
        }
    }

    // MARK: Model section

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Model").font(.caption).foregroundStyle(.secondary)
            Picker("", selection: $state.selectedModelID) {
                ForEach(ModelManager.catalog) { model in
                    Text(modelLabel(model)).tag(model.id)
                }
            }
            .labelsHidden()

            if let model = state.selectedModel {
                if let progress = models.downloadProgress[model.id] {
                    ProgressView(value: progress) {
                        Text("Downloading \(model.name)… \(Int(progress * 100))%").font(.caption2)
                    }
                } else if !models.isDownloaded(model) {
                    Button {
                        state.download(model)
                    } label: {
                        Label("Download \(model.name) (\(model.sizeLabel))", systemImage: "arrow.down.circle")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else {
                    Label("Downloaded", systemImage: "checkmark.circle.fill")
                        .font(.caption2).foregroundStyle(.green)
                }
            }
        }
    }

    private func modelLabel(_ model: ModelManager.Model) -> String {
        models.isDownloaded(model) ? "\(model.name) ✓" : "\(model.name) (\(model.sizeLabel))"
    }

    // MARK: Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            labeledRow("Hotkey") {
                Picker("", selection: $state.hotkeyID) {
                    ForEach(HotkeyManager.presets) { key in
                        Text(key.name).tag(key.id)
                    }
                }.labelsHidden()
            }

            labeledRow("Microphone") {
                Picker("", selection: $state.inputDeviceUID) {
                    Text("System Default").tag("")
                    ForEach(state.availableInputDevices) { device in
                        Text(device.name).tag(device.uid)
                    }
                }.labelsHidden()
            }

            labeledRow("Language") {
                Picker("", selection: $state.languageCode) {
                    ForEach(WhisperLanguage.allCases) { lang in
                        Text(lang.rawValue.uppercased()).tag(lang.rawValue)
                    }
                }.labelsHidden()
            }

            Toggle("Auto-paste into focused app", isOn: $state.autoPaste)
                .font(.caption)
            Toggle("Translate to English", isOn: $state.translateToEnglish)
                .font(.caption)
        }
    }

    private func labeledRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title).font(.caption).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
            content()
        }
    }

    // MARK: Permissions

    private var needsPermissions: Bool {
        !state.micAuthorized || !state.inputMonitoringAuthorized || !state.accessibilityAuthorized
    }

    private var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Permissions").font(.caption).foregroundStyle(.secondary)
            if !state.micAuthorized {
                permissionButton("Enable Microphone", systemImage: "mic") { state.requestMicrophone() }
            }
            if !state.inputMonitoringAuthorized {
                permissionButton("Enable Input Monitoring (hotkey)", systemImage: "keyboard") {
                    state.requestInputMonitoring()
                }
            }
            if !state.accessibilityAuthorized {
                permissionButton("Enable Accessibility (auto-paste)", systemImage: "hand.point.up.left") {
                    state.requestAccessibility()
                }
            }
        }
    }

    private func permissionButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage).font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button("Refresh") {
                state.refreshPermissions()
                state.refreshInputDevices()
            }
            .font(.caption).buttonStyle(.link)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .font(.caption).buttonStyle(.link)
        }
    }
}

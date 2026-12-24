import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TimerEngine.self) private var engine
    @AppStorage(SettingKey.sound) private var sound = SoundMode.beep.rawValue
    @AppStorage(SettingKey.fifteenSecondCue) private var fifteenSecondCue = false
    @AppStorage(SettingKey.halfwayCue) private var halfwayCue = false
    @AppStorage(SettingKey.pauseWhenClosed) private var pauseWhenClosed = false
    @AppStorage(SettingKey.duckMusic) private var duckMusic = true
    @AppStorage(SettingKey.cueVolume) private var cueVolume = 1.0
    @AppStorage(SettingKey.voice) private var voice = ""
    @State private var showSupport = false

    var body: some View {
        NavigationStack {
            Form {
                if showSupport {
                    Section {
                        Link(destination: SupportLink.url) {
                            HStack(spacing: 12) {
                                Image("KofiLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 30, height: 24)
                                    .accessibilityHidden(true)
                                Text("Support the app!").foregroundStyle(.white)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(PhasePalette.faint)
                            }
                        }
                        .accessibilityHint("Opens Ko-fi in Safari")
                    }
                }

                Section {
                    Picker("Default sound", selection: $sound) {
                        ForEach(SoundMode.available) { m in
                            VStack(alignment: .leading) {
                                Text(m.title)
                                Text(m.blurb).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(m.rawValue)
                        }
                    }
                    .pickerStyle(.inline)

                    NavigationLink {
                        VoicePickerView(selection: $voice) { engine.previewSound(.voice) }
                    } label: {
                        LabeledContent("Voice", value: voiceName)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("Volume", value: "\(Int((cueVolume * 100).rounded()))%")
                        Slider(value: $cueVolume, in: 0...2, step: 0.05) { editing in
                            if !editing { engine.previewSound() }
                        }
                        .accessibilityLabel("Cue volume")
                        .accessibilityValue("\(Int((cueVolume * 100).rounded())) percent")
                    }
                } header: {
                    Text("Sound")
                }

                Section {
                    Toggle("15-second cue", isOn: $fifteenSecondCue)
                    Toggle("Halfway cue", isOn: $halfwayCue)
                } header: {
                    Text("Cues")
                }

                Section {
                    Toggle("Reduce music volume for cues", isOn: $duckMusic)
                    Toggle("Pause when app is closed", isOn: $pauseWhenClosed)
                } header: {
                    Text("Behavior")
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
            }
            .task { showSupport = await SupportLink.isAvailable() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var voiceName: String {
        VoiceCatalog.voice(for: voice)?.name ?? "Default"
    }
}

/// Pick the voice for Voice mode. Choosing one plays a sample.
struct VoicePickerView: View {
    @Binding var selection: String
    var onPick: () -> Void
    private let entries = VoiceCatalog.entries()

    var body: some View {
        List {
            Section {
                row(id: "", name: "Best available", detail: entries.first.map { "Currently \($0.name)" } ?? "")
                ForEach(entries) { e in row(id: e.id, name: e.name, detail: e.detail) }
            } footer: {
                Text("Premium and Enhanced voices sound much more natural. Download them in the Settings app under Accessibility → Spoken Content → Voices.")
            }
        }
        .navigationTitle("Voice")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(id: String, name: String, detail: String) -> some View {
        Button {
            selection = id
            onPick()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(.white)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}

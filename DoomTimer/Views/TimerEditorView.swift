import SwiftUI
import SwiftData
import DoomTimerCore

/// Editor A: pick a timer type, then fill in only the rows that type needs. Rows open a wheel picker.
struct TimerEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let existing: SavedTimer?

    @State private var name: String
    @State private var spec: WorkoutSpec
    @State private var sound: SoundMode?
    @State private var editingField: WorkoutField?
    @State private var editingStep: CustomStep?
    @State private var editingRepeat = false

    init(existing: SavedTimer?) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? Self.newName)
        _spec = State(initialValue: existing?.spec ?? .defaults(for: .interval))
        _sound = State(initialValue: existing?.sound)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text(Self.newName))
                        .font(.system(size: 17))
                        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                            // Select the whole name on tap, so it's one keystroke to replace.
                            guard let field = note.object as? UITextField, field.text == name else { return }
                            DispatchQueue.main.async { field.selectAll(nil) }
                        }
                }

                Section {
                    typeChips
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } footer: {
                    Text(spec.kind.blurb)
                }

                if spec.kind == .custom {
                    customSteps
                } else {
                    Section("Structure") {
                        ForEach(spec.kind.fields, id: \.self) { field in
                            fieldRow(field)
                        }
                    }
                }

                Section {
                    Picker("Sound", selection: $sound) {
                        Text("Default (\(TimerSettings.current.sound.title))").tag(SoundMode?.none)
                        ForEach(SoundMode.available) { m in
                            Text(m.title).tag(SoundMode?.some(m))
                        }
                    }
                } footer: {
                    Text("Change the default sound and cues in Settings.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .safeAreaInset(edge: .bottom) { footer }
            .navigationTitle(existing == nil ? "New timer" : "Edit timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.fontWeight(.semibold)
                }
            }
            .sheet(item: $editingField) { field in
                ValuePickerSheet(field: field, kind: spec.kind, value: spec.value(field)) { spec.set(field, $0) }
                    .presentationDetents([.height(340)])
            }
            .sheet(item: $editingStep) { step in
                StepEditorSheet(step: step) { updated in
                    if let i = spec.steps.firstIndex(where: { $0.id == updated.id }) {
                        spec.steps[i] = updated
                    } else {
                        spec.steps.append(updated)
                    }
                } onDelete: {
                    spec.steps.removeAll { $0.id == step.id }
                }
                .presentationDetents([.height(520)])
            }
            .sheet(isPresented: $editingRepeat) {
                CountPickerSheet(title: "Repeat", value: spec.repeatCount, range: 1...99, suffix: "×") { spec.repeatCount = $0 }
                    .presentationDetents([.height(340)])
            }
        }
        .preferredColorScheme(.dark)
    }

    private static let newName = "New Timer"

    // MARK: Type chips

    private var typeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TimerKind.allCases, id: \.self) { kind in
                    let on = kind == spec.kind
                    Button {
                        withAnimation(.snappy) { spec = spec.converted(to: kind) }
                    } label: {
                        Text(kind.title)
                            .font(.system(size: 15, weight: .medium))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Capsule().fill(on ? Color.white : Color(hex: 0x1C1C1E)))
                            .foregroundStyle(on ? Color.black : Color.white)
                            .overlay(Capsule().stroke(on ? Color.clear : Color(hex: 0x3A3A3C)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Rows

    private func fieldRow(_ field: WorkoutField) -> some View {
        Button {
            editingField = field
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(field.phase(for: spec.kind)?.color ?? .clear)
                    .frame(width: 10, height: 10)
                Text(field.title(for: spec.kind)).foregroundStyle(.white)
                Spacer()
                Text(valueText(field))
                    .monospacedDigit()
                    .foregroundStyle(spec.value(field) == 0 && field.isOptional ? Color.secondary : Color(hex: 0xD4D4D8))
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    private func valueText(_ field: WorkoutField) -> String {
        let v = spec.value(field)
        if field.isCount { return "\(v)" }
        if field.isOptional && v == 0 { return "Off" }
        return formatClock(v)
    }

    // MARK: Custom

    @ViewBuilder
    private var customSteps: some View {
        Section {
            ForEach(spec.steps) { step in
                Button {
                    editingStep = step
                } label: {
                    HStack(spacing: 12) {
                        Circle().fill(step.phase.color).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(step.label.isEmpty ? step.phase.title : step.label).foregroundStyle(.white)
                            if !step.label.isEmpty {
                                Text(step.phase.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(formatClock(step.duration)).monospacedDigit().foregroundStyle(Color(hex: 0xD4D4D8))
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
            }
            .onMove { spec.steps.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { spec.steps.remove(atOffsets: $0) }

            Button {
                editingStep = CustomStep(phase: spec.steps.last?.phase == .work ? .rest : .work, duration: 30)
            } label: {
                Label("Add step", systemImage: "plus")
            }
        } header: {
            HStack {
                Text("Steps")
                Spacer()
                EditButton().font(.footnote).textCase(nil)
            }
        }

        Section {
            Button {
                editingRepeat = true
            } label: {
                HStack {
                    Text("Repeat all steps").foregroundStyle(.white)
                    Spacer()
                    Text("\(spec.repeatCount)×").monospacedDigit().foregroundStyle(Color(hex: 0xD4D4D8))
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        let segs = spec.compile()
        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(segs.count) segment\(segs.count == 1 ? "" : "s")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(formatClock(spec.totalSeconds))
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
            }
            SegmentTimeline(segments: segs, height: 6, spacing: 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private func save() {
        let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? Self.newName : name
        if let existing {
            existing.name = finalName
            existing.spec = spec
            existing.sound = sound
        } else {
            context.insert(SavedTimer(name: finalName, spec: spec, soundOverride: sound,
                                      sortIndex: SavedTimer.topSortIndex(in: context)))
        }
        try? context.save()
        dismiss()
    }
}



// MARK: - Pickers

struct ValuePickerSheet: View {
    let field: WorkoutField
    let kind: TimerKind
    let value: Int
    let onDone: (Int) -> Void

    var body: some View {
        if field.isCount {
            CountPickerSheet(title: field.title(for: kind), value: value, range: 1...99, suffix: nil, onDone: onDone)
        } else {
            DurationPickerSheet(title: field.title(for: kind), phase: field.phase(for: kind), value: value,
                                allowsZero: field.isOptional, onDone: onDone)
        }
    }
}

struct DurationPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let phase: Phase?
    let allowsZero: Bool
    let onDone: (Int) -> Void
    @State private var minutes: Int
    @State private var seconds: Int

    init(title: String, phase: Phase?, value: Int, allowsZero: Bool, onDone: @escaping (Int) -> Void) {
        self.title = title
        self.phase = phase
        self.allowsZero = allowsZero
        self.onDone = onDone
        _minutes = State(initialValue: min(value / 60, 99))
        _seconds = State(initialValue: value % 60)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 8) {
                    if let phase { Circle().fill(phase.color).frame(width: 10, height: 10) }
                    Text(title).font(.headline)
                }
                Spacer()
                Button("Done") {
                    let total = minutes * 60 + seconds
                    onDone(allowsZero ? total : max(1, total))
                    dismiss()
                }
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            HStack(spacing: 0) {
                Picker("Minutes", selection: $minutes) {
                    ForEach(0..<100, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.wheel)
                Text("min").foregroundStyle(.secondary)
                Picker("Seconds", selection: $seconds) {
                    ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                Text("sec").foregroundStyle(.secondary).padding(.trailing, 20)
            }
            if allowsZero {
                Text(minutes == 0 && seconds == 0 ? "Off" : "Set to 0:00 to turn off")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .preferredColorScheme(.dark)
    }
}

struct CountPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let range: ClosedRange<Int>
    let suffix: String?
    let onDone: (Int) -> Void
    @State private var value: Int

    init(title: String, value: Int, range: ClosedRange<Int>, suffix: String?, onDone: @escaping (Int) -> Void) {
        self.title = title
        self.range = range
        self.suffix = suffix
        self.onDone = onDone
        _value = State(initialValue: min(max(value, range.lowerBound), range.upperBound))
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Done") { onDone(value); dismiss() }.fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            Picker(title, selection: $value) {
                ForEach(Array(range), id: \.self) { Text("\($0)\(suffix ?? "")").tag($0) }
            }
            .pickerStyle(.wheel)
            Spacer(minLength: 0)
        }
        .preferredColorScheme(.dark)
    }
}

struct StepEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var step: CustomStep
    let onSave: (CustomStep) -> Void
    let onDelete: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $step.phase) {
                        ForEach(Phase.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("Label (optional)", text: $step.label)
                }
                Section("Duration") {
                    HStack(spacing: 0) {
                        Picker("Minutes", selection: Binding(get: { step.duration / 60 },
                                                             set: { step.duration = max(1, $0 * 60 + step.duration % 60) })) {
                            ForEach(0..<100, id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.wheel)
                        Text("min").foregroundStyle(.secondary)
                        Picker("Seconds", selection: Binding(get: { step.duration % 60 },
                                                             set: { step.duration = max(1, (step.duration / 60) * 60 + $0) })) {
                            ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }
                        .pickerStyle(.wheel)
                        Text("sec").foregroundStyle(.secondary)
                    }
                    .frame(height: 150)
                }
                Section {
                    Button("Delete step", role: .destructive) { onDelete(); dismiss() }
                }
            }
            .navigationTitle("Step")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onSave(step); dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

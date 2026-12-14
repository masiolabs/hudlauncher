import Cocoa

// MARK: - Hotkey field
/// One hotkey in Settings: what is bound, one Record button, and a hint line under it
/// (live modifiers, a refusal, "already used", Secure Input). Recording goes through the app's event tap
/// (KeyInterceptor.startRecording), so system and other apps' shortcuts can be recorded too.
/// States: idle, recording (live modifier preview), refused press, already-used prompt (Use anyway / Cancel).
final class HotkeyField: NSView {
    /// The rules of this field as they stand now: why a press cannot be bound here (BindingRules), nil when it can.
    /// Asked on the main thread; the rule it returns must hold only values (no reference to Settings' model), because
    /// a recording runs it on the event-tap thread while the model may change.
    var refusalRules: () -> (Hotkey) -> String? = { { _ in nil } }
    /// Who else uses this hotkey, if anyone: their name and how to free it.
    var conflict: (Hotkey) -> (owner: String, release: () -> Void)? = { _ in nil }
    /// Why the binding as it stands in the draft would not be armed (BindingRules.arm's problem for this field),
    /// nil when it would be. When set, it alone decides the "Not active" mark: of two equal bindings only the later
    /// is marked, and a trigger past the fifth is marked too. Unset, the field checks its own rules and `conflict`.
    var notArmed: (() -> String?)?
    /// The new value (normalized hotkey text, "" when removed).
    var onChange: ((String) -> Void)?
    weak var recorder: KeyInterceptor?
    /// Shows a clear (✕) button inside the field while something is bound. Off where a row has its own remove.
    var allowsClear = true { didSet { updateClearButton() } }

    private(set) var value = ""
    /// Shows the value with no Record or clear button (an entry Settings may not change).
    var isReadOnly = false {
        didSet { recordButton.isHidden = isReadOnly; updateClearButton() }
    }
    private var recordingID: Int?
    private var pending: (hotkey: Hotkey, owner: String, release: () -> Void)?

    private let valueLabel = NSTextField(labelWithString: "")
    private let recordButton = NSButton(title: "Record", target: nil, action: nil)
    private let useAnywayButton = NSButton(title: "Use anyway", target: nil, action: nil)
    private let clearButton = NSButton()
    private let hintLabel = NSTextField(wrappingLabelWithString: "")

    static let height: CGFloat = 58
    /// The field and Record alone, with no hint line (a compact row while it has no message).
    static let rowHeight: CGFloat = 30

    /// Called when the hint line's text changes (a compact row grows only while it shows a message).
    var onHintChange: (() -> Void)?

    /// The height that shows the field and, when it has text, the hint line at `fittingHeight`'s own width.
    var fittingHeight: CGFloat {
        guard !hintLabel.stringValue.isEmpty else { return HotkeyField.rowHeight }
        return HotkeyField.rowHeight + SettingsUI.height(of: hintLabel, width: frame.width - 2) + 2
    }

    /// The value field takes all the room Record leaves (`wide`), and narrows only while Use anyway is shown.
    private let wide: Bool

    init(frame: NSRect, accessibilityName: String, wide: Bool = false) {
        self.wide = wide
        super.init(frame: frame)
        let fieldWidth = wide ? frame.width - 98 : max(140, frame.width - 200)
        valueLabel.frame = NSRect(x: 0, y: frame.height - 26, width: fieldWidth, height: 24)
        valueLabel.isBezeled = true; valueLabel.bezelStyle = .roundedBezel
        valueLabel.drawsBackground = true; valueLabel.isEditable = false; valueLabel.isSelectable = false
        valueLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        valueLabel.setAccessibilityLabel(accessibilityName)
        addSubview(valueLabel)

        clearButton.frame = NSRect(x: fieldWidth - 22, y: frame.height - 22, width: 16, height: 16)
        clearButton.isBordered = false
        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear")
        clearButton.contentTintColor = .tertiaryLabelColor
        clearButton.target = self; clearButton.action = #selector(clear)
        clearButton.setAccessibilityLabel("Clear \(accessibilityName)")
        clearButton.isHidden = true
        addSubview(clearButton)

        recordButton.frame = NSRect(x: fieldWidth + 8, y: frame.height - 29, width: 90, height: 30)
        recordButton.bezelStyle = .rounded
        recordButton.target = self; recordButton.action = #selector(toggleRecording)
        recordButton.setAccessibilityLabel("Record \(accessibilityName)")
        addSubview(recordButton)

        useAnywayButton.frame = NSRect(
            x: max(140, frame.width - 200) + 102, y: frame.height - 29, width: 98, height: 30)
        useAnywayButton.bezelStyle = .rounded
        useAnywayButton.target = self; useAnywayButton.action = #selector(useAnyway)
        useAnywayButton.isHidden = true
        addSubview(useAnywayButton)

        hintLabel.frame = NSRect(x: 2, y: 0, width: frame.width - 2, height: frame.height - 30)
        hintLabel.autoresizingMask = [.height]
        // The field row stays at the top when the owner makes the field shorter or taller (compact rows).
        for v in [valueLabel, clearButton, recordButton, useAnywayButton] as [NSView] {
            v.autoresizingMask = [.minYMargin]
        }
        hintLabel.font = NSFont.systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor
        addSubview(hintLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var isRecording: Bool { recordingID != nil }

    /// Shows `text` as the bound hotkey; a binding that would not be armed is marked as not active.
    func setValue(_ text: String) {
        value = text
        showValue()
        hint("")
        if let notArmed = notArmed {
            if let reason = notArmed() { hint("Not active: \(reason)", color: .systemRed) }
        } else if let hotkey = Hotkey(text), !text.isEmpty {
            if let reason = refusalRules()(hotkey) {
                hint("Not active: \(reason)", color: .systemRed)
            } else if let other = conflict(hotkey) {
                hint("Not active: also used by \(other.owner).", color: .systemRed)
            }
        } else if !text.isEmpty {
            hint("Not active: cannot read «\(text)».", color: .systemRed)
        }
    }

    private func showValue() {
        // The cap and its words, as in Help: "⌥S (opt+S)", "Mouse 6".
        valueLabel.stringValue = value.isEmpty ? "" : (Hotkey(value) != nil ? KeyCap.phrase(value) : value)
        valueLabel.textColor = .labelColor
        updateClearButton()
    }

    private func updateClearButton() {
        clearButton.isHidden = !allowsClear || isReadOnly || value.isEmpty || isRecording || pending != nil
    }

    /// Removes the binding (the entry stays, with nothing bound).
    @objc private func clear() {
        guard !isRecording else { return }
        clearPending()
        value = ""
        showValue()
        hint("")
        onChange?(value)
    }

    /// The recording timeout as the hints show it, in whole seconds ("15").
    private static let recordTimeoutText = String(Int(BindingMatcher.recordTimeout))

    /// What the hint line says when there is nothing to report (a rule of this field); a warning takes its place.
    var restingHint = "" {
        didSet { if hintLabel.stringValue.isEmpty || hintLabel.stringValue == oldValue { hint("") } }
    }

    private func hint(_ text: String, color: NSColor = .secondaryLabelColor) {
        let before = hintLabel.stringValue
        hintLabel.stringValue = text.isEmpty ? restingHint : text
        hintLabel.textColor = text.isEmpty ? .secondaryLabelColor : color
        if hintLabel.stringValue != before { onHintChange?() }
    }

    // MARK: - Recording
    @objc private func toggleRecording() {
        if let id = recordingID { recorder?.cancelRecording(id: id); return }
        if pending != nil { clearPending(); return }  // "Cancel" of the already-used prompt
        guard let recorder = recorder else { return }
        clearPending()
        recordingID = recorder.startRecording(refusal: refusalRules())
        recordButton.title = "Cancel"
        updateClearButton()
        valueLabel.stringValue = "Press keys or a mouse button…"
        valueLabel.textColor = .secondaryLabelColor
        hint(
            "Esc cancels. Stops by itself after \(HotkeyField.recordTimeoutText) s. The HUD and global keys are paused meanwhile."
        )
    }

    /// Starts recording, as if Record was clicked (a new trigger row starts listening at once).
    func startRecording() { if !isRecording { toggleRecording() } }

    /// Ends a running recording (the window closes or loses focus).
    func cancelRecording() {
        if let id = recordingID { recorder?.cancelRecording(id: id) }
    }

    /// A recording event from the interceptor; ignored unless it is this field's recording.
    func handle(id: Int, event: BindingMatcher.RecordEvent) {
        guard id == recordingID else { return }
        switch event {
        case .preview(let text):
            valueLabel.stringValue = text.isEmpty ? "Press keys or a mouse button…" : text
        case .refused(let hotkey, let reason):
            valueLabel.stringValue = hotkey.display
            valueLabel.textColor = .systemRed
            hint(reason, color: .systemRed)
        case .unavailable(let reason):
            hint(reason, color: .systemOrange)
        case .recorded(let hotkey):
            endRecording()
            if let other = conflict(hotkey), hotkey.string != value {
                pending = (hotkey, other.owner, other.release)
                valueLabel.stringValue = hotkey.display
                valueLabel.textColor = .systemOrange
                hint(
                    "Already used by \(other.owner). Use anyway moves it here; Cancel keeps both as they were.",
                    color: .systemOrange)
                recordButton.title = "Cancel"
                layoutRow(narrow: true)
                useAnywayButton.isHidden = false
                updateClearButton()
            } else {
                commit(hotkey)
            }
        case .cancelled:
            endRecording(); showValue(); hint("")
        case .timedOut:
            endRecording(); showValue(); hint("Nothing was pressed in \(HotkeyField.recordTimeoutText) s.")
        }
    }

    private func endRecording() {
        recordingID = nil
        recordButton.title = "Record"
    }

    private func commit(_ hotkey: Hotkey) {
        value = hotkey.string
        showValue()
        hint("✓ Recorded.", color: .systemGreen)
        onChange?(value)
    }

    @objc private func useAnyway() {
        guard let p = pending else { return }
        clearPending()
        commit(p.hotkey)  // first: releasing may remove the other row and shift the list this field indexes into
        p.release()
    }

    private func clearPending() {
        guard pending != nil else { return }
        pending = nil
        useAnywayButton.isHidden = true
        layoutRow(narrow: false)
        recordButton.title = "Record"
        showValue(); hint("")
    }

    /// A wide field gives Use anyway its room while it is shown.
    private func layoutRow(narrow: Bool) {
        guard wide else { return }
        let fieldWidth = narrow ? max(140, frame.width - 200) : frame.width - 98
        valueLabel.frame.size.width = fieldWidth
        clearButton.frame.origin.x = fieldWidth - 22
        recordButton.frame.origin.x = fieldWidth + 8
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { cancelRecording() }  // a field that goes away ends its recording
        super.viewWillMove(toWindow: newWindow)
    }
}

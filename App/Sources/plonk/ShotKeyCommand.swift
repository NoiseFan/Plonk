import AppKit
import Carbon.HIToolbox

enum ShotKeyCommand: Equatable {
    case cancel
    case copy
    case save
    case undo
    case redo
    case selectDisplay

    init?(hotkey: Hotkey) {
        var flags: NSEvent.ModifierFlags = []
        if hotkey.command { flags.insert(.command) }
        if hotkey.shift { flags.insert(.shift) }
        if hotkey.option { flags.insert(.option) }
        if hotkey.control { flags.insert(.control) }
        self.init(keyCode: Int(hotkey.keyCode), flags: flags, repeating: false)
    }

    init?(keyCode: Int, flags: NSEvent.ModifierFlags, repeating: Bool) {
        guard !repeating else { return nil }
        let modifiers = flags.intersection([.command, .shift, .option, .control])
        switch (keyCode, modifiers) {
        case (kVK_Escape, []), (kVK_Escape, .shift): self = .cancel
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): self = .copy
        case (kVK_ANSI_S, .command): self = .save
        case (kVK_ANSI_Z, .command): self = .undo
        case (kVK_ANSI_Z, [.command, .shift]): self = .redo
        case (kVK_ANSI_F, []): self = .selectDisplay
        default: return nil
        }
    }
}

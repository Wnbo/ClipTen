import AppKit
import Carbon.HIToolbox
import Combine

/// Register only Control-Command-V. The remaining keys are local to the popover.
@MainActor
final class GlobalShortcut: ObservableObject {
    static let shared = GlobalShortcut()
    private static let identifier = EventHotKeyID(signature: 0x4354454E, id: 1) // CTEN
    private let preferenceKey = "globalShortcutEnabled"
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var isHeld = false
    private var onPress: (() -> Void)?
    @Published private(set) var isEnabled = false
    @Published private(set) var errorMessage: String?

    private init() {}

    func start(onPress: @escaping () -> Void) {
        self.onPress = onPress
        if UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true {
            register()
        }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled { register() } else { unregister() }
        if isEnabled == enabled {
            UserDefaults.standard.set(enabled, forKey: preferenceKey)
        }
    }

    func stop() {
        onPress = nil
        unregister()
    }

    private func register() {
        guard hotKey == nil else { return }
        let events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                GlobalShortcut.shared.handle(event)
            }
        }, numericCast(events.count), events, nil, &handler)
        guard status == noErr else {
            errorMessage = "无法启用快捷键（\(status)）。"
            return
        }
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(controlKey | cmdKey),
                                         Self.identifier, target, OptionBits(kEventHotKeyExclusive), &hotKey)
        guard result == noErr else {
            unregister()
            errorMessage = result == eventHotKeyExistsErr
                ? "⌃⌘V 已被占用，请释放快捷键后重新开启。"
                : "无法注册 ⌃⌘V（\(result)），请重试。"
            return
        }
        isEnabled = true
        errorMessage = nil
    }

    private func unregister() {
        if let hotKey {
            let status = UnregisterEventHotKey(hotKey)
            guard status == noErr else {
                errorMessage = "无法停用快捷键（\(status)）。"
                return
            }
            self.hotKey = nil
        }
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        isHeld = false
        isEnabled = false
        errorMessage = nil
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
              id.signature == Self.identifier.signature, id.id == Self.identifier.id else {
            return OSStatus(eventNotHandledErr)
        }
        // Holding V should not repeatedly open and close the panel.
        let pressed = GetEventKind(event) == kEventHotKeyPressed
        let wasHeld = isHeld
        isHeld = pressed
        if pressed && !wasHeld { onPress?() }
        return noErr
    }
}

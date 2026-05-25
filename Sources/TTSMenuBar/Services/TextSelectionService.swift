import AppKit
import ApplicationServices
import Carbon
import Foundation

final class TextSelectionService {
    func selectedText() async throws -> String {
        if let text = accessibilitySelectedText(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }

        if let text = await clipboardFallbackText(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }

        throw TextSelectionError.emptySelection
    }

    func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    func promptForAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private func accessibilitySelectedText() -> String? {
        let systemWideElement = AXUIElementCreateSystemWide()
        var focusedObject: AnyObject?
        let focusedStatus = AXUIElementCopyAttributeValue(
            systemWideElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedObject
        )
        guard focusedStatus == .success, let focusedElement = focusedObject else {
            return nil
        }

        var selectedText: AnyObject?
        let selectedStatus = AXUIElementCopyAttributeValue(
            focusedElement as! AXUIElement,
            kAXSelectedTextAttribute as CFString,
            &selectedText
        )
        if selectedStatus == .success, let text = selectedText as? String {
            return text
        }

        return nil
    }

    @MainActor
    private func clipboardFallbackText() async -> String? {
        let pasteboard = NSPasteboard.general
        let backup = PasteboardBackup.capture(from: pasteboard)
        pasteboard.clearContents()

        sendCopyShortcut()
        try? await Task.sleep(nanoseconds: 180_000_000)

        let copied = pasteboard.string(forType: .string)
        backup.restore(to: pasteboard)
        return copied
    }

    private func sendCopyShortcut() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let keyCode = CGKeyCode(kVK_ANSI_C)

        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        down?.flags = CGEventFlags.maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        up?.flags = CGEventFlags.maskCommand

        down?.post(tap: CGEventTapLocation.cghidEventTap)
        up?.post(tap: CGEventTapLocation.cghidEventTap)
    }
}

enum TextSelectionError: LocalizedError {
    case emptySelection

    var errorDescription: String? {
        switch self {
        case .emptySelection:
            return "没有读取到选中文本。请先选中文本，或在系统设置中授予辅助功能权限。"
        }
    }
}

private struct PasteboardBackup {
    struct Item {
        let values: [(NSPasteboard.PasteboardType, Data)]
    }

    let items: [Item]

    static func capture(from pasteboard: NSPasteboard) -> PasteboardBackup {
        let items = pasteboard.pasteboardItems?.map { item in
            Item(values: item.types.compactMap { type in
                guard let data = item.data(forType: type) else { return nil }
                return (type, data)
            })
        } ?? []
        return PasteboardBackup(items: items)
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let restoredItems = items.map { item in
            let pasteboardItem = NSPasteboardItem()
            for (type, data) in item.values {
                pasteboardItem.setData(data, forType: type)
            }
            return pasteboardItem
        }
        pasteboard.writeObjects(restoredItems)
    }
}

//
//  PromptTextView.swift
//  prompt_area
//
//  Created by Kazuki Fukui on 2026/03/19.
//

import AppKit
import SwiftUI

// MARK: - NSViewRepresentable wrapper

struct PromptTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var fontSize: CGFloat
    var onEscape: (() -> Void)?
    var onCopyAndClose: (() -> Void)?
    var onHistoryPrev: (() -> Void)?
    var onHistoryNext: (() -> Void)?
    /// Called only when the user actually types (not programmatic text changes).
    var onUserTyped: (() -> Void)?
    var onSlotChange: ((Int) -> Void)?
    var onHistoryList: (() -> Void)?
    var hidePlaceholder: Bool = false

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = PromptNSTextView()
        applyStyle(to: textView, fontSize: fontSize)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 18, height: 16)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.delegate = context.coordinator

        textView.onFontSizeChange  = { newSize in context.coordinator.fontSize = newSize }

        scrollView.documentView = textView

        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        // Keep all callbacks fresh on every SwiftUI re-render
        context.coordinator.onEscape      = onEscape
        context.coordinator.onCopyAndClose = onCopyAndClose
        context.coordinator.onHistoryPrev  = onHistoryPrev
        context.coordinator.onHistoryNext  = onHistoryNext
        context.coordinator.onUserTyped    = onUserTyped
        context.coordinator.onSlotChange   = onSlotChange
        context.coordinator.onHistoryList  = onHistoryList

        guard let textView = scrollView.documentView as? PromptNSTextView else { return }

        textView.onEscape       = { context.coordinator.onEscape?() }
        textView.onCopyAndClose = { context.coordinator.onCopyAndClose?() }
        textView.onHistoryPrev  = { context.coordinator.onHistoryPrev?() }
        textView.onHistoryNext  = { context.coordinator.onHistoryNext?() }
        textView.onSlotChange   = { context.coordinator.onSlotChange?($0) }
        textView.onHistoryList  = { context.coordinator.onHistoryList?() }

        if textView.hidePlaceholder != hidePlaceholder {
            textView.hidePlaceholder = hidePlaceholder
            textView.needsDisplay = true
        }
        scrollView.alphaValue = hidePlaceholder ? 0 : 1

        if textView.font?.pointSize != fontSize {
            applyStyle(to: textView, fontSize: fontSize)
        }

        if textView.string != text {
            textView.string = text
            applyStyle(to: textView, fontSize: fontSize)
            // Move cursor to end after programmatic update
            let end = NSRange(location: text.utf16.count, length: 0)
            textView.setSelectedRange(end)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, fontSize: $fontSize,
                    onEscape: onEscape, onCopyAndClose: onCopyAndClose,
                    onHistoryPrev: onHistoryPrev, onHistoryNext: onHistoryNext,
                    onUserTyped: onUserTyped, onSlotChange: onSlotChange,
                    onHistoryList: onHistoryList)
    }

    // MARK: - Style helper

    private func applyStyle(to textView: NSTextView, fontSize: CGFloat) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .light)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5

        textView.font = font
        textView.defaultParagraphStyle = para

        var typing = textView.typingAttributes
        typing[.font] = font
        typing[.paragraphStyle] = para
        textView.typingAttributes = typing

        let range = NSRange(location: 0, length: textView.string.utf16.count)
        if range.length > 0 {
            textView.textStorage?.addAttribute(.paragraphStyle, value: para, range: range)
            textView.textStorage?.addAttribute(.font, value: font, range: range)
        }
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        @Binding var fontSize: CGFloat
        var onEscape: (() -> Void)?
        var onCopyAndClose: (() -> Void)?
        var onHistoryPrev: (() -> Void)?
        var onHistoryNext: (() -> Void)?
        var onUserTyped: (() -> Void)?
        var onSlotChange: ((Int) -> Void)?
        var onHistoryList: (() -> Void)?

        init(text: Binding<String>, fontSize: Binding<CGFloat>,
             onEscape: (() -> Void)?, onCopyAndClose: (() -> Void)?,
             onHistoryPrev: (() -> Void)?, onHistoryNext: (() -> Void)?,
             onUserTyped: (() -> Void)?, onSlotChange: ((Int) -> Void)?,
             onHistoryList: (() -> Void)?) {
            _text = text
            _fontSize = fontSize
            self.onEscape       = onEscape
            self.onCopyAndClose = onCopyAndClose
            self.onHistoryPrev  = onHistoryPrev
            self.onHistoryNext  = onHistoryNext
            self.onUserTyped    = onUserTyped
            self.onSlotChange   = onSlotChange
            self.onHistoryList  = onHistoryList
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            text = tv.string
            UserDefaults.standard.set(tv.string, forKey: "promptText")
            // Only fires for actual user input, not programmatic string changes
            onUserTyped?()
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                onEscape?()
                return true
            }
            return false
        }
    }
}

// MARK: - Custom NSTextView

private class PromptNSTextView: NSTextView {
    var onFontSizeChange: ((CGFloat) -> Void)?
    var onEscape: (() -> Void)?
    var onCopyAndClose: (() -> Void)?
    var onHistoryPrev: (() -> Void)?
    var onHistoryNext: (() -> Void)?
    var onSlotChange: ((Int) -> Void)?
    var onHistoryList: (() -> Void)?
    var hidePlaceholder: Bool = false

    private static let minFontSize: CGFloat = 11
    private static let maxFontSize: CGFloat = 36

    // Usage guide shown as placeholder when text is empty
    private static let helpLines: [(key: String, desc: String)] = [
        ("⌥Space",   "表示 / 非表示"),
        ("⌘Return",  "コピーして閉じる（テキストをクリア）"),
        ("ESC / ⌘W", "閉じる（テキストを保持）"),
        ("⌘↑  ⌘↓",  "履歴を遡る"),
        ("⌘J",       "履歴一覧"),
        ("⌘1 ⌘2 ⌘3", "シート 1 / 2 / 3 切り替え"),
        ("⌘=  ⌘−",  "文字サイズ変更"),
    ]

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty && !hidePlaceholder else { return }

        let inset = textContainerInset
        let padding = textContainer?.lineFragmentPadding ?? 0
        let x = inset.width + padding
        var y = inset.height

        let color = NSColor.placeholderTextColor.withAlphaComponent(0.45)
        let keyFont  = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let descFont = NSFont.systemFont(ofSize: 12, weight: .light)
        let keyAttrs:  [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: keyFont]
        let descAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: descFont]
        let keyColumnWidth: CGFloat = 72

        for (key, desc) in Self.helpLines {
            key.draw(at: NSPoint(x: x, y: y), withAttributes: keyAttrs)
            desc.draw(at: NSPoint(x: x + keyColumnWidth, y: y), withAttributes: descAttrs)
            y += (key as NSString).size(withAttributes: keyAttrs).height + 5
        }
    }

    override func keyDown(with event: NSEvent) {
        let cmd = event.modifierFlags.contains(.command)
        let noExtra = !event.modifierFlags.contains(.option) &&
                      !event.modifierFlags.contains(.control) &&
                      !event.modifierFlags.contains(.shift)

        if cmd && noExtra {
            let key = event.charactersIgnoringModifiers ?? ""
            let current = font?.pointSize ?? 17

            switch key {
            case "=", "+":
                onFontSizeChange?(min(Self.maxFontSize, current + 1)); return
            case "-":
                onFontSizeChange?(max(Self.minFontSize, current - 1)); return
            case "0":
                onFontSizeChange?(17); return
            case "\r":
                onCopyAndClose?(); return
            case "w":
                onEscape?(); return
            case "j":
                onHistoryList?(); return
            case "1": onSlotChange?(0); return
            case "2": onSlotChange?(1); return
            case "3": onSlotChange?(2); return
            default: break
            }

            // ⌘↑ / ⌘↓ for history navigation
            switch event.keyCode {
            case 126: onHistoryPrev?(); return  // Up arrow
            case 125: onHistoryNext?(); return  // Down arrow
            default: break
            }
        }
        super.keyDown(with: event)
    }
}

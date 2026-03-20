//
//  AppDelegate.swift
//  prompt_area
//
//  Created by Kazuki Fukui on 2026/03/19.
//

import AppKit
import ApplicationServices
import Carbon
import SwiftUI

// MARK: - HotKey Preset

enum HotKeyPreset: String, CaseIterable {
    case optionSpace        = "optionSpace"
    case controlOptionSpace = "controlOptionSpace"
    case optionCommandP     = "optionCommandP"

    var displayName: String {
        switch self {
        case .optionSpace:        return "⌥Space（デフォルト）"
        case .controlOptionSpace: return "⌃⌥Space"
        case .optionCommandP:     return "⌥⌘P"
        }
    }

    var carbonModifiers: UInt32 {
        switch self {
        case .optionSpace:        return UInt32(optionKey)
        case .controlOptionSpace: return UInt32(optionKey | controlKey)
        case .optionCommandP:     return UInt32(optionKey | cmdKey)
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .optionSpace, .controlOptionSpace: return UInt32(kVK_Space)
        case .optionCommandP:                   return UInt32(kVK_ANSI_P)
        }
    }
}

// MARK: - AppDelegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: FloatingPanel?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var previousApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupPanel()
        let preset = storedPreset()
        registerHotKey(preset: preset)
        applyStoredOpacity()
        let isDark = UserDefaults.standard.bool(forKey: "darkMode")
        applyAppearance(dark: isDark)

    }

    func applicationWillTerminate(_ notification: Notification) {
        if let ref = hotKeyRef   { UnregisterEventHotKey(ref) }
        if let ref = eventHandlerRef { RemoveEventHandler(ref) }
    }

    // MARK: - Panel

    private func setupPanel() {
        let savedFrame = loadSavedFrame()

        let panel = FloatingPanel(
            contentRect: savedFrame,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = ""
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.minSize = NSSize(width: 320, height: 200)
        // Lets the user drag the window from anywhere (background / margins)
        panel.isMovableByWindowBackground = true
        panel.delegate = self

        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        let contentView = ContentView(onDismiss: { [weak self] autoPaste in
            self?.hidePanel(autoPaste: autoPaste)
        })
        panel.contentView = NSHostingView(rootView: contentView)

        self.panel = panel
    }

    func showPanel() {
        guard let panel = panel else { return }

        previousApp = NSWorkspace.shared.frontmostApplication

        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = storedAlpha()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            (panel.firstResponder as? NSTextView)?.selectAll(nil)
        }
    }

    func hidePanel(autoPaste: Bool = false) {
        guard let panel = panel else { return }

        let appToRestore = previousApp
        previousApp = nil

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
            panel.alphaValue = self.storedAlpha()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                if #available(macOS 14.0, *) {
                    appToRestore?.activate()
                } else {
                    appToRestore?.activate(options: .activateIgnoringOtherApps)
                }
                if autoPaste {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        self.sendPasteEvent()
                    }
                }
            }
        })
    }

    // MARK: - Opacity

    func storedAlpha() -> CGFloat {
        let v = UserDefaults.standard.double(forKey: "bgOpacity")
        return CGFloat(v == 0 ? 1.0 : v)
    }

    func applyStoredOpacity() {
        applyOpacity(Double(storedAlpha()))
    }

    func applyOpacity(_ value: Double) {
        guard let panel = panel else { return }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.alphaValue = CGFloat(value)
    }

    // MARK: - Appearance

    func applyAppearance(dark: Bool) {
        panel?.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }

    // MARK: - Center Panel

    func centerPanel() {
        guard let panel = panel,
              let screen = NSScreen.main else { return }
        let sf = screen.visibleFrame
        let pf = panel.frame
        let origin = NSPoint(x: sf.midX - pf.width / 2, y: sf.midY - pf.height / 2)
        panel.setFrameOrigin(origin)
        saveFrame(panel.frame)
    }

    // MARK: - Auto Paste

    private func sendPasteEvent() {
        guard AXIsProcessTrusted() else {
            // Show system accessibility permission dialog
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(opts)
            return
        }
        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true)
        let up   = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false)
        down?.flags = .maskCommand
        up?.flags   = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    func togglePanel() {
        if panel?.isVisible == true && panel?.isKeyWindow == true {
            // Panel is open and focused → hide it
            hidePanel()
        } else {
            // Panel is hidden, or visible but focus is elsewhere → bring to front
            showPanel()
        }
    }

    // MARK: - Frame Persistence

    private func saveFrame(_ frame: NSRect) {
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: "panelFrame")
    }

    private func loadSavedFrame() -> NSRect {
        if let saved = UserDefaults.standard.string(forKey: "panelFrame") {
            let rect = NSRectFromString(saved)
            if rect.width > 0 && rect.height > 0,
               NSScreen.screens.contains(where: { $0.visibleFrame.intersects(rect) }) {
                return rect
            }
        }
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let (w, h): (CGFloat, CGFloat) = (640, 480)
        return NSRect(x: screenFrame.midX - w / 2, y: screenFrame.midY - h / 2, width: w, height: h)
    }

    // MARK: - Global Hot Key

    func storedPreset() -> HotKeyPreset {
        let raw = UserDefaults.standard.string(forKey: "hotkeyPreset") ?? ""
        return HotKeyPreset(rawValue: raw) ?? .optionSpace
    }

    /// Call this from the menu to switch the hotkey at runtime.
    func updateHotKey(preset: HotKeyPreset) {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        UserDefaults.standard.set(preset.rawValue, forKey: "hotkeyPreset")
        registerHotKey(preset: preset)
    }

    private func registerHotKey(preset: HotKeyPreset) {
        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = fourCharCode("PRAM")
        hotKeyID.id = 1

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        // Install event handler only once
        if eventHandlerRef == nil {
            let selfPtr = Unmanaged.passUnretained(self).toOpaque()
            InstallEventHandler(
                GetApplicationEventTarget(),
                { _, _, userData -> OSStatus in
                    guard let ptr = userData else { return OSStatus(eventNotHandledErr) }
                    let delegate = Unmanaged<AppDelegate>.fromOpaque(ptr).takeUnretainedValue()
                    DispatchQueue.main.async { delegate.togglePanel() }
                    return noErr
                },
                1, &eventSpec, selfPtr, &eventHandlerRef
            )
        }

        RegisterEventHotKey(preset.keyCode, preset.carbonModifiers, hotKeyID,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }
}

// MARK: - NSWindowDelegate

extension AppDelegate: NSWindowDelegate {
    func windowDidMove(_ notification: Notification) {
        if let frame = panel?.frame { saveFrame(frame) }
    }
    func windowDidResize(_ notification: Notification) {
        if let frame = panel?.frame { saveFrame(frame) }
    }
}

// MARK: - Helpers

private func fourCharCode(_ string: String) -> OSType {
    var result: OSType = 0
    for char in string.utf8.prefix(4) { result = (result << 8) + OSType(char) }
    return result
}

// MARK: - FloatingPanel

class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool  { true }
    override var canBecomeMain: Bool { true }
}

//
//  prompt_areaApp.swift
//  prompt_area
//
//  Created by Kazuki Fukui on 2026/03/19.
//

import SwiftUI
import ServiceManagement

@main
struct prompt_areaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @AppStorage("hotkeyPreset") private var hotkeyPresetRaw: String = HotKeyPreset.optionSpace.rawValue
    @AppStorage("bgOpacity") private var bgOpacity: Double = 1.0
    @AppStorage("autoPaste") private var autoPaste: Bool = false
    @AppStorage("darkMode") private var darkMode: Bool = false

    @State private var launchAtLogin: Bool = {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }()

    private var currentPreset: HotKeyPreset {
        HotKeyPreset(rawValue: hotkeyPresetRaw) ?? .optionSpace
    }

    var body: some Scene {
        MenuBarExtra("Prompt Area", systemImage: "note.text") {
            Button("表示 / 非表示") {
                appDelegate.togglePanel()
            }

            Divider()

            // Hotkey selection
            Menu("ホットキー") {
                ForEach(HotKeyPreset.allCases, id: \.rawValue) { preset in
                    Button {
                        appDelegate.updateHotKey(preset: preset)
                        hotkeyPresetRaw = preset.rawValue
                    } label: {
                        HStack {
                            Text(preset.displayName)
                            if preset == currentPreset {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            // Launch at login
            Button {
                toggleLaunchAtLogin()
            } label: {
                HStack {
                    Text("ログイン時に自動起動")
                    if launchAtLogin {
                        Spacer()
                        Image(systemName: "checkmark")
                    }
                }
            }

            Divider()

            // Window transparency
            Menu("ウィンドウの透過") {
                Button { setOpacity(1.0) } label: {
                    HStack { Text("ほぼ不透明（デフォルト）"); if bgOpacity >= 0.99 { Spacer(); Image(systemName: "checkmark") } }
                }
                Button { setOpacity(0.97) } label: {
                    HStack { Text("半透明"); if abs(bgOpacity - 0.97) < 0.01 { Spacer(); Image(systemName: "checkmark") } }
                }
                Button { setOpacity(0.86) } label: {
                    HStack { Text("ほぼ透明"); if abs(bgOpacity - 0.86) < 0.01 { Spacer(); Image(systemName: "checkmark") } }
                }
            }

            // Dark mode
            Button {
                darkMode.toggle()
                appDelegate.applyAppearance(dark: darkMode)
            } label: {
                HStack {
                    Text("ダークモード")
                    if darkMode { Spacer(); Image(systemName: "checkmark") }
                }
            }

            // Auto-paste after ⌘Return
            Button {
                autoPaste.toggle()
            } label: {
                HStack {
                    Text("コピー後に自動ペースト")
                    if autoPaste {
                        Spacer()
                        Image(systemName: "checkmark")
                    }
                }
            }

            // Center window
            Button("ウィンドウをセンタリング") {
                appDelegate.centerPanel()
            }

            Divider()

            Button("終了") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func setOpacity(_ value: Double) {
        bgOpacity = value
        appDelegate.applyOpacity(value)
    }

    private func toggleLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if launchAtLogin {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            launchAtLogin.toggle()
        } catch {
            // Launch at login may require the app to be in /Applications
            print("Launch at login error: \(error)")
        }
    }
}

//
//  ContentView.swift
//  prompt_area
//
//  Created by Kazuki Fukui on 2026/03/19.
//

import SwiftUI

struct ContentView: View {
    @AppStorage("fontSize") private var fontSize: Double = 17
    @AppStorage("historyData") private var historyData: Data = Data()
    @AppStorage("showWordCount") private var showWordCount: Bool = false
    @AppStorage("autoPaste") private var autoPaste: Bool = false

    // Slots: 1=0, 2=1, 3=2
    @AppStorage("currentSlot") private var currentSlot: Int = 0
    @AppStorage("slotTextsData") private var slotTextsData: Data = Data()

    @State private var text: String = {
        let slot = UserDefaults.standard.integer(forKey: "currentSlot")
        let data = UserDefaults.standard.data(forKey: "slotTextsData") ?? Data()
        var texts = (try? JSONDecoder().decode([String].self, from: data)) ?? []
        while texts.count < 3 { texts.append("") }
        let slotText = texts[min(slot, 2)]
        // Migrate from promptText for slot 0
        if slotText.isEmpty && slot == 0 {
            return UserDefaults.standard.string(forKey: "promptText") ?? ""
        }
        return slotText
    }()

    @State private var historyIndex: Int = -1
    @State private var savedDraft: String = ""
    @State private var feedbackMessage: String? = nil
    @State private var showingHistoryList = false

    var onDismiss: ((_ autoPaste: Bool) -> Void)?

    // MARK: - Computed

    private var history: [String] {
        (try? JSONDecoder().decode([String].self, from: historyData)) ?? []
    }

    private var footerText: String {
        if let msg = feedbackMessage { return msg }
        if historyIndex >= 0 { return "履歴 \(historyIndex + 1) 件前　⌘↑↓" }
        if text.isEmpty { return "" }
        if showWordCount {
            let words = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.count
            return "\(words) 語"
        }
        return "\(text.count) 文字"
    }

    private var footerColor: Color {
        feedbackMessage != nil ? Color(nsColor: .systemGreen) : .secondary
    }

    // MARK: - Sub-views

    private var fontSizeBinding: Binding<CGFloat> {
        Binding(get: { CGFloat(fontSize) }, set: { fontSize = Double($0) })
    }

    @ViewBuilder
    private var textAreaView: some View {
        PromptTextView(
            text: $text,
            fontSize: fontSizeBinding,
            onEscape: { onDismiss?(false) },
            onCopyAndClose: { handleCopyAndClose() },
            onHistoryPrev: { navigateHistory(direction: .prev) },
            onHistoryNext: { navigateHistory(direction: .next) },
            onUserTyped: { if historyIndex >= 0 { historyIndex = -1 } },
            onSlotChange: { switchSlot(to: $0) },
            onHistoryList: { openHistoryList() },
            hidePlaceholder: showingHistoryList
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        .overlay(alignment: .top) { historyOverlay }
    }

    @ViewBuilder
    private var footerView: some View {
        HStack {
            Text("シート \(["1", "2", "3"][currentSlot])")
                .font(.system(size: 11, weight: .light, design: .default))
                .foregroundColor(.secondary)
                .opacity(0.45)
            Spacer()
            Text(footerText)
                .font(.system(size: feedbackMessage != nil ? 14 : 13,
                              weight: feedbackMessage != nil ? .semibold : .light,
                              design: .rounded))
                .foregroundColor(footerColor)
                .opacity(footerText.isEmpty ? 0 : (feedbackMessage != nil ? 1.0 : 0.55))
                .animation(.easeInOut(duration: 0.15), value: footerText)
                .onTapGesture {
                    guard feedbackMessage == nil, historyIndex < 0, !text.isEmpty else { return }
                    showWordCount.toggle()
                }
        }
        .frame(height: 28)
        .padding(.horizontal, 18)
    }

    // MARK: - History overlay

    @ViewBuilder
    private var historyOverlay: some View {
        if showingHistoryList {
            HistoryListView(
                items: history,
                onSelect: { selectedText in
                    text = selectedText
                    historyIndex = -1
                    savedDraft = ""
                    closeHistoryList()
                },
                onDismiss: { closeHistoryList() }
            )
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            VisualEffectBackground().ignoresSafeArea()
            Color.white.opacity(0.18).ignoresSafeArea()
            VStack(spacing: 0) {
                DragHandleView()
                    .frame(height: 29)
                    .frame(maxWidth: .infinity)
                textAreaView
                footerView
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color(nsColor: .systemGreen), lineWidth: 3)
                .opacity(feedbackMessage != nil ? 1 : 0)
                .animation(.easeInOut(duration: 0.15), value: feedbackMessage != nil)
        )
        .onChange(of: text) { _, newValue in
            saveSlotText(newValue, at: currentSlot)
        }
    }

    // MARK: - Copy and Close

    private func handleCopyAndClose() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { onDismiss?(false); return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        saveToHistory(text)

        feedbackMessage = "コピー済み"

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            feedbackMessage = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.40) {
            onDismiss?(autoPaste)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                text = ""
                historyIndex = -1
                savedDraft = ""
            }
        }
    }

    // MARK: - Slots

    private func loadSlotTexts() -> [String] {
        var t = (try? JSONDecoder().decode([String].self, from: slotTextsData)) ?? []
        while t.count < 3 { t.append("") }
        return t
    }

    private func saveSlotText(_ value: String, at index: Int) {
        var t = loadSlotTexts()
        t[index] = value
        slotTextsData = (try? JSONEncoder().encode(t)) ?? slotTextsData
    }

    private func switchSlot(to newSlot: Int) {
        guard newSlot != currentSlot, newSlot >= 0, newSlot < 3 else { return }
        // Current slot is already saved via onChange(of: text)
        currentSlot = newSlot
        historyIndex = -1
        savedDraft = ""
        text = loadSlotTexts()[newSlot]
    }

    // MARK: - History List

    private func openHistoryList() {
        guard !history.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            showingHistoryList = true
        }
    }

    private func closeHistoryList() {
        withAnimation(.easeIn(duration: 0.1)) {
            showingHistoryList = false
        }
        refocusTextView()
    }

    private func refocusTextView() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard let window = NSApp.keyWindow else { return }
            func findTextView(in view: NSView) -> NSTextView? {
                if let tv = view as? NSTextView { return tv }
                for sub in view.subviews {
                    if let found = findTextView(in: sub) { return found }
                }
                return nil
            }
            if let cv = window.contentView, let tv = findTextView(in: cv) {
                window.makeFirstResponder(tv)
            }
        }
    }

    // MARK: - History Navigation

    private enum HistoryDirection { case prev, next }

    private func navigateHistory(direction: HistoryDirection) {
        let h = history
        switch direction {
        case .prev:
            guard !h.isEmpty else { return }
            if historyIndex == -1 {
                savedDraft = text
                historyIndex = 0
            } else if historyIndex < h.count - 1 {
                historyIndex += 1
            } else { return }
            text = h[historyIndex]

        case .next:
            guard historyIndex >= 0 else { return }
            historyIndex -= 1
            if historyIndex < 0 {
                historyIndex = -1
                text = savedDraft
            } else {
                text = h[historyIndex]
            }
        }
    }

    private func saveToHistory(_ entry: String) {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var h = history
        h.removeAll { $0 == entry }
        h.insert(entry, at: 0)
        if h.count > 50 { h = Array(h.prefix(50)) }
        historyData = (try? JSONEncoder().encode(h)) ?? historyData
    }
}

// MARK: - History List View

private struct HistoryListView: NSViewRepresentable {
    let items: [String]
    var onSelect: (String) -> Void
    var onDismiss: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 8
        scrollView.layer?.masksToBounds = true

        let tableView = HistoryTableView()
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.selectionHighlightStyle = .regular
        tableView.rowHeight = 80

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("history"))
        column.isEditable = false
        tableView.addTableColumn(column)

        tableView.delegate = context.coordinator
        tableView.dataSource = context.coordinator

        tableView.onConfirm = { row in
            guard row < context.coordinator.items.count else { return }
            onSelect(context.coordinator.items[row])
        }
        tableView.onDismiss = { onDismiss() }

        scrollView.documentView = tableView

        // Select first row
        DispatchQueue.main.async {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.window?.makeFirstResponder(tableView)
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.items = items
        context.coordinator.onSelect = onSelect
        context.coordinator.onDismiss = onDismiss

        guard let tableView = scrollView.documentView as? HistoryTableView else { return }
        tableView.onConfirm = { row in
            guard row < context.coordinator.items.count else { return }
            onSelect(context.coordinator.items[row])
        }
        tableView.onDismiss = { onDismiss() }
        tableView.reloadData()
    }

    func makeCoordinator() -> Coordinator { Coordinator(items: items, onSelect: onSelect, onDismiss: onDismiss) }

    // MARK: Coordinator

    class Coordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
        var items: [String]
        var onSelect: (String) -> Void
        var onDismiss: () -> Void

        init(items: [String], onSelect: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
            self.items = items
            self.onSelect = onSelect
            self.onDismiss = onDismiss
        }

        func numberOfRows(in tableView: NSTableView) -> Int { items.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let cell = HistoryCellView()

            let label = NSTextField(labelWithString: "")
            label.translatesAutoresizingMaskIntoConstraints = false
            label.font = NSFont.systemFont(ofSize: 14, weight: .regular)
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 4
            label.cell?.truncatesLastVisibleLine = true
            label.cell?.wraps = true

            // 空行を詰めてから表示（最大4行）
            let lines = items[row]
                .components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            label.stringValue = lines.prefix(8).joined(separator: "\n")

            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])

            return cell
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            HistoryRowView()
        }

    }
}

// MARK: - HistoryCellView (prevents text color inversion on selection)

private final class HistoryCellView: NSTableCellView {
    override var backgroundStyle: NSView.BackgroundStyle {
        get { .normal }
        set {}  // 選択時の文字色反転を防ぐ
    }
}

// MARK: - HistoryTableView (keyboard handling)

private final class HistoryTableView: NSTableView {
    var onConfirm: ((Int) -> Void)?
    var onDismiss: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: // Return / numpad Enter
            if selectedRow >= 0 { onConfirm?(selectedRow) }
        case 53: // ESC
            onDismiss?()
        case 48: // Tab — move selection down, wrap
            let next = selectedRow < numberOfRows - 1 ? selectedRow + 1 : 0
            selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
            scrollRowToVisible(next)
        default:
            super.keyDown(with: event)
        }
    }
}

// MARK: - HistoryRowView (transparent row background)

private final class HistoryRowView: NSTableRowView {
    override var isSelected: Bool {
        didSet { needsDisplay = true }
    }
    override func draw(_ dirtyRect: NSRect) {
        // 背景
        if isSelected {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
        } else {
            NSColor.clear.setFill()
        }
        bounds.fill()

        // 下線（選択状態でも消えないよう自前で描画）
        let sep = NSRect(x: 0, y: 0, width: bounds.width, height: 0.5)
        NSColor.separatorColor.withAlphaComponent(0.35).setFill()
        sep.fill()
    }
}

// MARK: - Drag handle

private struct DragHandleView: NSViewRepresentable {
    func makeNSView(context: Context) -> DragHandleNSView { DragHandleNSView() }
    func updateNSView(_ nsView: DragHandleNSView, context: Context) {}
}

private class DragHandleNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.07).setFill()
        bounds.fill()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) { NSCursor.openHand.push() }
    override func mouseExited(with event: NSEvent)  { NSCursor.pop() }
}

// MARK: - NSVisualEffectView wrapper

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

#Preview {
    ContentView()
        .frame(width: 640, height: 480)
}

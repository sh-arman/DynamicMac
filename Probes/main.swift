// Throwaway checks for the seven questions in IMPLEMENTATION_PLAN.md.
// Removed once the answers are recorded. Prints no clipboard content or file names.

import AppKit
import Carbon.HIToolbox

@MainActor
final class DropView: NSView {
    var onDrop: (URL) -> Void = { _ in }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let url = NSURL(from: sender.draggingPasteboard) as URL? else { return false }
        onDrop(url)
        return true
    }
}

@MainActor
final class Probe: NSObject, NSApplicationDelegate {
    private let output = NSTextView(frame: NSRect(x: 0, y: 0, width: 560, height: 260))
    private var window: NSWindow?
    private var panel: NSPanel?
    private var dragMonitor: Any?
    private var lastDragCount = NSPasteboard(name: .drag).changeCount

    func applicationDidFinishLaunching(_ notification: Notification) {
        log("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        for (index, screen) in NSScreen.screens.enumerated() {
            log(
                "screen \(index): frame \(screen.frame) visible \(screen.visibleFrame) safe top \(screen.safeAreaInsets.top)"
            )
            log(
                "  left \(String(describing: screen.auxiliaryTopLeftArea)) right \(String(describing: screen.auxiliaryTopRightArea))"
            )
        }
        registerHotKey()
        resolveBookmark()
        makeWindow()
        if CommandLine.arguments.contains("--auto") { runAutomatically() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func log(_ line: String) {
        print(line)
        fflush(stdout)
        output.string += line + "\n"
        output.scrollToEndOfDocument(nil)
    }

    private func makeWindow() {
        let actions: [(String, Selector)] = [
            ("1. Read clipboard in 5 s (switch apps and copy a word)", #selector(readClipboardLater)),
            ("2. Show or hide the island panel", #selector(togglePanel)),
            ("3. Ask for permission to post keys", #selector(requestPosting)),
            ("3. Paste in 5 s (click into a text field)", #selector(pasteLater)),
            ("4. Watch file drags for 30 s", #selector(watchDrags)),
            ("7. Forget the saved file", #selector(forgetBookmark)),
        ]
        let buttons = actions.map { NSButton(title: $0.0, target: self, action: $0.1) }
        let hint = NSTextField(
            wrappingLabelWithString:
                "5. Press Control-Option-Command-P in any app.\n7. Drop a file on this window, quit, then open the probe again."
        )
        let scroll = NSScrollView(frame: output.frame)
        output.isEditable = false
        scroll.documentView = output
        scroll.hasVerticalScroller = true
        scroll.heightAnchor.constraint(equalToConstant: 260).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 560).isActive = true

        let stack = NSStackView(views: buttons + [hint, scroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = DropView()
        content.registerForDraggedTypes([.fileURL])
        content.onDrop = { [weak self] in self?.saveBookmark($0) }
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "DynamicMac Probe"
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate()
    }

    private func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            action()
        }
    }

    // 1
    @objc private func readClipboardLater() { after(5) { self.readClipboard() } }

    private func readClipboard() {
        let pasteboard = NSPasteboard.general
        if #available(macOS 15.4, *) { log("1: access before \(pasteboard.accessBehavior.rawValue)") }
        log("1: active \(NSApp.isActive), count \(pasteboard.changeCount), types \(pasteboard.types?.count ?? -1)")
        let start = ContinuousClock.now
        let length = pasteboard.string(forType: .string)?.count
        log("1: read \(length.map { "\($0) characters" } ?? "nothing") in \(ContinuousClock.now - start)")
        if #available(macOS 15.4, *) { log("1: access after \(pasteboard.accessBehavior.rawValue)") }
    }

    // 2 and 6
    @objc private func togglePanel() {
        if let panel {
            panel.close()
            self.panel = nil
            return
        }
        guard let screen = NSScreen.main else { return }
        let size = NSSize(width: 320, height: max(screen.safeAreaInsets.top, 32))
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width,
            height: size.height)
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .black
        panel.hidesOnDeactivate = false
        let button = NSButton(title: "Panel button", target: self, action: #selector(panelClicked))
        button.bezelColor = .white
        button.frame = NSRect(x: 8, y: 4, width: 110, height: 24)
        panel.contentView?.addSubview(button)
        panel.orderFrontRegardless()
        self.panel = panel
        log("2: asked for \(frame), got \(panel.frame), level \(panel.level.rawValue)")
        after(1) { self.reportPanelOrder() }
    }

    private func reportPanelOrder() {
        guard let panel else { return }
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let above = info.prefix { ($0[kCGWindowNumber as String] as? Int) != panel.windowNumber }
        let owners = above.compactMap { item -> String? in
            guard let bounds = item[kCGWindowBounds as String] as? [String: CGFloat], bounds["Y"] == 0 else {
                return nil
            }
            return "\(item[kCGWindowOwnerName as String] ?? "?")@\(item[kCGWindowLayer as String] ?? "?")"
        }
        log("2: visible \(panel.occlusionState.contains(.visible)), top-edge windows above it: \(owners)")
    }

    @objc private func panelClicked() {
        log("6: panel button clicked, app active \(NSApp.isActive), panel key \(panel?.isKeyWindow ?? false)")
    }

    // 3
    @objc private func requestPosting() {
        log("3: allowed before \(CGPreflightPostEventAccess()), request returned \(CGRequestPostEventAccess())")
    }

    @objc private func pasteLater() { after(5) { self.paste() } }

    private func paste() {
        log("3: allowed \(CGPreflightPostEventAccess()), app active \(NSApp.isActive)")
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }

    // 4
    @objc private func watchDrags() {
        guard dragMonitor == nil else { return }
        lastDragCount = NSPasteboard(name: .drag).changeCount
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragMoved() }
        }
        log("4: watching, monitor \(dragMonitor == nil ? "refused" : "installed")")
        after(30) {
            self.dragMonitor.map(NSEvent.removeMonitor)
            self.dragMonitor = nil
            self.log("4: stopped")
        }
    }

    private func dragMoved() {
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != lastDragCount else { return }
        lastDragCount = pasteboard.changeCount
        log("4: drag started elsewhere, holds files \(pasteboard.types?.contains(.fileURL) ?? false)")
    }

    // 5
    private func registerHotKey() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                guard let context else { return noErr }
                let probe = Unmanaged<Probe>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { probe.log("5: hotkey received, app active \(NSApp.isActive)") }
                return noErr
            }, 1, &pressed, context, nil)
        var hotKey: EventHotKeyRef?
        let registered = RegisterEventHotKey(
            UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey | cmdKey),
            EventHotKeyID(signature: 0x444D_4143, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        log("5: handler \(installed), register \(registered) (0 means accepted)")
    }

    // 7
    private func saveBookmark(_ url: URL) {
        do {
            UserDefaults.standard.set(try url.bookmarkData(options: .withSecurityScope), forKey: "bookmark")
            log("7: saved. Quit and reopen the probe.")
        } catch {
            log("7: save failed, code \((error as NSError).code)")
        }
    }

    private func resolveBookmark() {
        guard let data = UserDefaults.standard.data(forKey: "bookmark") else { return log("7: no saved file yet") }
        do {
            var isStale = false
            let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            log("7: resolved, stale \(isStale), access \(hasAccess), read \(try Data(contentsOf: url).count) bytes")
        } catch {
            log("7: resolve failed, code \((error as NSError).code)")
        }
    }

    @objc private func forgetBookmark() {
        UserDefaults.standard.removeObject(forKey: "bookmark")
        log("7: forgotten")
    }

    private func runAutomatically() {
        togglePanel()
        watchDrags()
        log("3: allowed \(CGPreflightPostEventAccess())")
        after(2) {
            NSApp.hide(nil)
            self.after(2) {
                self.readClipboard()
                NSApp.terminate(nil)
            }
        }
    }
}

let app = NSApplication.shared
let probe = Probe()
app.delegate = probe
app.setActivationPolicy(.regular)
app.run()

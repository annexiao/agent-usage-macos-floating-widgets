import AppKit
import ServiceManagement
import UsageCore

// Same size, corner and layer as Audio Switcher (skills/macos-floating-widget).
let widgetSize: CGFloat = 163
let widgetCorner: CGFloat = 27
let inset: CGFloat = 14
let contentWidth = widgetSize - 2 * inset   // 135 pt

let claudeSnapshotURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["USAGE_CLAUDE_FILE"]
    ?? (claudeSnapshotFile as NSString).expandingTildeInPath)
let codexSessionsURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["USAGE_CODEX_DIR"]
    ?? NSHomeDirectory() + "/.codex/sessions")

enum Source {
    case claude, codex
    /// The product's own monochrome menu-bar icon, if its desktop app is installed.
    var logoPath: String {
        switch self {
        case .claude: return "/Applications/Claude.app/Contents/Resources/TrayIconTemplate@3x.png"
        case .codex: return "/Applications/ChatGPT.app/Contents/Resources/chatgptTemplate@2x.png"
        }
    }
    /// Claude's icon has more margin, so it is drawn larger to look the same size.
    var logoSize: CGFloat { self == .claude ? 20 : 15 }
    func read(now: Date) -> BarState {
        switch self {
        case .claude: return claudeState(fileData: try? Data(contentsOf: claudeSnapshotURL), expectedAccount: expectedClaudeAccount, now: now)
        case .codex: return codexState(sessionsDir: codexSessionsURL, now: now)
        }
    }
}

func readStates(now: Date) -> [BarState] { sources.map { $0.read(now: now) } }

/// The used percentage both surfaces show: clamped to 0...100 and rounded once.
func shownPercent(_ p: Double) -> Int { Int(min(max(p, 0), 100).rounded()) }

/// `Usage --print` line, e.g. `Claude  33% used · 67% left (resets 12-23 13:00) · 5m ago`.
func printLine(_ s: BarState, now: Date) -> String {
    switch displayState(s, now: now) {
    case .reading(let r):
        // Round once and derive the rest, so the two always add up to 100.
        let used = shownPercent(r.usedPercent)
        let left = 100 - used
        return "\(r.label)  \(used)% used · \(left)% left (resets \(resetText(r.resetsAt))) · \(ageText(now.timeIntervalSince(r.observedAt)))"
    case .resetSinceSeen(let l, let seen):
        return "\(l)  reset, no reading since (last seen \(ageText(now.timeIntervalSince(seen))))"
    case .unavailable(let l, let m):
        return "\(l)  \(m)"
    }
}

final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// A button that takes the first click even though the panel is draggable by its background.
final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The product's own monochrome menu-bar icon (a "Template" image: shape only), filled with `color`.
func templateLogo(_ path: String, color: NSColor) -> NSImage? {
    guard let src = NSImage(contentsOfFile: path) else { return nil }
    let size = NSSize(width: 16, height: 16)
    return NSImage(size: size, flipped: false) { rect in
        src.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        color.setFill()
        rect.fill(using: .sourceAtop)
        return true
    }
}

/// One bar: logo and the used percentage, the track (used = solid from the left, left over = hollow), then reset time and age.
final class BarView: NSView {
    /// The product's own logo stands in for the name; text if the app is gone.
    var logo: NSImage?
    /// Claude's menu-bar icon has more empty margin than ChatGPT's, so it is drawn larger to look the same size.
    var logoSize: CGFloat = 15
    var state: BarState = .unavailable(label: "", message: "") { didSet { needsDisplay = true; toolTip = state.label } }
    var now = Date() { didSet { needsDisplay = true } }
    static let height: CGFloat = 44

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        // 11.5 regular, white 0.9 for the main line; 9.5 for the small line.
        let big: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
                                                   .foregroundColor: NSColor.white.withAlphaComponent(0.9)]
        let small: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9.5),
                                                     .foregroundColor: NSColor.white.withAlphaComponent(0.55)]
        func left(_ s: String, _ a: [NSAttributedString.Key: Any], y: CGFloat) {
            (s as NSString).draw(at: NSPoint(x: 0, y: y), withAttributes: a)
        }
        func right(_ s: String, _ a: [NSAttributedString.Key: Any], y: CGFloat) {
            let size = (s as NSString).size(withAttributes: a)
            (s as NSString).draw(at: NSPoint(x: w - size.width, y: y), withAttributes: a)
        }

        if let logo {
            let o = (15 - logoSize) / 2
            logo.draw(in: NSRect(x: o, y: o, width: logoSize, height: logoSize), from: .zero, operation: .sourceOver, fraction: 1,
                      respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        } else {
            left(state.label, big, y: 0)
        }
        // Hollow track: what is left. A solid white fill grows from the left as usage is spent.
        let track = NSBezierPath(roundedRect: NSRect(x: 0.5, y: 20.5, width: w - 1, height: 7), xRadius: 3.5, yRadius: 3.5)
        NSColor.white.withAlphaComponent(0.06).setFill(); track.fill()
        NSColor.white.withAlphaComponent(0.4).setStroke(); track.lineWidth = 1; track.stroke()

        switch displayState(state, now: now) {
        case .reading(let r):
            let remaining = remainingFraction(usedPercent: r.usedPercent)
            let stale = now.timeIntervalSince(r.observedAt) > 24 * 3600
            let alpha: CGFloat = stale ? 0.5 : 1
            // Used, not left, as a bare percentage: the bar tracks progress toward 100%, so nothing warns as it fills.
            right("\(shownPercent(r.usedPercent))%", big, y: 0)
            let used = 1 - remaining
            if used > 0 {
                NSColor.white.withAlphaComponent(0.85 * alpha).setFill()
                let fill = NSRect(x: 0, y: 20, width: max(8, w * used), height: 8)
                NSBezierPath(roundedRect: fill, xRadius: 4, yRadius: 4).fill()
            }
            left("resets \(countdownText(to: r.resetsAt, now: now))", small, y: 32)
            right(ageText(now.timeIntervalSince(r.observedAt)), small, y: 32)
        case .resetSinceSeen:
            left("reset, no reading since", small, y: 32)
        case .unavailable(_, let message):
            left(message, small, y: 32)
        }
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    var window: WidgetPanel!
    let title = NSTextField(labelWithString: "USAGE")
    let updated = NSTextField(labelWithString: "")
    let refreshButton = FirstClickButton()
    let bars = sources.map { _ in BarView() }
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    var lastRefresh: Date?
    var reading = false
    let idleAlpha: CGFloat = 0.92

    func applicationDidFinishLaunching(_ n: Notification) {
        window = WidgetPanel(contentRect: NSRect(x: 0, y: 0, width: widgetSize, height: widgetSize),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false   // a borderless window's shadow draws a dark rim the system widgets lack
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.alphaValue = idleAlpha
        window.appearance = NSAppearance(named: .darkAqua)

        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: widgetSize, height: widgetSize))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        let r = widgetCorner
        let mask = NSImage(size: NSSize(width: 2 * r + 1, height: 2 * r + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        mask.resizingMode = .stretch
        bg.maskImage = mask

        // Header: title left, last refresh time and the refresh button right.
        let headerY = widgetSize - inset - 14
        title.font = .systemFont(ofSize: 9.5, weight: .semibold)
        title.textColor = .secondaryLabelColor
        title.frame = NSRect(x: inset, y: headerY, width: 60, height: 14)
        refreshButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh")
        refreshButton.isBordered = false
        refreshButton.wantsLayer = true
        refreshButton.contentTintColor = NSColor.white.withAlphaComponent(0.6)
        refreshButton.target = self
        refreshButton.action = #selector(refreshNow)
        refreshButton.toolTip = "Refresh now"
        refreshButton.frame = NSRect(x: widgetSize - inset - 14, y: headerY, width: 14, height: 14)
        updated.font = .monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold)
        updated.textColor = .secondaryLabelColor
        updated.alignment = .right
        updated.toolTip = "Last refresh"
        updated.frame = NSRect(x: widgetSize - inset - 14 - 4 - 50, y: headerY, width: 50, height: 14)
        for v in [title, updated, refreshButton] as [NSView] { bg.addSubview(v) }

        // Two bars, spread over the space under the header.
        let top = headerY - 14
        for (b, src) in zip(bars, sources) {
            b.logo = templateLogo(src.logoPath, color: NSColor.white.withAlphaComponent(0.9))
            b.logoSize = src.logoSize
        }
        for (i, b) in bars.enumerated() {
            b.frame = NSRect(x: inset, y: top - BarView.height - CGFloat(i) * (BarView.height + 14),
                             width: contentWidth, height: BarView.height)
            bg.addSubview(b)
        }
        window.contentView = bg

        bg.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(NSMenuItem(title: "Refresh", action: #selector(refreshNow), keyEquivalent: "r"))
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Usage", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for item in menu.items where item.action == #selector(refreshNow) { item.target = self }
        bg.menu = menu

        // Position: a saved top-left point, restored only if it is on a connected screen.
        let d = UserDefaults.standard
        let saved = NSPoint(x: d.double(forKey: "widgetLeft"), y: d.double(forKey: "widgetTop"))
        if d.object(forKey: "widgetLeft") != nil,
           NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: saved.x + 20, y: saved.y - 20)) }) {
            window.setFrameTopLeftPoint(saved)
        } else if let s = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(x: s.maxX - widgetSize - 24, y: s.maxY - widgetSize - 48))
        }
        window.delegate = self

        // Always read once at launch, whatever the hour.
        refresh()

        // USAGE_SNAPSHOT=<png>: once the first read has finished and the window has laid out, render
        // it to the file and quit (verification hook). Exit 1 if the picture could not be taken.
        if let path = ProcessInfo.processInfo.environment["USAGE_SNAPSHOT"] {
            window.alphaValue = 1
            window.orderFrontRegardless()
            // An old picture must not pass for a new one: remove a file there, refuse anything else.
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir) {
                if isDir.boolValue || (try? FileManager.default.removeItem(atPath: path)) == nil {
                    FileHandle.standardError.write("Cannot replace \(path); give a new file name\n".data(using: .utf8)!); exit(1)
                }
            }
            func captureWhenRead() {
                if reading { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { captureWhenRead() }; return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let t = Process()
                    t.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                    t.arguments = ["-x", "-o", "-l", "\(self.window.windowNumber)", path]
                    let ok = (try? t.run()) != nil && { t.waitUntilExit(); return t.terminationStatus == 0 }()
                        && FileManager.default.fileExists(atPath: path)
                    if !ok { FileHandle.standardError.write("Could not capture the window to \(path)\n".data(using: .utf8)!) }
                    exit(ok ? 0 : 1)
                }
            }
            captureWhenRead()
            return
        }
        window.orderFrontRegardless()
        // Every minute: redraw the ages, and refresh if an hour has passed outside quiet hours.
        // Comparing elapsed time (not a one-hour Timer) means sleep and wake need no special case.
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            if shouldAutoRefresh(now: Date(), lastRefresh: self.lastRefresh, quiet: quietHours) { self.refresh() }
            else { self.redraw() }
        }
    }

    /// The button: spin the arrow once so a click always shows, even when the minute and the numbers stay the same.
    @objc func refreshNow() {
        if let l = refreshButton.layer {
            // Rotate around the center: AppKit puts a view layer's anchor at its corner.
            l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            l.position = CGPoint(x: refreshButton.frame.midX, y: refreshButton.frame.midY)
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0; spin.toValue = -2 * Double.pi; spin.duration = 0.6
            l.add(spin, forKey: "spin")
        }
        refresh()
    }

    func refresh() {
        guard !reading else { return }
        reading = true
        DispatchQueue.global(qos: .utility).async {
            let now = Date()
            let states = readStates(now: now)
            DispatchQueue.main.async {
                for (b, s) in zip(self.bars, states) { b.state = s }
                self.lastRefresh = now
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: "lastRefresh")   // read by checks without the UI
                self.reading = false
                self.redraw()
            }
        }
    }

    func redraw() {
        let now = Date()
        for b in bars { b.now = now }
        updated.stringValue = lastRefresh.map { refreshTimeText($0) } ?? ""
    }

    @objc func mouseEntered(with e: NSEvent) { window.animator().alphaValue = 1 }
    @objc func mouseExited(with e: NSEvent) { window.animator().alphaValue = idleAlpha }

    func windowDidMove(_ n: Notification) {
        UserDefaults.standard.set(window.frame.minX, forKey: "widgetLeft")
        UserDefaults.standard.set(window.frame.maxY, forKey: "widgetTop")
    }

    func menuWillOpen(_ menu: NSMenu) {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        if svc.status == .enabled { try? svc.unregister() } else { try? svc.register() }
    }
}

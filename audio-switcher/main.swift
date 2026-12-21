// Audio switcher: a small desktop widget (icons only: one row per preset, an OUTPUT and an INPUT column) that shows which preset is in use
// (highlight stays visible whether or not the widget has focus) and switches in one click.
import AppKit
import CoreAudio
import ServiceManagement

// MARK: - CoreAudio helpers

let sys = AudioObjectID(kAudioObjectSystemObject)

func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func allDevices() -> [AudioDeviceID] {
    var a = addr(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == noErr else { return [] }
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(sys, &a, 0, nil, &size, &ids) == noErr else { return [] }
    return ids
}

func deviceName(_ id: AudioDeviceID) -> String {
    var a = addr(kAudioObjectPropertyName)
    var n: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &n) == noErr, let s = n?.takeRetainedValue() else { return "?" }
    return s as String
}

func hasStreams(_ id: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Bool {
    var a = addr(kAudioDevicePropertyStreams, scope)
    var size: UInt32 = 0
    return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr && size > 0
}

enum Kind { case output, input, system
    var selector: AudioObjectPropertySelector {
        switch self {
        case .output: return kAudioHardwarePropertyDefaultOutputDevice
        case .input: return kAudioHardwarePropertyDefaultInputDevice
        case .system: return kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
    var scope: AudioObjectPropertyScope { self == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput }
}

func findDevice(_ name: String, _ kind: Kind) -> AudioDeviceID? {
    allDevices().first { deviceName($0) == name && hasStreams($0, kind.scope) }
}

func currentName(_ kind: Kind) -> String {
    var a = addr(kind.selector)
    var id = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(sys, &a, 0, nil, &size, &id) == noErr else { return "?" }
    return deviceName(id)
}

struct SwitchError: Error { let message: String }

func setDefault(_ name: String, _ kind: Kind) throws {
    guard var id = findDevice(name, kind) else { throw SwitchError(message: "\(name) isn't available right now.") }
    var a = addr(kind.selector)
    let st = AudioObjectSetPropertyData(sys, &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
    if st != noErr { throw SwitchError(message: "macOS refused to switch to \(name) (code \(st)).") }
}

// MARK: - Presets (the devices and rows themselves are in Config.swift)

// Which picture stands for a device in the widget's two columns.
enum DeviceIcon { case headset, airpods, speaker, mac }

// A Bluetooth device is connected first (with blueutil) when macOS doesn't list it as a sound device.
struct Bluetooth {
    let address: String   // from `system_profiler SPBluetoothDataType`, e.g. "aa-bb-cc-dd-ee-ff"
    let hint: String      // what to do when it still doesn't show up, e.g. "Turn the speaker on"
}

struct Device {
    let name: String      // exactly as macOS lists it (`system_profiler SPAudioDataType`)
    let label: String     // short name for status text in the narrow widget
    let icon: DeviceIcon
    var bluetooth: Bluetooth? = nil
}

struct Preset {
    let title: String          // not drawn; used for the tooltip, error text and `--apply <title>`
    let outputDevice: Device
    let inputDevice: Device
    // Only what the two icons cannot show; nil otherwise. Opened by the small icon beside the row.
    let oddity: String?
    let oddityIcon: String     // SF Symbol for that small icon

    init(title: String, output: Device, input: Device, oddity: String? = nil, oddityIcon: String = "info.circle") {
        self.title = title; outputDevice = output; inputDevice = input
        self.oddity = oddity; self.oddityIcon = oddityIcon
    }
    var output: String { outputDevice.name }
    var input: String { inputDevice.name }
    var outputIcon: DeviceIcon { outputDevice.icon }
    var inputIcon: DeviceIcon { inputDevice.icon }
}

func waitForDevice(_ name: String, _ kind: Kind, seconds: Double) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if findDevice(name, kind) != nil { return true }
        Thread.sleep(forTimeInterval: 0.5)
    }
    return false
}

/// A paired Bluetooth device that is not connected yet is not a sound device yet: connect it with
/// blueutil, then wait for macOS to list it as an output (or input). Does nothing for other devices.
func connectIfNeeded(_ d: Device, _ kind: Kind, for title: String, alreadyAsked: inout Set<String>) throws {
    guard let bt = d.bluetooth, findDevice(d.name, kind) == nil else { return }
    // The same headset as output and mic: ask blueutil once, then only wait for the mic to appear.
    if alreadyAsked.contains(bt.address) {
        if waitForDevice(d.name, kind, seconds: 10) { return }
        throw SwitchError(message: "\(d.label) isn't available as a sound device. \(bt.hint), then try again.")
    }
    alreadyAsked.insert(bt.address)
    // Homebrew puts it in /opt/homebrew on Apple silicon and /usr/local on Intel Macs.
    // install.sh checks the same two places.
    let paths = ["/opt/homebrew/bin/blueutil", "/usr/local/bin/blueutil"]
    guard let tool = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        throw SwitchError(message: "\(title) needs blueutil to connect. Run: brew install blueutil")
    }
    let task = Process()
    task.executableURL = URL(fileURLWithPath: tool)
    task.arguments = ["--connect", bt.address]
    do { try task.run() } catch {
        throw SwitchError(message: "Could not run blueutil: \(error.localizedDescription)")
    }
    // A blueutil that hangs (Bluetooth stuck, a permission prompt nobody answers) must not leave the
    // widget on "Switching…": give it 15 s, then stop it and say so.
    let deadline = Date().addingTimeInterval(15)
    while task.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
    if task.isRunning {
        task.terminate()
        throw SwitchError(message: "Connecting \(d.label) took too long. \(bt.hint), then try again.")
    }
    // Whether the device shows up decides, not blueutil's exit code: it can report a failure for a
    // device that connects anyway.
    if waitForDevice(d.name, kind, seconds: task.terminationStatus == 0 ? 10 : 4) { return }
    if task.terminationStatus != 0 {
        throw SwitchError(message: "Could not connect \(d.label). \(bt.hint), then try again. "
            + "If Bluetooth is on and it still fails, allow Bluetooth for Audio Switcher in System Settings > Privacy & Security.")
    }
    throw SwitchError(message: "\(d.label) isn't available as a sound device. \(bt.hint), then try again.")
}

func apply(_ p: Preset) throws {
    // Both ends of the row: a Bluetooth microphone is connected too, not only a Bluetooth speaker.
    var asked = Set<String>()
    try connectIfNeeded(p.outputDevice, .output, for: p.title, alreadyAsked: &asked)
    try connectIfNeeded(p.inputDevice, .input, for: p.title, alreadyAsked: &asked)
    // Sound, then mic, then alert sounds. If a later step fails, say what did change, so the user
    // knows which part is in effect.
    try setDefault(p.output, .output)
    do { try setDefault(p.input, .input) } catch let e as SwitchError {
        throw SwitchError(message: "Sound is on \(shortName(p.output)), but the mic did not switch. \(e.message)")
    }
    do { try setDefault(p.output, .system) } catch {
        throw SwitchError(message: "Sound and mic switched; alert sounds stayed on the previous device.")
    }
}

// MARK: - UI

// Same footprint as a macOS small desktop widget (measured: 163pt square, ~27pt corners).
let widgetWidth: CGFloat = 163
let widgetCorner: CGFloat = 27
// Four rows fit the 163pt square at 24pt each (28pt rows made the widget 191pt tall).
let rowHeight: CGFloat = 24

// A short label for a device, so warnings fit on one line of a narrow widget.
func shortName(_ device: String) -> String {
    for p in presets {
        for d in [p.outputDevice, p.inputDevice] where d.name == device { return d.label }
    }
    return device
}

// A small portable Bluetooth speaker seen from the front: a lying capsule with a round driver at
// each end and a carry strap on top. Drawn here because no system symbol has this shape.
func speakerIcon() -> NSImage {
    let img = NSImage(size: NSSize(width: 24, height: 16), flipped: false) { _ in
        NSColor.black.setStroke(); NSColor.black.setFill()
        let body = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 1.5, width: 21, height: 9.5), xRadius: 4.75, yRadius: 4.75)
        body.lineWidth = 1.4; body.stroke()
        NSBezierPath(ovalIn: NSRect(x: 4.2, y: 4.2, width: 4, height: 4)).fill()
        NSBezierPath(ovalIn: NSRect(x: 15.8, y: 4.2, width: 4, height: 4)).fill()
        let strap = NSBezierPath()
        strap.move(to: NSPoint(x: 7, y: 11))
        strap.curve(to: NSPoint(x: 17, y: 11), controlPoint1: NSPoint(x: 8.5, y: 15.6), controlPoint2: NSPoint(x: 15.5, y: 15.6))
        strap.lineWidth = 1.4; strap.lineCapStyle = .round; strap.stroke()
        return true
    }
    img.isTemplate = true
    return img
}

// System symbols, first name this macOS has; the speaker is drawn above.
func image(for icon: DeviceIcon) -> NSImage {
    let names: [String]
    switch icon {
    case .headset: names = ["headset", "headphones"]
    case .airpods: names = ["airpodspro", "airpods"]
    case .mac: names = ["macbook", "laptopcomputer"]
    case .speaker: return speakerIcon()
    }
    let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
    for n in names {
        if let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) { return i }
    }
    return NSImage(systemSymbolName: "questionmark", accessibilityDescription: nil)!
}

// Borderless panel that takes clicks without activating the app,
// so it never steals focus from what you are typing in.
final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// A preset row: draws its own "in use" fill, so the highlight does not depend on
// window focus (the default-button style only shows in the key window).
final class PresetButton: NSButton {
    // Output icon in the left half, input icon in the right half, under the two column headings.
    let outputView = NSImageView()
    let inputView = NSImageView()
    var isCurrent = false { didSet { restyle() } }
    var hovering = false { didSet { restyle() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 9
        focusRingType = .none
        heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        title = ""
        for (v, at) in [(outputView, CGFloat(0.25)), (inputView, CGFloat(0.75))] {
            v.translatesAutoresizingMaskIntoConstraints = false
            v.imageScaling = .scaleNone
            addSubview(v)
            NSLayoutConstraint(item: v, attribute: .centerX, relatedBy: .equal, toItem: self, attribute: .trailing, multiplier: at, constant: 0).isActive = true
            v.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    // The whole row is one click target; the icon views must not take the click.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with e: NSEvent) { hovering = true }
    override func mouseExited(with e: NSEvent) { hovering = false }

    func restyle() {
        // The row in use: a brighter translucent white fill, icons stay white.
        let bg: NSColor = isCurrent ? NSColor.white.withAlphaComponent(0.34)
            : NSColor.white.withAlphaComponent(hovering ? 0.16 : 0.06)
        layer?.backgroundColor = bg.cgColor
        let tint = NSColor.white.withAlphaComponent(isCurrent ? 1 : 0.85)
        outputView.contentTintColor = tint
        inputView.contentTintColor = tint
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    var window: WidgetPanel!
    let header = NSTextField(labelWithString: "")          // status line; hidden when there is nothing to say
    let outputHeading = NSTextField(labelWithString: "OUTPUT")
    let inputHeading = NSTextField(labelWithString: "INPUT")
    let headerBox = NSView()
    var headerFlash: (text: String, color: NSColor)?
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    var flashTimer: Timer?
    let toastLabel = NSTextField(wrappingLabelWithString: "")
    var buttons: [PresetButton] = []
    var infoButtons: [Int: NSButton] = [:]
    var notes: [Int: NSTextField] = [:]
    var toastTimer: Timer?
    var busy = false
    let idleAlpha: CGFloat = 0.92

    func applicationDidFinishLaunching(_ n: Notification) {
        window = WidgetPanel(contentRect: NSRect(x: 0, y: 0, width: widgetWidth, height: 160),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        // No window shadow: on a borderless window it draws a dark 1pt rim around the rounded shape,
        // which the system widgets do not have.
        window.hasShadow = false
        // Desktop layer, like the system widgets: one above Finder's desktop icons (so clicks reach it),
        // below every normal window.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        // .stationary: stays put when macOS reveals the desktop (click wallpaper / Show Desktop),
        // the way the system widgets do, instead of being swept aside with normal windows.
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.alphaValue = idleAlpha
        window.appearance = NSAppearance(named: .darkAqua)

        let bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        // A behind-window blur ignores layer corner rounding, which left square edges showing;
        // a mask image is what actually cuts the blur (and the window shadow) to the rounded shape.
        let r = widgetCorner
        let mask = NSImage(size: NSSize(width: 2 * r + 1, height: 2 * r + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        mask.resizingMode = .stretch
        bg.maskImage = mask

        header.font = .systemFont(ofSize: 11, weight: .semibold)
        header.textColor = .secondaryLabelColor
        header.lineBreakMode = .byTruncatingTail
        toastLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        toastLabel.maximumNumberOfLines = 4
        toastLabel.preferredMaxLayoutWidth = widgetWidth - 28

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 5
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        // The headings sit over the two icon columns of the rows (a row's button is 22pt narrower
        // than the header: 4pt gap + the 18pt slot for the small note icon).
        let buttonWidth = widgetWidth - 28 - 22
        headerBox.translatesAutoresizingMaskIntoConstraints = false
        headerBox.widthAnchor.constraint(equalToConstant: widgetWidth - 28).isActive = true
        headerBox.heightAnchor.constraint(equalToConstant: 14).isActive = true
        for (l, at) in [(outputHeading, CGFloat(0.25)), (inputHeading, CGFloat(0.75))] {
            l.font = .systemFont(ofSize: 9.5, weight: .semibold)
            l.textColor = .secondaryLabelColor
            l.translatesAutoresizingMaskIntoConstraints = false
            headerBox.addSubview(l)
            l.centerXAnchor.constraint(equalTo: headerBox.leadingAnchor, constant: buttonWidth * at).isActive = true
            l.centerYAnchor.constraint(equalTo: headerBox.centerYAnchor).isActive = true
        }
        header.translatesAutoresizingMaskIntoConstraints = false
        headerBox.addSubview(header)
        header.leadingAnchor.constraint(equalTo: headerBox.leadingAnchor).isActive = true
        header.trailingAnchor.constraint(equalTo: headerBox.trailingAnchor).isActive = true
        header.centerYAnchor.constraint(equalTo: headerBox.centerYAnchor).isActive = true
        stack.addArrangedSubview(headerBox)

        for (i, p) in presets.enumerated() {
            let b = PresetButton(frame: .zero)
            b.outputView.image = image(for: p.outputIcon)
            b.inputView.image = image(for: p.inputIcon)
            b.toolTip = p.title
            b.setAccessibilityLabel(p.title)
            b.tag = i
            b.target = self
            b.action = #selector(pick(_:))
            b.restyle()
            b.setContentHuggingPriority(.defaultLow, for: .horizontal)
            b.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            buttons.append(b)

            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 4
            row.distribution = .fill
            row.addArrangedSubview(b)
            if p.oddity != nil {
                // The note lives behind a small icon so the widget stays small.
                // An unknown symbol name falls back to info.circle instead of crashing at launch.
                let noteImage = NSImage(systemSymbolName: p.oddityIcon, accessibilityDescription: "Note")
                    ?? NSImage(systemSymbolName: "info.circle", accessibilityDescription: "Note")!
                let info = NSButton(image: noteImage,
                                    target: self, action: #selector(showInfo(_:)))
                info.isBordered = false
                info.contentTintColor = NSColor.white.withAlphaComponent(0.55)
                info.tag = i
                info.widthAnchor.constraint(equalToConstant: 18).isActive = true
                infoButtons[i] = info
                row.addArrangedSubview(info)
            } else {
                let spacer = NSView()
                spacer.widthAnchor.constraint(equalToConstant: 18).isActive = true
                row.addArrangedSubview(spacer)
            }
            row.widthAnchor.constraint(equalToConstant: widgetWidth - 28).isActive = true
            stack.addArrangedSubview(row)
            if let odd = p.oddity {
                let note = NSTextField(wrappingLabelWithString: odd)
                note.font = .systemFont(ofSize: 11)
                note.textColor = .secondaryLabelColor
                note.preferredMaxLayoutWidth = widgetWidth - 36
                note.isHidden = true
                notes[i] = note
                stack.addArrangedSubview(note)
            }
        }
        stack.addArrangedSubview(toastLabel)
        toastLabel.isHidden = true

        bg.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bg.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bg.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bg.topAnchor),
            stack.bottomAnchor.constraint(equalTo: bg.bottomAnchor),
        ])
        window.contentView = bg
        // Square at rest: whatever height the rows don't use goes between the header and the rows.
        stack.setCustomSpacing(0, after: headerBox)
        let gap = max(8, widgetWidth - bg.fittingSize.height)
        stack.setCustomSpacing(gap, after: headerBox)

        // Fully opaque while the pointer is over the widget, translucent otherwise.
        bg.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))

        let menu = NSMenu()
        menu.delegate = self
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Audio Switcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        bg.menu = menu

        refresh()
        // Position is saved as a plain top-left point, not with setFrameAutosaveName: AppKit's autosave
        // also stores the screen's visible frame, and when that no longer matches (menu bar / Dock area
        // changed) it moved the widget to whichever screen was main, so it reopened on the wrong monitor.
        let d = UserDefaults.standard
        let saved = NSPoint(x: d.double(forKey: "widgetLeft"), y: d.double(forKey: "widgetTop"))
        if d.object(forKey: "widgetLeft") != nil,
           NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: saved.x + 20, y: saved.y - 20)) }) {
            window.setFrameTopLeftPoint(saved)
        } else if let s = NSScreen.main?.visibleFrame {
            // First launch, or the saved spot is on a monitor that isn't connected: top-right of the main screen.
            window.setFrameTopLeftPoint(NSPoint(x: s.maxX - widgetWidth - 24, y: s.maxY - 24))
        }
        window.delegate = self

        // Verification hooks (render to a file and quit, without taking focus):
        //   AUDIO_SNAPSHOT=<png>                the widget
        //   AUDIO_SNAPSHOT_TOAST=<text>         ...with a toast line showing
        //   AUDIO_SNAPSHOT_INFO=<preset index>  ...with that row's note open
        let env = ProcessInfo.processInfo.environment
        if let path = env["AUDIO_SNAPSHOT"] {
            window.alphaValue = 1
            if let t = env["AUDIO_SNAPSHOT_TOAST"] { flash(t, color: .systemGreen, seconds: nil) }
            window.orderFrontRegardless()
            if let s = env["AUDIO_SNAPSHOT_INFO"], let i = Int(s), let b = infoButtons[i] { showInfo(b) }
            // Let the one-second refresh run a few times first: a bug that only shows up after
            // repeated refreshes (labels drifting out of view) slipped past a single-refresh snapshot.
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                let ok = self.capture(self.window.windowNumber, path)
                if !ok { FileHandle.standardError.write("Could not capture the window to \(path)\n".data(using: .utf8)!) }
                exit(ok ? 0 : 1)
            }
            return
        }
        window.orderFrontRegardless()
        // Re-read every second so the highlight follows changes made elsewhere
        // (macOS auto-switching to AirPods, the Sound menu, unplugging the receiver).
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    /// Render one window to a PNG. False if screencapture could not run or wrote nothing.
    @discardableResult
    func capture(_ windowNumber: Int, _ path: String) -> Bool {
        // An old picture must not pass for a new one: remove a file there, refuse anything else.
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir) {
            if isDir.boolValue || (try? FileManager.default.removeItem(atPath: path)) == nil { return false }
        }
        let t = Process()
        t.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        t.arguments = ["-x", "-o", "-l", "\(windowNumber)", path]
        guard (try? t.run()) != nil else { return false }
        t.waitUntilExit()
        return t.terminationStatus == 0 && FileManager.default.fileExists(atPath: path)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    @objc func mouseEntered(with e: NSEvent) { window.animator().alphaValue = 1 }
    @objc func mouseExited(with e: NSEvent) { window.animator().alphaValue = idleAlpha }

    // Keep the top edge where you put it when the widget grows or shrinks.
    func fit() {
        let size = window.contentView!.fittingSize
        var f = window.frame
        let top = f.maxY
        f.size = NSSize(width: widgetWidth, height: size.height)
        f.origin.y = top - f.height
        window.setFrame(f, display: true)
        window.invalidateShadow()
    }

    func refresh() {
        let out = currentName(.output), inp = currentName(.input)
        // Prefer the row whose sound AND mic are both in use; two rows can share a speaker.
        let active = presets.firstIndex { $0.output == out && $0.input == inp }
            ?? presets.firstIndex { $0.output == out }
        for (i, b) in buttons.enumerated() { b.isCurrent = (i == active) }
        // One line carries every short status, so the widget stays square. Priority:
        // a just-happened flash, then a wrong mic, then an output no row matches, else the column headings.
        var status: (text: String, color: NSColor)?
        if let f = headerFlash {
            status = f
        } else if let a = active, presets[a].input != inp {
            status = ("🎤 on \(shortName(inp)) · re-click", .systemOrange)
        } else if active == nil {
            status = ("🔊 \(shortName(out))", .secondaryLabelColor)
        }
        header.stringValue = status?.text ?? ""
        header.textColor = status?.color ?? .secondaryLabelColor
        header.isHidden = status == nil
        outputHeading.isHidden = status != nil
        inputHeading.isHidden = status != nil
        fit()
    }

    func windowDidMove(_ n: Notification) {
        UserDefaults.standard.set(window.frame.minX, forKey: "widgetLeft")
        UserDefaults.standard.set(window.frame.maxY, forKey: "widgetTop")
    }

    // Right-click menu: the check mark reflects the real login-item state each time it opens.
    func menuWillOpen(_ menu: NSMenu) {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
        } catch {
            showToast("✗ Couldn't change Open at Login: \(error.localizedDescription)", color: .systemRed, seconds: 6)
        }
    }

    // The note icon at the end of a row toggles its note open and closed right under the row.
    @objc func showInfo(_ sender: NSButton) {
        guard let note = notes[sender.tag] else { return }
        note.isHidden.toggle()
        sender.contentTintColor = note.isHidden ? NSColor.white.withAlphaComponent(0.55) : .white
        fit()
    }

    // Short, temporary status in the header line ("Switching…", "✓").
    func flash(_ text: String?, color: NSColor, seconds: Double?) {
        flashTimer?.invalidate()
        headerFlash = text.map { ($0, color) }
        refresh()
        if let s = seconds {
            flashTimer = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in
                self?.flash(nil, color: .labelColor, seconds: nil)
            }
        }
    }

    // Errors only: they can run several lines, so they get their own line below the rows.
    func showToast(_ text: String, color: NSColor, seconds: Double?) {
        toastTimer?.invalidate()
        toastLabel.textColor = color
        toastLabel.stringValue = text
        toastLabel.isHidden = text.isEmpty
        fit()
        if let s = seconds {
            toastTimer = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in
                self?.showToast("", color: .labelColor, seconds: nil)
            }
        }
    }

    @objc func pick(_ sender: NSButton) {
        guard !busy else { return }
        busy = true
        let p = presets[sender.tag]
        showToast("", color: .labelColor, seconds: nil)
        flash("Switching…", color: .secondaryLabelColor, seconds: nil)
        DispatchQueue.global().async {
            var err: String?
            do { try apply(p) } catch let e as SwitchError { err = e.message } catch { err = "\(error)" }
            DispatchQueue.main.async {
                self.busy = false
                self.refresh()
                if let e = err {
                    self.flash(nil, color: .labelColor, seconds: nil)
                    self.showToast("✗ \(e)", color: .systemRed, seconds: nil)
                } else {
                    self.flash("✓", color: .systemGreen, seconds: 3)
                }
            }
        }
    }
}

// `Audio --login-item on|off|status`: set or read Open at Login for this app bundle, then exit.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--login-item" {
    let svc = SMAppService.mainApp
    do {
        switch CommandLine.arguments[2] {
        case "on": try svc.register()
        case "off": try svc.unregister()
        default: break
        }
    } catch { print("error: \(error.localizedDescription)"); exit(1) }
    print(["notRegistered", "enabled", "requiresApproval", "notFound"][min(svc.status.rawValue, 3)])
    exit(0)
}

// Headless test hook: `Audio --apply Headset` runs one preset and exits (used for verification).
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--apply" {
    guard let p = presets.first(where: { $0.title == CommandLine.arguments[2] }) else {
        print("error: no preset named \(CommandLine.arguments[2])"); exit(2)
    }
    do { try apply(p); print("ok") } catch let e as SwitchError { print("error: \(e.message)"); exit(1) } catch { exit(1) }
    exit(0)
}

let app = NSApplication.shared
let delegate = Controller()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

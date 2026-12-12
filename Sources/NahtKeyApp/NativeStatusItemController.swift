import AppKit
import Combine
import NahtKeyCore

/// App-owned rather than view-owned, so hiding or redrawing a window never creates
/// a second status item and never removes the user's way to reopen NahtKey.
@MainActor
final class NativeStatusItemController: NSObject, NSMenuDelegate {
    private let keyboard: KeyboardController
    private let updates: AppUpdates
    private let checkUpdate = NSMenuItem(title: "Kiểm tra cập nhật…", action: #selector(AppUpdates.check), keyEquivalent: "")
    private let automaticUpdate = NSMenuItem(title: "Tự động kiểm tra cập nhật", action: #selector(AppUpdates.toggleAutomatic(_:)), keyEquivalent: "")
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu(title: "NahtKey")
    private let secureInputItem = NSMenuItem()
    private let secureInputSeparator = NSMenuItem.separator()
    private let toggleItem = NSMenuItem(title: "Bật bộ gõ (Ctrl + Shift)", action: nil, keyEquivalent: "")
    private let vniItem = NSMenuItem(title: "VNI", action: nil, keyEquivalent: "")
    private let telexItem = NSMenuItem(title: "Telex", action: nil, keyEquivalent: "")
    private let openWindow: () -> Void
    private let addWord: () -> Void
    private let quit: () -> Void
    private let enabledIcon: NSImage?
    private let disabledIcon: NSImage?
    private let lockedIcon: NSImage?
    private var secureInputStatus = SecureInputStatus.available
    private var secureInputTimer: Timer?
    private var observation: AnyCancellable?
    private var removed = false

    init(keyboard: KeyboardController, updates: AppUpdates, openWindow: @escaping () -> Void, addWord: @escaping () -> Void, quit: @escaping () -> Void) {
        self.keyboard = keyboard
        self.updates = updates
        self.openWindow = openWindow
        self.addWord = addWord
        self.quit = quit
        let icon = Self.makeIcon()
        enabledIcon = icon
        disabledIcon = Self.makeDisabledIcon(from: icon)
        lockedIcon = Self.makeLockedIcon(from: icon)
        super.init()
        configureMenu()
        statusItem.menu = menu
        if let button = statusItem.button {
            button.title = ""
            button.imagePosition = .imageOnly
            button.image = enabledIcon
            button.setAccessibilityIdentifier("NahtKeyStatusItem")
        }
        secureInputStatus = .current()
        observation = keyboard.$isEnabled.combineLatest(keyboard.$inputMethod, keyboard.$preferences).sink { [weak self] enabled, method, preferences in
            self?.refresh(enabled: enabled, method: method, shortcut: preferences.toggleShortcut)
        }
        // Secure input can suppress the keyboard tap's events without an app switch.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSecureInputStatus() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        secureInputTimer = timer
    }

    func shutdown() {
        guard !removed else { return }
        removed = true
        secureInputTimer?.invalidate()
        secureInputTimer = nil
        observation?.cancel()
        observation = nil
        menu.cancelTracking()
        statusItem.menu = nil
        menu.delegate = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshSecureInputStatus()
        checkUpdate.isEnabled = updates.canCheck
        automaticUpdate.state = updates.automatic ? .on : .off
    }

    private func refreshSecureInputStatus() {
        let current = SecureInputStatus.current()
        guard current != secureInputStatus else { return }
        secureInputStatus = current
        refresh(enabled: keyboard.isEnabled, method: keyboard.inputMethod, shortcut: keyboard.preferences.toggleShortcut)
    }

    @objc private func toggleInput(_ sender: NSMenuItem) { keyboard.toggle() }

    @objc private func selectMethod(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let method = InputMethod(rawValue: raw) else { return }
        keyboard.setInputMethod(method)
    }

    @objc private func showMainWindow(_ sender: NSMenuItem) { openWindow() }
    @objc private func showAddWord(_ sender: NSMenuItem) { addWord() }
    @objc private func quitApplication(_ sender: NSMenuItem) { quit() }

    private func configureMenu() {
        menu.delegate = self
        menu.autoenablesItems = false
        secureInputItem.isEnabled = false
        let warningStyle = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            .applying(.init(paletteColors: [.black, .systemYellow]))
        secureInputItem.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill",
                                       accessibilityDescription: nil)?.withSymbolConfiguration(warningStyle)
        secureInputItem.image?.isTemplate = false
        if #available(macOS 27.0, *) {
            secureInputItem.preferredImageVisibility = .visible
        }
        menu.addItem(secureInputItem)
        menu.addItem(secureInputSeparator)
        toggleItem.target = self
        toggleItem.action = #selector(toggleInput(_:))
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        let methods = NSMenu(title: "Kiểu gõ")
        methods.autoenablesItems = false
        for (method, item) in [(InputMethod.vni, vniItem), (InputMethod.telex, telexItem)] {
            item.target = self
            item.action = #selector(selectMethod(_:))
            item.representedObject = method.rawValue
            methods.addItem(item)
        }
        let methodsItem = NSMenuItem(title: "Kiểu gõ", action: nil, keyEquivalent: "")
        methodsItem.submenu = methods
        menu.addItem(methodsItem)
        menu.addItem(.separator())
        let addItem = NSMenuItem(title: "Thêm từ…", action: #selector(showAddWord(_:)), keyEquivalent: "")
        addItem.target = self
        menu.addItem(addItem)
        let openItem = NSMenuItem(title: "Mở NahtKey…", action: #selector(showMainWindow(_:)), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(.separator())
        checkUpdate.target = updates
        automaticUpdate.target = updates
        menu.addItem(checkUpdate)
        menu.addItem(automaticUpdate)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Thoát hoàn toàn NahtKey", action: #selector(quitApplication(_:)), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func refresh(enabled: Bool, method: InputMethod, shortcut: ToggleShortcut) {
        toggleItem.state = enabled ? .on : .off
        toggleItem.title = shortcut == .disabled ? "Bật bộ gõ" : "Bật bộ gõ (\(shortcut.displayName))"
        vniItem.state = method == .vni ? .on : .off
        telexItem.state = method == .telex ? .on : .off
        let secureInputMessage = secureInputStatus.menuMessage
        secureInputItem.title = secureInputMessage ?? ""
        secureInputItem.isHidden = secureInputMessage == nil
        secureInputSeparator.isHidden = secureInputItem.isHidden
        let statusText: String
        if secureInputMessage != nil {
            statusText = "đang tạm dừng"
            statusItem.button?.image = lockedIcon
        } else {
            statusText = enabled ? "đang bật" : "đang tắt"
            statusItem.button?.image = enabled ? enabledIcon : disabledIcon
        }
        statusItem.button?.appearsDisabled = false
        let status = "NahtKey, \(method.displayName), \(statusText)"
        statusItem.button?.setAccessibilityLabel(status)
        statusItem.button?.toolTip = [status, secureInputMessage, "\(shortcut.displayName). Bấm để mở menu."]
            .compactMap { $0 }.joined(separator: "\n")
    }

    private static func makeDisabledIcon(from base: NSImage?) -> NSImage? {
        guard let base else { return nil }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            base.draw(in: bounds)
            let slash = NSBezierPath()
            slash.move(to: NSPoint(x: 2.5, y: 2.0))
            slash.line(to: NSPoint(x: 15.5, y: 11.0))
            slash.lineCapStyle = .round
            // A transparent halo keeps the slash legible where it crosses the mark.
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .clear
            slash.lineWidth = 2.6
            NSColor.black.setStroke()
            slash.stroke()
            NSGraphicsContext.restoreGraphicsState()
            slash.lineWidth = 1.0
            NSColor.black.setStroke()
            slash.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func makeLockedIcon(from base: NSImage?) -> NSImage? {
        guard let base else { return nil }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            base.draw(in: bounds)
            let center = NSPoint(x: 8.02, y: 9.14)
            let radius: CGFloat = 7.2
            let ring = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                  width: 2 * radius, height: 2 * radius))
            stroke(ring, width: 1.05)

            let slash = NSBezierPath()
            let diagonal = radius * 0.69
            slash.move(to: NSPoint(x: center.x - diagonal, y: center.y - diagonal))
            slash.line(to: NSPoint(x: center.x + diagonal, y: center.y + diagonal))
            clear { stroke(slash, width: 2.46) }
            stroke(slash, width: 1.06)

            let badge = NSPoint(x: 13.11, y: 4.75)
            clear { fillBadge(at: badge, radius: 4.8) }
            fillBadge(at: badge, radius: 4.31)
            drawLock(at: badge)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func drawLock(at center: NSPoint) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        (AffineTransform(translationByX: center.x, byY: center.y - 0.04) as NSAffineTransform).concat()
        (AffineTransform(scale: 1.18) as NSAffineTransform).concat()

        let shackle = NSBezierPath()
        shackle.move(to: NSPoint(x: -1.4, y: -0.06))
        shackle.line(to: NSPoint(x: -1.4, y: 1.16))
        shackle.curve(to: NSPoint(x: 1.4, y: 1.16), controlPoint1: NSPoint(x: -1.4, y: 3.15),
                      controlPoint2: NSPoint(x: 1.4, y: 3.15))
        shackle.line(to: NSPoint(x: 1.4, y: -0.06))
        clear {
            stroke(shackle, width: 0.8)
            NSBezierPath(roundedRect: NSRect(x: -2.22, y: -2.43, width: 4.44, height: 3.43),
                         xRadius: 0.65, yRadius: 0.65).fill()
        }
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: -0.44, y: -0.92, width: 0.88, height: 0.88)).fill()
        NSBezierPath(roundedRect: NSRect(x: -0.23, y: -1.33, width: 0.46, height: 0.64),
                     xRadius: 0.18, yRadius: 0.18).fill()
    }

    private static func fillBadge(at center: NSPoint, radius: CGFloat) {
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                   width: 2 * radius, height: 2 * radius)).fill()
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat) {
        NSColor.black.setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
    }

    private static func clear(_ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .clear
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func makeIcon() -> NSImage? {
        let image: NSImage?
        if let url = Bundle.main.url(forResource: "NahtKeyMenuBar", withExtension: "png") {
            image = NSImage(contentsOf: url)
        } else {
            image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "NahtKey")
        }
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        return image
    }
}

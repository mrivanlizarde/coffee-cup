import AppKit
import IOKit.hid
import IOKit.hidsystem

/// Decaf: the Mac stays awake, but the screen and keyboard go dark.
///
/// Built for long jobs (footage transfers, renders) where nothing needs to be seen.
/// Entering Decaf saves the built-in display and keyboard brightness, sets both to
/// zero, covers every screen with a black window that catches the keyboard, and
/// blinks the Caps Lock light 1-2-3, pause, 1-2-3 so the Mac visibly says "still on".
/// Pressing Caps Lock, the key that is calling for attention, is the way out (Escape
/// also works, for anyone who has not been told). It puts everything back the way it
/// was, including Caps Lock itself: the press that ends Decaf does not leave it on.
///
/// The brightness and backlight calls use private Apple frameworks (DisplayServices,
/// CoreBrightness). Every call checks the symbol exists first, so if a macOS update
/// removes one, Decaf degrades (the black windows still cover the screen) instead of
/// crashing. The main on/off toggle uses none of this.
final class Decaf {

    private(set) var isActive = false

    /// Called after Caps Lock (or Escape) has restored everything.
    var onExit: (() -> Void)?

    private var curtains: [Curtain] = []
    private var savedDisplays: [CGDirectDisplayID: Float] = [:]
    private var savedKeyboards: [UInt64: Float] = [:]
    private var savedCapsLock = false
    private var holdDark: Timer?
    private var resignObserver: NSObjectProtocol?
    private let light = CapsLockLight()

    func enter() {
        guard !isActive else { return }
        isActive = true

        savedDisplays = [:]
        for id in DisplayBrightness.builtInDisplays {
            if let level = DisplayBrightness.get(id) { savedDisplays[id] = level }
        }
        savedKeyboards = [:]
        for id in KeyboardBrightness.ids {
            if let level = KeyboardBrightness.get(id) { savedKeyboards[id] = level }
        }
        savedCapsLock = NSEvent.modifierFlags.contains(.capsLock)

        NSApp.activate(ignoringOtherApps: true)
        for screen in NSScreen.screens {
            let curtain = Curtain(screen: screen)
            curtain.onLeave = { [weak self] in self?.exit() }
            curtain.orderFrontRegardless()
            curtains.append(curtain)
        }
        curtains.first?.makeKey()
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching]
        NSCursor.hide()

        darken()
        // Auto-brightness can lift the screen or keyboard back up when the room's light
        // changes. Re-assert dark every couple of seconds for as long as Decaf runs.
        holdDark = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.darken()
        }
        // If something takes focus (Spotlight, a dialog), take it back, or Caps Lock
        // would go to that app instead of here.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.isActive else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.curtains.first?.makeKey()
        }

        light.startBlinking()
    }

    func exit() {
        guard isActive else { return }
        isActive = false

        holdDark?.invalidate()
        holdDark = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        // The Caps Lock press that ended Decaf also flipped Caps Lock. Put it back,
        // then let the light show that state again.
        CapsLockState.set(savedCapsLock)
        light.stopBlinking(showing: savedCapsLock)

        // Back to where they were before Decaf, not to a fixed level.
        for (id, level) in savedDisplays { DisplayBrightness.set(id, level) }
        for (id, level) in savedKeyboards { KeyboardBrightness.set(id, level) }

        NSCursor.unhide()
        NSApp.presentationOptions = []
        curtains.forEach { $0.orderOut(nil) }
        curtains = []

        onExit?()
    }

    private func darken() {
        for id in savedDisplays.keys { DisplayBrightness.set(id, 0) }
        for id in savedKeyboards.keys { KeyboardBrightness.set(id, 0) }
    }
}

// MARK: - The black window that catches the way out

/// A borderless black window over a whole screen, above the menu bar. Being a real
/// key window in our own app is what lets Caps Lock and Escape reach us without
/// asking for Accessibility or Input Monitoring permission to watch the keyboard.
private final class Curtain: NSWindow {

    var onLeave: (() -> Void)?

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        backgroundColor = .black
        isOpaque = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hasShadow = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Caps Lock arrives as a modifier change, not a key press. Key code 57.
    override func flagsChanged(with event: NSEvent) {
        if event.keyCode == 57 { onLeave?() }
    }

    /// Escape also leaves. Every other key is swallowed, so stray typing in the dark
    /// cannot land in whatever app was in front.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onLeave?() }
    }

    override func cancelOperation(_ sender: Any?) {
        onLeave?()
    }
}

// MARK: - Built-in display brightness (DisplayServices, private)

enum DisplayBrightness {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW
    )
    private static let getFn: GetFn? = dlsym(handle, "DisplayServicesGetBrightness")
        .map { unsafeBitCast($0, to: GetFn.self) }
    private static let setFn: SetFn? = dlsym(handle, "DisplayServicesSetBrightness")
        .map { unsafeBitCast($0, to: SetFn.self) }

    static var builtInDisplays: [CGDirectDisplayID] {
        NSScreen.screens.compactMap {
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        }.filter { CGDisplayIsBuiltin($0) != 0 }
    }

    static func get(_ display: CGDirectDisplayID) -> Float? {
        guard let getFn else { return nil }
        var level: Float = 0
        return getFn(display, &level) == 0 ? level : nil
    }

    static func set(_ display: CGDirectDisplayID, _ level: Float) {
        _ = setFn?(display, level)
    }
}

// MARK: - Keyboard backlight (CoreBrightness, private)

enum KeyboardBrightness {
    private typealias IDsFn = @convention(c) (AnyObject, Selector) -> Unmanaged<NSArray>?
    private typealias GetFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> ObjCBool

    private static let idsSel = NSSelectorFromString("copyKeyboardBacklightIDs")
    private static let getSel = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSel = NSSelectorFromString("setBrightness:forKeyboard:")

    private static let client: NSObject? = {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    static var ids: [UInt64] {
        guard let client, client.responds(to: idsSel) else { return [] }
        let fn = unsafeBitCast(client.method(for: idsSel), to: IDsFn.self)
        let array = fn(client, idsSel)?.takeRetainedValue() as? [NSNumber]
        return array?.map(\.uint64Value) ?? []
    }

    static func get(_ keyboard: UInt64) -> Float? {
        guard let client, client.responds(to: getSel) else { return nil }
        let fn = unsafeBitCast(client.method(for: getSel), to: GetFn.self)
        return fn(client, getSel, keyboard)
    }

    static func set(_ keyboard: UInt64, _ level: Float) {
        guard let client, client.responds(to: setSel) else { return }
        let fn = unsafeBitCast(client.method(for: setSel), to: SetFn.self)
        _ = fn(client, setSel, level, keyboard)
    }
}

// MARK: - Caps Lock light (IOHID)

/// The only key on a Mac keyboard with a light of its own. Blinks 1-2-3, pause,
/// in the spirit of the old sleep light on the front of a Mac.
final class CapsLockLight {

    private var device: IOHIDDevice?
    private var element: IOHIDElement?
    private var timer: Timer?
    private var tick = 0

    /// One step every 0.15 s: three quick flashes, then about a second dark.
    private let pattern: [Bool] = [
        true, false, true, false, true, false,
        false, false, false, false, false, false, false,
    ]

    func startBlinking() {
        guard timer == nil, open() else { return }
        tick = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.set(self.pattern[self.tick % self.pattern.count])
            self.tick += 1
        }
    }

    func stopBlinking(showing capsLockOn: Bool) {
        timer?.invalidate()
        timer = nil
        // Leave the light telling the truth about Caps Lock again.
        set(capsLockOn)
        if let device { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }
        device = nil
        element = nil
    }

    private func open() -> Bool {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard,
        ] as CFDictionary)
        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        let builtIn = devices.first {
            (IOHIDDeviceGetProperty($0, "Built-In" as CFString) as? Bool) == true
        }
        guard let keyboard = builtIn ?? devices.first else { return false }

        guard IOHIDDeviceOpen(keyboard, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            // Opening a keyboard needs Input Monitoring. Ask once; the blink works
            // from the next Decaf after it is granted. Decaf itself still runs.
            NSLog("Coffee Cup: could not open the keyboard for the Caps Lock light")
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            return false
        }
        let leds = IOHIDDeviceCopyMatchingElements(keyboard, [
            kIOHIDElementUsagePageKey: kHIDPage_LEDs,
            kIOHIDElementUsageKey: kHIDUsage_LED_CapsLock,
        ] as CFDictionary, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement]
        guard let led = leds?.first else {
            IOHIDDeviceClose(keyboard, IOOptionBits(kIOHIDOptionsTypeNone))
            return false
        }
        device = keyboard
        element = led
        return true
    }

    private func set(_ on: Bool) {
        guard let device, let element else { return }
        let value = IOHIDValueCreateWithIntegerValue(kCFAllocatorDefault, element, mach_absolute_time(), on ? 1 : 0)
        IOHIDDeviceSetValue(device, element, value)
    }
}

// MARK: - Caps Lock state (IOHIDSystem)

/// Sets Caps Lock on or off, so leaving Decaf with a Caps Lock press does not leave
/// the next thing you type in capitals.
enum CapsLockState {
    static func set(_ on: Bool) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else {
            NSLog("Coffee Cup: could not reach IOHIDSystem to reset Caps Lock")
            return
        }
        defer { IOServiceClose(connect) }
        IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), on)
    }
}

import AppKit
import IOKit.hid
import IOKit.hidsystem

/// Decaf: the Mac stays awake, but the screen and keyboard go dark.
///
/// Built for long jobs (footage transfers, renders) where nothing needs to be seen.
/// Entering Decaf saves the built-in display and keyboard brightness, sets both to
/// zero, covers every screen with a black window, and blinks the Caps Lock light
/// 1-2-3, pause, 1-2-3 so the Mac visibly says "still on".
///
/// **Any key brings it back**, Caps Lock (the key that is blinking) included, and so
/// does turning the screen brightness up yourself. Decaf never fights you for the
/// screen: the first version swallowed every key but two and pushed brightness back
/// to zero every two seconds, and on 2026-12-04 that trapped Ivan in the dark.
///
/// Waking does not depend on which app has the keyboard. It watches the system-wide
/// "seconds since the last key press" counter (CGEventSource), which needs no
/// permission and sees every key wherever focus has gone.
///
/// The brightness and backlight calls use private Apple frameworks (DisplayServices,
/// CoreBrightness). Every call checks the symbol exists first, so if a macOS update
/// removes one, Decaf degrades (the black windows still cover the screen) instead of
/// crashing. The main on/off toggle uses none of this.
final class Decaf {

    private(set) var isActive = false

    /// Called after Decaf has restored everything.
    var onExit: (() -> Void)?

    private var curtains: [Curtain] = []
    private var savedDisplays: [CGDirectDisplayID: Float] = [:]
    private var savedKeyboards: [UInt64: Float] = [:]
    private var savedCapsLock = false
    private var previousApp: NSRunningApplication?
    private var enteredAt: TimeInterval = 0
    private var watch: Timer?
    private let light = CapsLockLight()

    /// Ignore the first moments, so the click that chose Decaf and the brightness
    /// fade to zero are not mistaken for "wake up".
    private let settle: TimeInterval = 1.5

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
        previousApp = NSWorkspace.shared.frontmostApplication
        enteredAt = ProcessInfo.processInfo.systemUptime

        NSApp.activate(ignoringOtherApps: true)
        for screen in NSScreen.screens {
            let curtain = Curtain(screen: screen)
            curtain.onWake = { [weak self] in self?.exit() }
            curtain.orderFrontRegardless()
            curtains.append(curtain)
        }
        curtains.first?.makeKey()
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching]
        NSCursor.hide()

        for id in savedDisplays.keys { DisplayBrightness.set(id, 0) }
        for id in savedKeyboards.keys { KeyboardBrightness.set(id, 0) }
        light.startBlinking()

        watch = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.checkForWake()
        }
    }

    func exit() {
        guard isActive else { return }
        isActive = false

        watch?.invalidate()
        watch = nil

        // A Caps Lock press that ended Decaf also flipped Caps Lock. Put it back, and
        // once more a moment later in case the flip lands after us.
        let capsLock = savedCapsLock
        CapsLockState.set(capsLock)
        light.stopBlinking(showing: capsLock)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { CapsLockState.set(capsLock) }

        // Back to where they were before Decaf, not to a fixed level.
        for (id, level) in savedDisplays { DisplayBrightness.set(id, level) }
        for (id, level) in savedKeyboards { KeyboardBrightness.set(id, level) }

        NSCursor.unhide()
        NSApp.presentationOptions = []
        curtains.forEach { $0.orderOut(nil) }
        curtains = []

        // Hand the keyboard back to whatever you were using before Decaf.
        previousApp?.activate()
        previousApp = nil

        onExit?()
    }

    private func checkForWake() {
        guard isActive else { return }
        let sinceEntry = ProcessInfo.processInfo.systemUptime - enteredAt
        guard sinceEntry > settle else { return }

        // Any key, anywhere. Caps Lock arrives as a modifier change, not a key press.
        let sinceKey = min(
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .flagsChanged)
        )
        let keyPressedSinceSettled = sinceKey < sinceEntry - settle

        // Brightness turned up by hand. Decaf no longer pushes it back down.
        let screenTurnedUp = savedDisplays.keys.contains { (DisplayBrightness.get($0) ?? 0) > 0.02 }

        if keyPressedSinceSettled || screenTurnedUp { exit() }
    }
}

// MARK: - The black window

/// A borderless black window over a whole screen, above the menu bar. It swallows
/// whatever is typed into it, so a key pressed to wake the Mac does not also land in
/// the app that was in front, and it wakes Decaf on any key as a second route besides
/// the system-wide watch.
private final class Curtain: NSWindow {

    var onWake: (() -> Void)?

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

    override func keyDown(with event: NSEvent) { onWake?() }
    override func cancelOperation(_ sender: Any?) { onWake?() }

    /// Deliberately not a wake: AppKit sends a synthetic flagsChanged when the app
    /// loses focus, so a dialog popping up elsewhere would light the screen. Real
    /// modifier keys, Caps Lock included, are caught by the system-wide watch.
    override func flagsChanged(with event: NSEvent) {}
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

// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads and turns the Mac's own dials: sound, screen, battery, dark mode, sleep.
//  Some of these have no public way in. Those are looked up by name and
//  simply missing if Apple ever takes them away.

import AppKit
import CoreAudio
import AudioToolbox
import IOKit.ps
import IOKit.pwr_mgt
import PerchKit

enum Private {
    static func call<T>(_ framework: String, _ name: String, as type: T.Type) -> T? {
        guard let library = dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)", RTLD_LAZY), let found = dlsym(library, name) else { return nil }
        return unsafeBitCast(found, to: type)
    }
    static let lock = call("login", "SACLockScreenImmediate", as: (@convention(c) () -> Int32).self)
    static let setDark = call("SkyLight", "SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self)
    static let isDark = call("SkyLight", "SLSGetAppearanceThemeLegacy", as: (@convention(c) () -> Bool).self)
    static let readBrightness = call("DisplayServices", "DisplayServicesGetBrightness", as: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    static let setBrightness = call("DisplayServices", "DisplayServicesSetBrightness", as: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)
    static let dock: (@convention(c) (CFString, Int32) -> Void)? = {
        guard let library = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY), let found = dlsym(library, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(found, to: (@convention(c) (CFString, Int32) -> Void).self)
    }()
}

enum Dials {
    // MARK: Sound

    private static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static var speaker: AudioObjectID? {
        var where_ = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal), id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }
    private static func canSet(_ id: AudioObjectID, _ place: AudioObjectPropertyAddress) -> Bool {
        var place = place, can = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &place) && AudioObjectIsPropertySettable(id, &place, &can) == noErr && can.boolValue
    }

    /// Nil when the speaker keeps its own volume, like most televisions.
    static var volume: Double? {
        get {
            guard let id = speaker, canSet(id, address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)) else { return nil }
            var place = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume), value = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
            return AudioObjectGetPropertyData(id, &place, 0, nil, &size, &value) == noErr ? Double(value) : nil
        }
        set {
            guard let id = speaker, let newValue else { return }
            var place = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume), value = Float32(newValue)
            AudioObjectSetPropertyData(id, &place, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        }
    }
    static var muted: Bool {
        get {
            guard let id = speaker else { return false }
            var place = address(kAudioDevicePropertyMute), value = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectHasProperty(id, &place) && AudioObjectGetPropertyData(id, &place, 0, nil, &size, &value) == noErr && value != 0
        }
        set {
            guard let id = speaker, canSet(id, address(kAudioDevicePropertyMute)) else { return }
            var place = address(kAudioDevicePropertyMute), value = UInt32(newValue ? 1 : 0)
            AudioObjectSetPropertyData(id, &place, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        }
    }
    static var canMute: Bool { speaker.map { canSet($0, address(kAudioDevicePropertyMute)) } ?? false }

    // MARK: Screen

    private static var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
    /// The Mac's own screen. Nil with the lid closed or no screen of its own.
    static var brightness: Double? {
        get {
            var value: Float = 0
            guard let id = builtIn, let read = Private.readBrightness, read(id, &value) == 0 else { return nil }
            return Double(value)
        }
        set { if let id = builtIn, let newValue { _ = Private.setBrightness?(id, Float(newValue)) } }
    }
    static var dark: Bool {
        get { Private.isDark?() ?? (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark") }
        set { Private.setDark?(newValue) }
    }

    // MARK: Power

    static var battery: (percent: Int, charging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let facts = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any], facts[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = facts[kIOPSCurrentCapacityKey] as? Int, let full = facts[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return (now * 100 / full, facts[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
    @MainActor private static var holding: IOPMAssertionID?
    @MainActor static var awake: Bool {
        get { holding != nil }
        set {
            if newValue, holding == nil {
                var id = IOPMAssertionID(0)
                if IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Perch is keeping the Mac awake" as CFString, &id) == kIOReturnSuccess { holding = id }
            } else if !newValue, let id = holding {
                IOPMAssertionRelease(id)
                holding = nil
            }
        }
    }
}

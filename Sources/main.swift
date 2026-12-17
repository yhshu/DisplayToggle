// DisplayToggle — menu bar / CLI tool to soft-disconnect external displays and change resolution.
// Uses the private CoreGraphics API CGSConfigureDisplayEnabled (same approach as BetterDisplay).
import AppKit
import CoreAudio
import CoreGraphics
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import ServiceManagement
import UserNotifications

@_silgen_name("CGSConfigureDisplayEnabled")
func CGSConfigureDisplayEnabled(_ config: CGDisplayConfigRef?, _ display: CGDirectDisplayID, _ enabled: Bool) -> CGError

// MARK: - Localization

var isChinese: Bool {
    switch UserDefaults.standard.string(forKey: "language") {
    case "zh": return true
    case "en": return false
    default: return (Locale.preferredLanguages.first ?? "en").hasPrefix("zh")
    }
}

func L(_ key: String) -> String {
    let zh: [String: String] = [
        "connected": "已连接", "disconnected": "已断开", "main": "主",
        "connect": "连接", "disconnect": "断开",
        "resolution": "分辨率", "refresh": "刷新率", "default": "默认", "modes": "分辨率与刷新率",
        "brightness": "亮度", "volume": "音量", "audioOutput": "声音输出", "audioInput": "声音输入", "unsupported": "不支持",
        "resetConnections": "重置连接", "allDisplays": "所有显示器", "forgotten": "未检测到，已移除",
        "resetTip": "重新检测这台显示器：线还插着就重新连接；已经拔掉就先从列表中移除，以后再插上时会自动重新出现。",
        "resetAllTip": "对所有显示器执行重置：重新连接所有被断开的显示器，并移除已经拔掉线的显示器记录。不会改动分辨率等其他设置。",
        "quit": "退出", "launchAtLogin": "登录时启动", "needsApproval": "需要在系统设置中允许", "approvalTitle": "DisplayToggle 需要你的授权", "approvalBody": "请在「系统设置 → 通用 → 登录项」中允许 DisplayToggle，才能登录时自动启动。", "openSettings": "打开系统设置", "later": "稍后", "language": "语言", "system": "跟随系统",
        "lastDisplay": "不能断开最后一个显示器",
        "virtual": "虚拟显示器", "virtualError": "这是由其他 App 创建的虚拟显示器，请在那个 App 里关闭它",
        "lidClosed": "已合盖", "lidClosedError": "合盖时无法更改内置显示器",
        "failed": "操作失败",
        "keepAwake": "保持唤醒", "awakeActive": "生效中", "awakeIdle": "未生效", "awakeOff": "已关闭",
        "awakeAlways": "全部：始终保持唤醒", "awakeBattery": "仅电池：只在使用电池时保持唤醒", "awakeAC": "仅插电：只在接通电源时保持唤醒",
        "awakeTip": "让 Mac 持续运行、不进入睡眠，合上盖子、不接显示器时也一样（屏幕仍可正常关闭）。再次点击已选中的图标即可关闭。合盖时请勿将 Mac 放进包里，以免过热。",
        "awakeNoLid": "电池下合盖未授权",
        "keepScreen": "屏幕常亮",
        "screenAlways": "全部：始终保持屏幕常亮", "screenBattery": "仅电池：只在使用电池时保持屏幕常亮", "screenAC": "仅插电：只在接通电源时保持屏幕常亮",
        "screenTip": "屏幕不会因闲置而变暗或关闭（Mac 也因此不会睡眠）。带 PROLED XDR 显示屏的新款 MacBook Pro 背面的 Apple Logo 只在屏幕亮着时发光，所以开启后它也会一直亮着；合盖时内置屏幕关闭，Logo 由系统控制。电池电量低于 10% 时自动失效。再次点击已选中的图标即可关闭。",
        "awakeHelperPrompt": "DisplayToggle 需要管理员授权一次，才能在使用电池且合上盖子时阻止睡眠。",
    ]
    let en: [String: String] = [
        "connected": "Connected", "disconnected": "Disconnected", "main": "Main",
        "connect": "Connect", "disconnect": "Disconnect",
        "resolution": "Resolution", "refresh": "Refresh Rate", "default": "Default", "modes": "Resolution & Refresh Rate",
        "brightness": "Brightness", "volume": "Volume", "audioOutput": "Sound Output", "audioInput": "Sound Input", "unsupported": "Not supported",
        "resetConnections": "Reset Connections", "allDisplays": "All displays", "forgotten": "not detected, removed",
        "resetTip": "Re-check this display: reconnect it if it's still plugged in; if it's been unplugged, remove it from the list until it's plugged back in.",
        "resetAllTip": "Reset every display: reconnect every disconnected display and drop displays that are physically unplugged. Resolution and other settings are left unchanged.",
        "quit": "Quit", "launchAtLogin": "Launch at Login", "needsApproval": "Needs approval in System Settings", "approvalTitle": "DisplayToggle needs your approval", "approvalBody": "Allow DisplayToggle in System Settings → General → Login Items to launch it at login.", "openSettings": "Open System Settings", "later": "Later", "language": "Language", "system": "System Default",
        "lastDisplay": "Can't disconnect the last display",
        "virtual": "Virtual", "virtualError": "This virtual display belongs to another app; close it from that app",
        "lidClosed": "Lid closed", "lidClosedError": "Can't change the built-in display while the lid is closed",
        "failed": "Operation failed",
        "keepAwake": "Keep Awake", "awakeActive": "Active", "awakeIdle": "Inactive", "awakeOff": "Off",
        "awakeAlways": "Always: stay awake all the time", "awakeBattery": "On Battery: stay awake only on battery power", "awakeAC": "Plugged In: stay awake only on AC power",
        "awakeTip": "Keep the Mac running instead of sleeping — even with the lid closed and no display attached (screens can still turn off). Click the selected icon again to turn it off. Don't put a closed, awake Mac in a bag — it can overheat.",
        "awakeNoLid": "lid on battery not authorized",
        "keepScreen": "Keep Screen On",
        "screenAlways": "Always: keep the screen on all the time", "screenBattery": "On Battery: keep the screen on only on battery power", "screenAC": "Plugged In: keep the screen on only on AC power",
        "screenTip": "Keep the screen from dimming or turning off when idle (which also keeps the Mac from sleeping). On MacBook Pro with PROLED XDR display, the glowing Apple logo on the lid is only lit while the screen is on, so this keeps it lit too; with the lid closed the built-in screen is off and macOS controls the logo. Stops below 10% battery. Click the selected icon again to turn it off.",
        "awakeHelperPrompt": "DisplayToggle needs administrator approval once to prevent sleep when the lid is closed on battery power.",
    ]
    return (isChinese ? zh : en)[key] ?? key
}

// MARK: - Displays

struct KnownDisplay: Codable {
    var id: UInt32; var name: String
    /// Remembered while active: CGDisplayIsBuiltin can't be trusted for a display that's disabled.
    var builtin: Bool? = nil
    /// For an iPad used through Sidecar: the device it was, so its session can be started again.
    var sidecar: String? = nil
    /// Remembered while active: a display some app made up (a remote desktop's, say), not a screen.
    var virtual: Bool? = nil
}

/// Sidecar through the private SidecarCore framework. An iPad's screen is a session, not a cable:
/// disabling the display leaves the session running on the iPad, so it has to be ended instead.
/// Everything is looked up at runtime and simply unavailable if the framework ever changes.
enum Sidecar {
    private static let manager: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/SidecarCore.framework/SidecarCore", RTLD_LAZY)
        guard let cls = NSClassFromString("SidecarDisplayManager") as? NSObject.Type else { return nil }
        let sel = NSSelectorFromString("sharedManager")
        guard cls.responds(to: sel) else { return nil }
        return cls.perform(sel)?.takeUnretainedValue() as? NSObject
    }()

    private static func list(_ key: String) -> [NSObject] {
        guard let m = manager, m.responds(to: NSSelectorFromString(key)) else { return [] }
        return m.value(forKey: key) as? [NSObject] ?? []
    }
    /// iPads with a session running, and all the ones in reach.
    static func connected() -> [NSObject] { list("connectedDevices") }
    static func devices() -> [NSObject] { list("devices") }

    static func identifier(_ dev: NSObject) -> String? {
        guard dev.responds(to: NSSelectorFromString("identifier")) else { return nil }
        return dev.value(forKey: "identifier").map { "\($0)" }
    }

    /// Start or end the session with a device. `done` gets an error text or nil, on the main queue.
    /// Returns false, without calling `done`, if the framework can't do it.
    static func set(_ dev: NSObject, connected: Bool, done: @escaping (String?) -> Void) -> Bool {
        let sel = NSSelectorFromString(connected ? "connectToDevice:completion:" : "disconnectFromDevice:completion:")
        guard let m = manager, m.responds(to: sel) else { return false }
        let block: @convention(block) (NSError?) -> Void = { err in
            DispatchQueue.main.async { done(err.map { "\(L("failed")): \($0.localizedDescription)" }) }
        }
        _ = m.perform(sel, with: dev, with: block as AnyObject)
        return true
    }
}

/// Whether the laptop lid is closed (always false on Macs without one).
enum Lid {
    static var isClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let v = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return v?.takeRetainedValue() as? Bool ?? false
    }
}

enum Displays {
    static let key = "knownDisplays"
    /// Set while the built-in display is off because it was disconnected with the lid closed.
    static let lidClosedDisableKey = "builtinDisabledBehindLid"

    static func active() -> [CGDirectDisplayID] {
        var n: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &n)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        CGGetActiveDisplayList(n, &ids, &n)
        return Array(ids.prefix(Int(n)))
    }

    static func name(of id: CGDirectDisplayID) -> String? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }?.localizedName
    }

    private static let infoDictionary = sym("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay",
        "CoreDisplay_DisplayCreateInfoDictionary", (@convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?).self)

    /// Whether an active display is one an app created in software. Sidecar's counts as one too.
    static func isVirtual(_ id: CGDirectDisplayID) -> Bool {
        guard let info = infoDictionary?(id)?.takeRetainedValue() as NSDictionary? else { return false }
        return (info["kCGDisplayIsVirtualDevice"] as? NSNumber)?.boolValue ?? false
    }

    /// A virtual display that belongs to the app that made it (a remote desktop session, a dummy
    /// display tool): that app decides when it exists, so it isn't ours to disconnect. An iPad on
    /// Sidecar is the system's own and has a proper way to end its session, so it's left out.
    static func isAppManaged(_ d: KnownDisplay) -> Bool { d.virtual == true && !isBuiltin(d) && !isSidecar(d) }

    /// Known displays, including disabled ones (which vanish from the system list, so we remember them).
    static func known() -> [KnownDisplay] {
        var list = saved()
        for id in active() {
            let n = name(of: id) ?? "Display \(id)", b = CGDisplayIsBuiltin(id) != 0
            let v = isVirtual(id)
            if let i = list.firstIndex(where: { $0.id == id }) { list[i].name = n; list[i].builtin = b; list[i].virtual = v }
            else { list.append(KnownDisplay(id: id, name: n, builtin: b, virtual: v)) }
        }
        // A new Sidecar session can come with a new display ID; the row of the ended one goes then.
        let act = active()
        if let live = list.first(where: { isSidecar($0) && act.contains($0.id) }) {
            let old = list.first { isSidecar($0) && !act.contains($0.id) && $0.sidecar != nil }?.sidecar
            list.removeAll { isSidecar($0) && !act.contains($0.id) }
            if live.sidecar == nil, let old, let i = list.firstIndex(where: { $0.id == live.id }) { list[i].sidecar = old }
        }
        list = list.filter { !isBuiltin($0) } + list.filter { isBuiltin($0) }  // external displays first
        save(list)
        return list
    }

    static func saved() -> [KnownDisplay] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([KnownDisplay].self, from: data) else { return [] }
        return list
    }

    /// The SF Symbol for the kind of display. An iPad used through Sidecar is told apart by its
    /// name ("Sidecar Display (AirPlay)", or the iPad's own), the one thing kept for a disabled display.
    static func symbol(_ d: KnownDisplay) -> String {
        if isBuiltin(d) { return "laptopcomputer" }
        let n = d.name.lowercased()
        if n.contains("sidecar") || n.contains("ipad") || d.name.contains("随航") { return "ipad.landscape" }
        if n.contains("airplay") { return "tv" }
        if d.virtual == true { return "rectangle.dashed" }
        return "display"
    }

    static func isSidecar(_ d: KnownDisplay) -> Bool { !isBuiltin(d) && symbol(d) == "ipad.landscape" }

    /// Connect or disconnect an iPad's Sidecar screen by starting or ending its session, which is
    /// what really takes the iPad out of (or back into) use. Returns false if `d` isn't one or there
    /// is no session to act on, and the caller should treat it like any other display. Otherwise
    /// `done` gets an error text or nil once the system has answered, which takes a moment.
    static func setSession(_ d: KnownDisplay, enabled: Bool, done: @escaping (String?) -> Void) -> Bool {
        guard isSidecar(d) else { return false }
        if enabled {
            // Still in a session, so the display was only disabled (as older versions did): enable it.
            guard Sidecar.connected().isEmpty else { return false }
            let all = Sidecar.devices()
            guard let dev = all.first(where: { d.sidecar != nil && Sidecar.identifier($0) == d.sidecar })
                ?? (all.count == 1 ? all[0] : nil) else { return false }
            return Sidecar.set(dev, connected: true, done: done)
        }
        let act = active()
        guard act.contains(d.id), let dev = Sidecar.connected().first else { return false }
        if act.count <= 1 { done(L("lastDisplay")); return true }
        var list = saved()
        if let i = list.firstIndex(where: { $0.id == d.id }) { list[i].sidecar = Sidecar.identifier(dev); save(list) }
        return Sidecar.set(dev, connected: false, done: done)
    }

    static func isBuiltin(_ d: KnownDisplay) -> Bool { d.builtin ?? (CGDisplayIsBuiltin(d.id) != 0) }

    /// A built-in display that's inactive only because the lid is closed, not because we disabled it.
    static func lidClosed(_ d: KnownDisplay) -> Bool { isBuiltin(d) && !isEnabled(d.id) && Lid.isClosed }

    static func save(_ list: [KnownDisplay]) {
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func isEnabled(_ id: CGDirectDisplayID) -> Bool { active().contains(id) }

    @discardableResult
    static func set(_ id: CGDirectDisplayID, enabled: Bool) -> String? {
        // With the lid closed the system owns the built-in panel, so it can't be connected then.
        // It can be disconnected if it's still active, though: after a remote control session
        // macOS sometimes keeps the panel online behind the closed lid. That is remembered
        // (lidClosedDisableKey) so it comes back when the lid opens; see ensureAScreen.
        let builtin = CGDisplayIsBuiltin(id) != 0 || saved().contains(where: { $0.id == id && $0.builtin == true })
        let behindLid = builtin && Lid.isClosed
        if behindLid && (enabled || !active().contains(id)) { return L("lidClosedError") }
        if !enabled {
            let act = active()
            if act.contains(id) && act.count <= 1 { return L("lastDisplay") }
            if act.contains(id), known().contains(where: { $0.id == id && isAppManaged($0) }) { return L("virtualError") }
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return L("failed") }
        let err = CGSConfigureDisplayEnabled(config, id, enabled)
        guard err == .success else { CGCancelDisplayConfiguration(config); return "\(L("failed")) (\(err.rawValue))" }
        let done = CGCompleteDisplayConfiguration(config, .forSession)
        guard done == .success else { return "\(L("failed")) (\(done.rawValue))" }
        if behindLid { UserDefaults.standard.set(true, forKey: lidClosedDisableKey) }
        return nil
    }

    /// Accepts a 1-based index, a display ID, or part of the name.
    static func resolve(_ s: String) -> KnownDisplay? {
        let list = known()
        if let n = Int(s), n >= 1, n <= list.count { return list[n - 1] }
        if let n = UInt32(s), let d = list.first(where: { $0.id == n }) { return d }
        return list.first { $0.name.localizedCaseInsensitiveContains(s) }
    }
}

// MARK: - Display modes

struct Mode {
    let mode: CGDisplayMode
    var w: Int { mode.width }
    var h: Int { mode.height }
    var hiDPI: Bool { mode.pixelWidth > mode.width }
    var hz: Int { Int(mode.refreshRate.rounded()) }
    var isDefault: Bool { mode.ioFlags & 0x4 != 0 }  // kDisplayModeDefaultFlag
    var sizeKey: String { "\(w)x\(h)\(hiDPI ? "h" : "")" }

    var sizeLabel: String {
        var s = "\(w) × \(h)"
        if hiDPI { s += " (HiDPI)" }
        return s
    }
    var hzLabel: String { hz > 0 ? "\(hz) Hz" : "—" }
}

enum Modes {
    static func all(_ id: CGDirectDisplayID) -> [Mode] {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let raw = (CGDisplayCopyAllDisplayModes(id, opts) as? [CGDisplayMode]) ?? []
        return raw.filter { $0.isUsableForDesktopGUI() }.map(Mode.init)
    }

    static func current(_ id: CGDirectDisplayID) -> Mode? { CGDisplayCopyDisplayMode(id).map(Mode.init) }

    /// One entry per (size, HiDPI), preferring the current refresh rate, else the highest.
    static func sizes(_ id: CGDirectDisplayID) -> [Mode] {
        let cur = current(id)
        var best: [String: Mode] = [:]
        for m in all(id) {
            if let b = best[m.sizeKey] {
                let bMatch = b.hz == cur?.hz, mMatch = m.hz == cur?.hz
                if (mMatch && !bMatch) || (mMatch == bMatch && m.hz > b.hz) { best[m.sizeKey] = m }
            } else { best[m.sizeKey] = m }
        }
        return best.values.sorted { ($0.w, $0.h, $0.hiDPI ? 1 : 0) > ($1.w, $1.h, $1.hiDPI ? 1 : 0) }
    }

    /// Refresh rates available at the current size.
    static func rates(_ id: CGDirectDisplayID) -> [Mode] {
        guard let cur = current(id) else { return [] }
        var seen = Set<Int>()
        return all(id).filter { $0.sizeKey == cur.sizeKey }
            .sorted { $0.hz > $1.hz }
            .filter { seen.insert($0.hz).inserted }
    }

    @discardableResult
    static func apply(_ id: CGDirectDisplayID, _ m: Mode) -> String? {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return L("failed") }
        CGConfigureDisplayWithDisplayMode(config, id, m.mode, nil)
        let done = CGCompleteDisplayConfiguration(config, .permanently)
        return done == .success ? nil : "\(L("failed")) (\(done.rawValue))"
    }
}

// MARK: - Brightness & volume

/// Look up a C function at runtime, so missing private symbols (e.g. on Intel) don't break linking.
func sym<T>(_ lib: String, _ name: String, _ type: T.Type) -> T? {
    guard let h = dlopen(lib, RTLD_LAZY), let p = dlsym(h, name) else { return nil }
    return unsafeBitCast(p, to: type)
}

/// DDC/CI to external displays over the private IOAVService API (Apple silicon only).
enum DDC {
    static let brightness: UInt8 = 0x10, volume: UInt8 = 0x62
    static let queue = DispatchQueue(label: "DisplayToggle.ddc")

    private static let iokit = "/System/Library/Frameworks/IOKit.framework/IOKit"
    private static let create = sym(iokit, "IOAVServiceCreateWithService",
        (@convention(c) (CFAllocator?, io_service_t) -> UnsafeMutableRawPointer?).self)
    private static let copyEDID = sym(iokit, "IOAVServiceCopyEDID",
        (@convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> IOReturn).self)
    private static let readI2C = sym(iokit, "IOAVServiceReadI2C",
        (@convention(c) (UnsafeMutableRawPointer, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn).self)
    private static let writeI2C = sym(iokit, "IOAVServiceWriteI2C",
        (@convention(c) (UnsafeMutableRawPointer, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn).self)

    /// Services of the active external displays, matched by EDID vendor/product/serial. Main thread only.
    static var services: [CGDirectDisplayID: AnyObject] = [:]
    /// Last known (value, max) per display and VCP code, so sliders open at the right spot. Main thread only.
    static var cache: [String: (cur: Int, max: Int)] = [:]
    static func key(_ id: CGDirectDisplayID, _ vcp: UInt8) -> String { "\(id)-\(vcp)" }

    static func refresh() {
        services = [:]
        guard let create, let copyEDID else { return }
        var it = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS
        else { return }
        defer { IOObjectRelease(it) }
        var found: [(vendor: UInt32, model: UInt32, serial: UInt32, svc: AnyObject)] = []
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            let loc = IORegistryEntryCreateCFProperty(s, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            guard loc as? String == "External", let p = create(kCFAllocatorDefault, s) else { continue }
            let svc = Unmanaged<AnyObject>.fromOpaque(p).takeRetainedValue()
            var out: UnsafeMutableRawPointer?
            guard copyEDID(p, &out) == kIOReturnSuccess, let out else { continue }
            let e = [UInt8](Unmanaged<CFData>.fromOpaque(out).takeRetainedValue() as Data)
            guard e.count >= 16 else { continue }
            found.append((UInt32(e[8]) << 8 | UInt32(e[9]), UInt32(e[10]) | UInt32(e[11]) << 8,
                          UInt32(e[12]) | UInt32(e[13]) << 8 | UInt32(e[14]) << 16 | UInt32(e[15]) << 24, svc))
        }
        for id in Displays.active() where CGDisplayIsBuiltin(id) == 0 {
            if let i = found.firstIndex(where: {
                $0.vendor == CGDisplayVendorNumber(id) && $0.model == CGDisplayModelNumber(id) && $0.serial == CGDisplaySerialNumber(id)
            }) { services[id] = found.remove(at: i).svc }
        }
    }

    private static func checksum(_ b: [UInt8]) -> UInt8 { b.reduce(0x6E ^ 0x51, ^) }

    /// Blocking (~50 ms per attempt) — call off the main thread in the app.
    static func read(_ svc: AnyObject, _ vcp: UInt8) -> (cur: Int, max: Int)? {
        guard let readI2C, let writeI2C else { return nil }
        let p = Unmanaged.passUnretained(svc).toOpaque()
        var req: [UInt8] = [0x82, 0x01, vcp]; req.append(checksum(req))
        for _ in 0..<3 {
            if writeI2C(p, 0x37, 0x51, &req, UInt32(req.count)) == kIOReturnSuccess {
                usleep(40_000)
                var rep = [UInt8](repeating: 0, count: 11)
                if readI2C(p, 0x37, 0x51, &rep, UInt32(rep.count)) == kIOReturnSuccess,
                   rep[2] == 0x02, rep[3] == 0, rep[4] == vcp {
                    let max = Int(rep[6]) << 8 | Int(rep[7])
                    if max > 0 { return (Int(rep[8]) << 8 | Int(rep[9]), max) }
                }
            }
            usleep(50_000)
        }
        return nil
    }

    static func write(_ svc: AnyObject, _ vcp: UInt8, _ value: Int) {
        guard let writeI2C else { return }
        let p = Unmanaged.passUnretained(svc).toOpaque()
        var req: [UInt8] = [0x84, 0x03, vcp, UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]; req.append(checksum(req))
        for _ in 0..<2 {
            if writeI2C(p, 0x37, 0x51, &req, UInt32(req.count)) == kIOReturnSuccess { return }
            usleep(20_000)
        }
    }

    private static var pending: [String: Int] = [:]
    private static let lock = NSLock()

    /// Queue a write from the main thread; while one is in flight only the latest value is kept,
    /// so dragging a slider doesn't pile up slow bus writes.
    static func set(_ svc: AnyObject, _ id: CGDirectDisplayID, _ vcp: UInt8, _ value: Int) {
        let k = key(id, vcp)
        if let c = cache[k] { cache[k] = (value, c.max) }
        lock.lock(); let idle = pending.updateValue(value, forKey: k) == nil; lock.unlock()
        guard idle else { return }
        queue.async {
            lock.lock(); let v = pending.removeValue(forKey: k); lock.unlock()
            if let v { write(svc, vcp, v); usleep(50_000) }  // give the monitor time before the next write
        }
    }
}

/// Built-in display brightness via the private DisplayServices framework.
enum BuiltIn {
    private static let lib = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let get = sym(lib, "DisplayServicesGetBrightness",
        (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let set = sym(lib, "DisplayServicesSetBrightness",
        (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)

    static func brightness(_ id: CGDirectDisplayID) -> Float? {
        var v: Float = 0
        guard let get, get(id, &v) == 0 else { return nil }
        return v
    }
    static func setBrightness(_ id: CGDirectDisplayID, _ v: Float) { _ = set?(id, v) }
}

/// Brightness 0–100 for any display; blocking, for the CLI.
enum Brightness {
    static func get(_ id: CGDirectDisplayID) -> Int? {
        if CGDisplayIsBuiltin(id) != 0 { return BuiltIn.brightness(id).map { Int(($0 * 100).rounded()) } }
        DDC.refresh()
        guard let svc = DDC.services[id], let r = DDC.read(svc, DDC.brightness) else { return nil }
        return min(100, r.cur * 100 / r.max)
    }
    static func set(_ id: CGDirectDisplayID, _ v: Int) -> Bool {
        if CGDisplayIsBuiltin(id) != 0 { BuiltIn.setBrightness(id, Float(v) / 100); return BuiltIn.brightness(id) != nil }
        DDC.refresh()
        guard let svc = DDC.services[id], let r = DDC.read(svc, DDC.brightness) else { return false }
        DDC.write(svc, DDC.brightness, v * r.max / 100)
        return true
    }
}

/// Volume of the default output device. Monitors over HDMI/DisplayPort usually have no
/// software volume, so callers fall back to DDC on the display with the same name.
enum Audio {
    private static func address(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let mainVolume: AudioObjectPropertySelector = 0x766D7663  // 'vmvc', kAudioHardwareServiceDeviceProperty_VirtualMainVolume

    static func defaultOutput() -> AudioObjectID? {
        var dev = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        let err = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &dev)
        return err == noErr && dev != 0 ? dev : nil
    }

    static func defaultInput() -> AudioObjectID? { defaultDevice(input: true) }

    static func defaultDevice(input: Bool) -> AudioObjectID? {
        guard input else { return defaultOutput() }
        var dev = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        let err = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &dev)
        return err == noErr && dev != 0 ? dev : nil
    }

    /// The devices System Settings would offer for that direction: those with streams that way
    /// which may be made the default. A device with both a microphone and speakers is in both lists.
    static func devices(input: Bool) -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var all = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &all) == noErr else { return [] }
        all = Array(all.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
        let scope = input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
        return all.filter { dev in
            var streams = address(kAudioDevicePropertyStreams, scope), n = UInt32(0)
            guard AudioObjectGetPropertyDataSize(dev, &streams, 0, nil, &n) == noErr, n > 0 else { return false }
            var can = address(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope)
            var flag = UInt32(0), flagSize = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(dev, &can, 0, nil, &flagSize, &flag) == noErr && flag != 0
        }
    }

    @discardableResult
    static func setDefault(_ dev: AudioObjectID, input: Bool) -> Bool {
        var a = address(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
                        kAudioObjectPropertyScopeGlobal)
        var d = dev
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil,
                                          UInt32(MemoryLayout<AudioObjectID>.size), &d) == noErr
    }

    static func name(_ dev: AudioObjectID) -> String? {
        var name: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var a = address(kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    /// 0–1, or nil if the device has no settable software volume.
    static func volume(_ dev: AudioObjectID) -> Float? {
        var a = address(mainVolume, kAudioDevicePropertyScopeOutput)
        var settable: DarwinBoolean = false
        guard AudioObjectHasProperty(dev, &a), AudioObjectIsPropertySettable(dev, &a, &settable) == noErr, settable.boolValue
        else { return nil }
        var v: Float32 = 0, size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    static func setVolume(_ dev: AudioObjectID, _ v: Float) {
        var a = address(mainVolume, kAudioDevicePropertyScopeOutput)
        var value = Float32(v)
        AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    /// The display whose speakers are the default output, if its volume has to go over DDC.
    static func ddcDisplay(for dev: AudioObjectID) -> CGDirectDisplayID? {
        guard volume(dev) == nil, let n = name(dev) else { return nil }
        return Displays.active().first { Displays.name(of: $0) == n }
    }
}

/// Reconnect every disabled display. Returns whether any display was reconnected.
@discardableResult
func reconnectAll() -> Bool {
    let disabled = Displays.known().filter { !Displays.isEnabled($0.id) }
    for d in disabled { Displays.set(d.id, enabled: true) }
    return !disabled.isEmpty
}

/// Forget displays that are physically gone. The built-in display is never forgotten: it can't be
/// unplugged, and if it's still disabled the safety net needs to know about it.
func forgetUnplugged() { Displays.save(Displays.known().filter { Displays.isEnabled($0.id) || Displays.isBuiltin($0) }) }

/// Forget one display if it's still not active, i.e. physically gone. Returns whether it was forgotten.
/// Plugging it back in makes it active again, and known() picks it up from there.
@discardableResult
func forgetIfGone(_ id: CGDirectDisplayID) -> Bool {
    let list = Displays.known()
    if Displays.isEnabled(id) || list.contains(where: { $0.id == id && Displays.isBuiltin($0) }) { return false }
    Displays.save(list.filter { $0.id != id })
    return true
}

/// Safety net: with the lid open and no external display active, a built-in display we disabled must
/// come back on (e.g. it was disconnected while an external was in use, then the lid was closed, the
/// external unplugged and the lid opened again). Nothing else is touched: with the lid closed the user
/// may be shutting down or carrying the Mac away, and an external display that went missing may just
/// be asleep or switched off. Disconnecting the last active display is blocked in Displays.set.
/// Only while the screens are awake, and only once no external has been active for a while, so an
/// external still waking up doesn't turn on a built-in display the user turned off.
func ensureAScreen() {
    let act = Displays.active()
    // A built-in display disconnected behind the closed lid was only a stray one; opening the lid
    // must light it up as usual, external displays or not.
    // Only looked at once the lid is open: while it's closed nothing can be done anyway, and the
    // list of active displays may not have caught up with the disconnect yet.
    if UserDefaults.standard.bool(forKey: Displays.lidClosedDisableKey), !Lid.isClosed, !screensAsleep {
        UserDefaults.standard.removeObject(forKey: Displays.lidClosedDisableKey)
        let off = Displays.saved().filter { Displays.isBuiltin($0) && !act.contains($0.id) }
        if !off.isEmpty {
            for d in off { Displays.set(d.id, enabled: true) }
            return
        }
    }
    let off = screensAsleep || Lid.isClosed || act.contains(where: { CGDisplayIsBuiltin($0) == 0 }) ? []
        : Displays.saved().filter { Displays.isBuiltin($0) && !act.contains($0.id) }
    guard !off.isEmpty else { aloneSince = nil; return }
    let since = aloneSince ?? Date()
    aloneSince = since
    guard Date().timeIntervalSince(since) >= 8 else { return }
    aloneSince = nil
    for d in off { Displays.set(d.id, enabled: true) }
}
/// Set from screen sleep/wake notifications; also covers system sleep and DarkWake, when the screens stay off.
var screensAsleep = false
private var aloneSince: Date?

/// Blocking version for the CLI; the menu bar app must not sleep on the main thread.
func resetAllConnections() {
    if reconnectAll() { Thread.sleep(forTimeInterval: 1.5) }  // let reconnected displays come online
    forgetUnplugged()
}

// MARK: - Keep awake

enum AwakeMode: String { case off, always, battery, ac }

/// Caffeinate-style keep-awake. Two IOPM assertions, like `caffeinate -i -s`: one stops idle sleep,
/// the other (honored on AC power only) also keeps the Mac running with the lid closed. On battery
/// the lid still sleeps it unless system sleep is disabled (`pmset disablesleep 1`), which needs
/// root, so a one-time sudoers rule lets us run exactly that command without a password.
enum KeepAwake {
    static let key = "keepAwake", ownedKey = "sleepDisabledByUs", screenKey = "keepScreen"
    static let sudoers = "/etc/sudoers.d/displaytoggle"
    private static var assertions: [IOPMAssertionID] = []
    /// Held on top of `assertions` while the screen (and the lid logo, which only glows while the
    /// built-in screen is on) should stay lit too.
    private static var screenAssertion: IOPMAssertionID?
    private static var helperOK: Bool?
    private static var installing = false
    /// Called after every update, so the menu bar icon can follow the state.
    static var onChange: (() -> Void)?

    static var mode: AwakeMode {
        get { AwakeMode(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key); update() }
    }

    /// Separate from `mode`: also keep the screen from idle-dimming/sleeping. Off by default.
    static var screenMode: AwakeMode {
        get { AwakeMode(rawValue: UserDefaults.standard.string(forKey: screenKey) ?? "") ?? .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: screenKey); update() }
    }

    /// Whether macOS is running off the battery. This is what the system itself acts on (lid-closed
    /// sleep, the low-battery cutoff), so the mechanism follows it; the modes follow `pluggedIn()`.
    static func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return type as String == kIOPMBatteryPowerKey
    }

    /// Whether a power adapter is attached, even one the Mac isn't drawing from. Charge limiters
    /// such as AlDente can switch the adapter off to discharge: macOS then reports battery power and
    /// no external power (`ExternalConnected`, `IOPSCopyExternalPowerAdapterDetails` all say so),
    /// but the battery still lists the adapter it negotiated with until the cable is pulled.
    static func pluggedIn() -> Bool {
        if !onBattery() { return true }
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return false }
        defer { IOObjectRelease(svc) }
        let raw = IORegistryEntryCreateCFProperty(svc, "AppleRawAdapterDetails" as CFString, nil, 0)?.takeRetainedValue()
        return (raw as? [Any])?.isEmpty == false
    }

    /// Whether any battery is at or below 10%. Below that we stop disabling sleep, so a closed Mac
    /// on battery gets to sleep (and save its state) instead of running until it dies.
    static func batteryLow() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return list.contains { ps in
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
            else { return false }
            return cur * 100 / max <= 10
        }
    }

    /// Whether the current mode applies to the current power source.
    static var isActive: Bool { applies(mode) }
    static var screenActive: Bool { applies(screenMode) && !(onBattery() && batteryLow()) }

    static func applies(_ m: AwakeMode) -> Bool {
        switch m {
        case .off: return false
        case .always: return true
        case .battery: return !pluggedIn()
        case .ac: return pluggedIn()
        }
    }

    /// Apply the saved mode and follow power source changes (plugging in / unplugging).
    static func start() {
        if let src = IOPSNotificationCreateRunLoopSource({ _ in KeepAwake.update() }, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        }
        update()
    }

    static func update() {
        let on = isActive
        if on && assertions.isEmpty {
            for type in [kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionTypePreventSystemSleep] {
                var id: IOPMAssertionID = 0
                if IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                               "DisplayToggle Keep Awake" as CFString, &id) == kIOReturnSuccess { assertions.append(id) }
            }
        } else if !on { releaseAssertions() }
        setScreenAssertion(screenActive)
        setSleepDisabled(on && onBattery() && !batteryLow())
        onChange?()
    }

    /// Undo everything, e.g. on quit, so the Mac never stays sleepless behind our back.
    static func stop() {
        releaseAssertions()
        setScreenAssertion(false)
        setSleepDisabled(false)
    }

    private static func releaseAssertions() { assertions.forEach { IOPMAssertionRelease($0) }; assertions = [] }

    /// Like `caffeinate -d`. There's no public API for the PROLED MacBook Pro's lid logo; macOS keeps
    /// it lit whenever the built-in screen is on, so keeping the screen on is what keeps it glowing.
    private static func setScreenAssertion(_ on: Bool) {
        if on, screenAssertion == nil {
            var id: IOPMAssertionID = 0
            if IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                           IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                           "DisplayToggle Keep Screen On" as CFString, &id) == kIOReturnSuccess { screenAssertion = id }
        } else if !on, let id = screenAssertion {
            IOPMAssertionRelease(id); screenAssertion = nil
        }
    }

    /// Whether a mode can be active on battery, where only `pmset disablesleep` survives a closed lid.
    /// Plugged In counts only while the attached adapter is switched off (see `pluggedIn`).
    static func needsHelper(_ m: AwakeMode) -> Bool { m == .always || m == .battery || (m == .ac && onBattery() && pluggedIn()) }

    @discardableResult
    private static func run(_ path: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    static var helperInstalled: Bool {
        if helperOK != true { helperOK = run("/usr/bin/sudo", ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", "1"]) }
        return helperOK!
    }

    /// Ask for an admin password once to install the sudoers rule, then report whether it's in place.
    /// Runs in a separate osascript process: shown from our own (menu bar, never frontmost) process,
    /// the password dialog doesn't get keyboard focus.
    static func installHelper(_ done: @escaping (Bool) -> Void) {
        if helperInstalled { done(true); return }
        guard !installing else { return }  // a password dialog is already up
        installing = true
        let line = "\(NSUserName()) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        let sh = "f=$(/usr/bin/mktemp) && printf '%s\\n' '\(line)' > \"$f\" && /usr/sbin/visudo -cf \"$f\" && "
            + "/usr/bin/install -m 0440 -o root -g wheel \"$f\" \(sudoers); rc=$?; rm -f \"$f\"; exit $rc"
        let quoted = sh.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let script = "do shell script \"\(quoted)\" with prompt \"\(L("awakeHelperPrompt"))\" with administrator privileges"
        DispatchQueue.global().async {
            run("/usr/bin/osascript", ["-e", script])
            DispatchQueue.main.async { installing = false; helperOK = nil; done(helperInstalled) }
        }
    }

    /// Whether system sleep is currently disabled (`pmset -g` shows "SleepDisabled 1").
    private static func sleepDisabled() -> Bool {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); p.arguments = ["-g"]
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return out.split(separator: "\n").contains { $0.split(whereSeparator: \.isWhitespace) == ["SleepDisabled", "1"] }
    }

    private static func setSleepDisabled(_ on: Bool) {
        let owned = UserDefaults.standard.bool(forKey: ownedKey)
        // Only ever undo what we did ourselves; leave a user's own `pmset disablesleep` alone.
        guard on != owned, helperInstalled else { return }
        if on && sleepDisabled() { return }  // already disabled by the user: don't claim it
        if run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"]) {
            UserDefaults.standard.set(on, forKey: ownedKey)
        }
    }
}

// MARK: - Menu bar app

/// The first of these SF Symbols the system has (newer names first), sized for a menu row.
func menuSymbol(_ names: String...) -> NSImage? {
    for n in names {
        if let i = NSImage(systemSymbolName: n, accessibilityDescription: nil) {
            return i.withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        }
    }
    return nil
}

/// A display's header row: name and status on the left, icon buttons on the right.
final class DisplayHeaderView: NSView {
    /// Where the text starts, after the icon column. Sliders below a row start here too, in line
    /// with a standard menu item indented one level.
    static let textX: CGFloat = 32
    struct Button { let symbol: String; let tip: String; let tint: NSColor; let action: () -> Void }
    private let buttons: [Button]
    private let name: NSTextField, detail: NSTextField, image = NSImageView(), arrow = NSImageView()
    /// Set for a row that does something as a whole (opens a submenu, or runs `onClick`): it then
    /// lights up under the pointer like a standard menu item. Rows that only carry buttons don't,
    /// since nothing happens when the row itself is clicked.
    var highlights = false
    var onClick: (() -> Void)? { didSet { highlights = highlights || onClick != nil } }
    private var hover = false, shown = false
    private var controls: [NSButton] = []

    /// `chevron` marks a row whose menu item opens a submenu, which a custom view doesn't get for free.
    /// `icon` goes in a column of its own on the left, with the text after it.
    init(icon: String, title: String, sub: String, buttons: [Button], chevron: Bool = false) {
        self.buttons = buttons
        name = NSTextField(labelWithString: title)
        name.font = .menuFont(ofSize: 0)
        detail = NSTextField(labelWithString: sub)
        detail.font = .menuFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .secondaryLabelColor
        let textW = max(name.fittingSize.width, detail.fittingSize.width)
        let textX = DisplayHeaderView.textX
        let width = max(260, textX + textW + 12 + CGFloat(buttons.count) * 26 + (chevron ? 16 : 0) + 10)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 38))
        autoresizingMask = .width
        name.frame = NSRect(x: textX, y: 19, width: textW, height: 16)
        detail.frame = NSRect(x: textX, y: 4, width: textW, height: 14)
        image.frame = NSRect(x: 9, y: 9, width: 20, height: 20)
        image.image = menuSymbol(icon); image.contentTintColor = .secondaryLabelColor
        image.imageScaling = .scaleNone
        [image, name, detail].forEach(addSubview)
        if chevron {
            arrow.frame = NSRect(x: width - 22, y: 12, width: 12, height: 14)
            arrow.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
            arrow.contentTintColor = .tertiaryLabelColor; arrow.autoresizingMask = .minXMargin
            addSubview(arrow)
            highlights = true
        }
        var x = width - 10 - (chevron ? 16 : 0)
        for (i, b) in buttons.enumerated().reversed() {
            x -= 26
            let btn = NSButton(image: NSImage(systemSymbolName: b.symbol, accessibilityDescription: b.tip) ?? NSImage(),
                               target: self, action: #selector(clicked(_:)))
            btn.isBordered = false; btn.imagePosition = .imageOnly
            btn.tag = i; btn.toolTip = b.tip; btn.contentTintColor = b.tint
            btn.frame = NSRect(x: x, y: 9, width: 24, height: 20); btn.autoresizingMask = .minXMargin
            addSubview(btn); controls.append(btn)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked(_ sender: NSButton) {
        enclosingMenuItem?.menu?.cancelTracking()
        buttons[sender.tag].action()
    }

    // The menu marks the item as highlighted (also when it's reached with the arrow keys, or while
    // its submenu is open); the pointer is tracked as well, so the row is redrawn when it moves.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        guard highlights else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true }
    override func viewDidMoveToWindow() { hover = false; needsDisplay = true }

    override func mouseUp(with event: NSEvent) {
        guard let onClick, bounds.contains(convert(event.locationInWindow, from: nil)) else { return super.mouseUp(with: event) }
        enclosingMenuItem?.menu?.cancelTracking()
        onClick()
    }

    override func draw(_ dirtyRect: NSRect) {
        let on = highlights && (hover || enclosingMenuItem?.isHighlighted == true)
        if on {
            // The shape and color of a standard item's highlight.
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 5, yRadius: 5).fill()
        }
        guard on != shown else { return }
        shown = on
        let text = NSColor.selectedMenuItemTextColor
        name.textColor = on ? text : .labelColor
        detail.textColor = on ? text.withAlphaComponent(0.8) : .secondaryLabelColor
        image.contentTintColor = on ? text : .secondaryLabelColor
        arrow.contentTintColor = on ? text : .tertiaryLabelColor
        // An accent-colored button would vanish into the highlight.
        for b in controls { b.contentTintColor = on ? text : buttons[b.tag].tint }
    }
}

final class ModeItem: NSMenuItem { var displayID: CGDirectDisplayID = 0; var target_mode: Mode? }

/// A menu row with an icon, a slider and a percentage.
final class SliderView: NSView {
    let slider = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()
    /// The icon for a percentage, for a slider whose icon follows its value.
    var symbolFor: ((Int) -> String)? { didSet { updateLabel() } }
    var onChange: ((Int) -> Void)?
    private(set) var touched = false

    /// `inset` is where the icon starts: by default in line with the text of the row above.
    init(symbol: String, tip: String, inset: CGFloat = DisplayHeaderView.textX) {
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        autoresizingMask = .width
        toolTip = tip
        // Left-aligned in a box wide enough for the widest one, so the icon doesn't shift as it changes.
        icon.frame = NSRect(x: inset, y: 5, width: 20, height: 16)
        icon.imageAlignment = .alignLeft; icon.imageScaling = .scaleNone
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        icon.contentTintColor = .secondaryLabelColor
        slider.frame = NSRect(x: inset + 22, y: 3, width: 260 - (inset + 22) - 52, height: 20)
        slider.autoresizingMask = .width
        slider.controlSize = .small
        slider.isContinuous = true
        slider.isEnabled = false
        slider.target = self; slider.action = #selector(changed)
        label.frame = NSRect(x: 260 - 48, y: 5, width: 36, height: 16)
        label.autoresizingMask = .minXMargin
        label.alignment = .right
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        label.textColor = .secondaryLabelColor
        [icon, slider, label].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ value: Int, max: Int) {
        slider.maxValue = Double(max); slider.integerValue = value; slider.isEnabled = true; updateLabel()
    }
    private func updateLabel() {
        let pct = Int((slider.doubleValue / slider.maxValue * 100).rounded())
        label.stringValue = "\(pct)%"
        if slider.isEnabled, let name = symbolFor?(pct), let image = NSImage(systemSymbolName: name, accessibilityDescription: toolTip) {
            icon.image = image
        }
    }
    @objc private func changed() { touched = true; updateLabel(); onChange?(slider.integerValue) }
}

/// The horizontal extent of what an image actually draws, in points.
func inkSpan(_ image: NSImage) -> ClosedRange<CGFloat>? {
    let scale = 4, w = Int(image.size.width.rounded(.up)) * scale, h = Int(image.size.height.rounded(.up)) * scale
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    rep.size = NSSize(width: w / scale, height: h / scale)  // before the context, which takes its scale from it
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.bitmapData else { return nil }
    let inked = (0..<w).filter { x in (0..<h).contains { y in data[y * rep.bytesPerRow + x * 4 + 3] > 16 } }
    guard let lo = inked.first, let hi = inked.last else { return nil }
    return CGFloat(lo) / CGFloat(scale)...CGFloat(hi + 1) / CGFloat(scale)
}

/// The menu bar icon, with a small dot in its top right corner while keep-awake is in effect.
/// The symbol is wider than what it draws, and the menu bar clips an image to the item, so the
/// image is trimmed to the drawn part and the dot goes at the edge of that, above the MacBook.
/// Drawn on demand, as pre-rendered bitmaps show up at half size in the menu bar. Still a
/// template image, so it follows the menu bar's color and highlight.
func statusIcon(awake: Bool) -> NSImage? {
    // A large monitor next to a smaller MacBook; older systems lack that symbol, so fall back.
    guard let base = NSImage(systemSymbolName: "desktopcomputer.and.macbook", accessibilityDescription: nil)
        ?? NSImage(systemSymbolName: "display.2", accessibilityDescription: nil) else { return nil }
    let ink = inkSpan(base) ?? 0...base.size.width
    let left = ink.lowerBound.rounded(.down)
    let size = NSSize(width: (ink.upperBound - left).rounded(.up), height: base.size.height)
    let icon = NSImage(size: size, flipped: false) { r in
        base.draw(in: NSRect(x: -left, y: 0, width: base.size.width, height: base.size.height))
        guard awake else { return true }
        let dot = NSRect(x: r.maxX - 5, y: r.maxY - 5, width: 5, height: 5)
        // Clear a thin ring first, so the dot stays apart from whatever the symbol has there.
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: dot.insetBy(dx: -1, dy: -1)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSColor.black.setFill()
        NSBezierPath(ovalIn: dot).fill()
        return true
    }
    icon.isTemplate = true
    icon.accessibilityDescription = awake ? "DisplayToggle, \(L("keepAwake"))" : "DisplayToggle"
    return icon
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    var item: NSStatusItem!
    var relayout: DispatchWorkItem?
    var signals: [DispatchSourceSignal] = []
    var safetyTimer: Timer?
    var menuOpen = false, needsReshow = false
    var menuState = ""

    func applicationDidFinishLaunching(_ n: Notification) {
        // A plain SIGTERM (e.g. `pkill` in `make install`/`uninstall`) would skip applicationWillTerminate
        // and leave sleep disabled; route it through a normal quit instead.
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume(); signals.append(src)
        }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateIcon()
        KeepAwake.onChange = { [weak self] in self?.updateIcon() }
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false; item.menu = menu

        // Safety net: with the lid open, don't leave the built-in display disconnected when no external
        // display is left (see ensureAScreen). Opening the lid brings no display event, so besides
        // reacting to display changes, also check periodically — it's cheap.
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            guard !flags.contains(.beginConfigurationFlag) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                ensureAScreen(); (NSApp.delegate as? AppDelegate)?.refreshMenuIfChanged()
            }
        }, nil)
        let ws = NSWorkspace.shared.notificationCenter
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.willSleepNotification, true),
                               (NSWorkspace.screensDidWakeNotification, false), (NSWorkspace.didWakeNotification, false)] {
            ws.addObserver(forName: name, object: nil, queue: .main) { _ in screensAsleep = asleep; ensureAScreen() }
        }
        // Common modes, so it keeps running while our menu is open; it also catches the lid
        // opening or closing, which has no notification, to keep an open menu up to date.
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in ensureAScreen(); self?.refreshMenuIfChanged() }
        RunLoop.main.add(timer, forMode: .common)
        safetyTimer = timer
        ensureAScreen()

        // After a display change the menu bar is rebuilt and status items can end up overlapping;
        // once things settle, hide and re-show ours so the system lays it out again. Hiding it would
        // close an open menu, so then wait until the menu closes.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.relayout?.cancel()
            let work = DispatchWorkItem { self?.reshowItem() }
            self?.relayout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
        }

        KeepAwake.start()
    }

    func applicationWillTerminate(_ n: Notification) { KeepAwake.stop() }

    func updateIcon() { item.button?.image = statusIcon(awake: KeepAwake.isActive) }

    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) {
        menuOpen = false
        if needsReshow { DispatchQueue.main.async { self.reshowItem() } }
    }

    func reshowItem() {
        guard !menuOpen else { needsReshow = true; return }
        needsReshow = false
        item.isVisible = false
        DispatchQueue.main.async { self.item.isVisible = true }
    }

    /// What the menu shows that can change on its own while it's open.
    var currentMenuState: String { "\(Audio.defaultOutput() ?? 0) \(Audio.defaultInput() ?? 0) \(Displays.active()) \(Lid.isClosed) \(KeepAwake.isActive) \(KeepAwake.screenActive)" }

    /// Rebuild an open menu when displays, the lid or the power source changed. Only on a change,
    /// so a slider being dragged isn't torn down every tick.
    func refreshMenuIfChanged() {
        guard menuOpen, let menu = item.menu, currentMenuState != menuState else { return }
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menuState = currentMenuState
        menu.removeAllItems()
        DDC.refresh()
        for d in Displays.known() {
            let on = Displays.isEnabled(d.id)
            let main = on && CGDisplayIsMain(d.id) != 0 ? " (\(L("main")))" : ""

            let lid = Displays.lidClosed(d)
            // The app behind a virtual display decides when it's there; no button to pull it away.
            let managed = on && Displays.isAppManaged(d)
            var sub = on ? Modes.current(d.id).map { "\($0.sizeLabel) · \($0.hzLabel)" } ?? L("connected")
                : L(lid ? "lidClosed" : "disconnected")
            if managed { sub += " · \(L("virtual"))" }
            let id = d.id
            var buttons = lid || managed ? [] : [DisplayHeaderView.Button(
                symbol: on ? "cable.connector" : "cable.connector.slash", tip: on ? L("disconnect") : L("connect"),
                tint: on ? .controlAccentColor : .secondaryLabelColor, action: { [weak self] in self?.toggle(id) })]
            if !on && !lid {
                buttons.append(.init(symbol: "arrow.clockwise", tip: L("resetTip"), tint: .secondaryLabelColor,
                                     action: { [weak self] in self?.reset(id) }))
            }
            let header = NSMenuItem()
            // The row shows the current mode, so it is also the way to the others.
            header.view = DisplayHeaderView(icon: Displays.symbol(d), title: d.name + main, sub: sub, buttons: buttons, chevron: on)
            if on { header.title = d.name; header.submenu = modesMenu(d.id); header.view?.toolTip = L("modes") }
            menu.addItem(header)

            if on, let row = brightnessRow(d.id) { menu.addItem(row) }
            menu.addItem(.separator())
        }
        // The pickers stay even when the current output has no volume to set, or there would be
        // no way back from such a device.
        let before = menu.numberOfItems
        if let row = audioRow(input: false) { menu.addItem(row) }
        if let dev = Audio.defaultOutput(), let row = volumeRow(dev) { menu.addItem(row) }
        if let row = audioRow(input: true) { menu.addItem(row) }
        if menu.numberOfItems > before { menu.addItem(.separator()) }
        let resetAll = NSMenuItem(title: L("resetConnections"), action: #selector(resetConnections), keyEquivalent: "r")
        resetAll.target = self
        // A custom row like the ones around it: a plain item would sit further right, in line
        // with the titles below that leave room for a checkmark. ⌘R still works through the item.
        resetAll.view = DisplayHeaderView(icon: "arrow.triangle.2.circlepath", title: L("resetConnections"), sub: L("allDisplays") + " · ⌘R", buttons: [])
        (resetAll.view as? DisplayHeaderView)?.onClick = { [weak self] in self?.resetConnections() }
        resetAll.view?.toolTip = L("resetAllTip")
        menu.addItem(resetAll)
        menu.addItem(.separator())
        menu.addItem(awakeRow())
        menu.addItem(screenRow())
        menu.addItem(.separator())
        // Always reflect the real system state, read fresh each time the menu opens.
        let login = NSMenuItem(title: L("launchAtLogin"), action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval:
            login.state = .mixed
            login.attributedTitle = titled(L("launchAtLogin"), sub: L("needsApproval"))
        default: login.state = .off
        }
        login.image = menuSymbol("arrow.up.forward.app")
        menu.addItem(login)
        let lang = NSMenuItem(title: L("language"), action: nil, keyEquivalent: "")
        let langMenu = NSMenu()
        let curLang = UserDefaults.standard.string(forKey: "language") ?? ""
        for (code, title) in [("", L("system")), ("en", "English"), ("zh", "简体中文")] {
            let i = NSMenuItem(title: title, action: #selector(setLanguage(_:)), keyEquivalent: "")
            i.representedObject = code; i.target = self; i.state = code == curLang ? .on : .off
            langMenu.addItem(i)
        }
        lang.submenu = langMenu; lang.image = menuSymbol("globe")
        menu.addItem(lang)
        let quit = NSMenuItem(title: L("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.image = menuSymbol("power")
        menu.addItem(quit)
    }

    /// Same look as a display row: status on the left, one icon per mode on the right, the
    /// selected one in the accent color. Clicking the selected icon turns keep-awake off.
    func awakeRow() -> NSMenuItem {
        let cur = KeepAwake.mode
        var sub = L(cur == .off ? "awakeOff" : KeepAwake.isActive ? "awakeActive" : "awakeIdle")
        if KeepAwake.needsHelper(cur) && !KeepAwake.helperInstalled { sub += " · \(L("awakeNoLid"))" }
        return modeRow(icon: "cup.and.saucer", title: "keepAwake", sub: sub, tip: "awakeTip", prefix: "awake", current: cur) { [weak self] m in
            self?.setAwake(m == KeepAwake.mode ? .off : m)
        }
    }

    /// Same row as Keep Awake, with its own mode. Kept separate so the screen only stays on when asked.
    func screenRow() -> NSMenuItem {
        let cur = KeepAwake.screenMode
        let sub = L(cur == .off ? "awakeOff" : KeepAwake.screenActive ? "awakeActive" : "awakeIdle")
        return modeRow(icon: "lightbulb", title: "keepScreen", sub: sub, tip: "screenTip", prefix: "screen", current: cur) { m in
            DispatchQueue.main.async { KeepAwake.screenMode = m == KeepAwake.screenMode ? .off : m }
        }
    }

    func modeRow(icon: String, title: String, sub: String, tip: String, prefix: String, current: AwakeMode,
                 pick: @escaping (AwakeMode) -> Void) -> NSMenuItem {
        // Later SF Symbols first, older fallbacks after.
        let modes: [(AwakeMode, [String], String)] = [(.always, ["infinity"], "Always"),
            (.battery, ["battery.75percent", "battery.75", "battery.100"], "Battery"),
            (.ac, ["powerplug", "bolt"], "AC")]
        let buttons = modes.map { m, symbols, suffix in
            DisplayHeaderView.Button(
                symbol: symbols.first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil } ?? symbols[0],
                tip: L(prefix + suffix), tint: m == current ? .controlAccentColor : .secondaryLabelColor,
                action: { pick(m) })
        }
        let item = NSMenuItem()
        item.view = DisplayHeaderView(icon: icon, title: L(title), sub: sub, buttons: buttons)
        item.view?.toolTip = L(tip)
        return item
    }

    func modesMenu(_ id: CGDirectDisplayID) -> NSMenu {
        let sub = NSMenu()
        sub.addItem(sectionHeader(L("resolution")))
        let cur = Modes.current(id)
        for m in Modes.sizes(id) {
            var title = m.sizeLabel
            if m.isDefault { title += " — \(L("default"))" }
            sub.addItem(modeItem(title, id, m, checked: m.sizeKey == cur?.sizeKey))
        }
        let rates = Modes.rates(id)
        if rates.count > 1 {
            sub.addItem(.separator())
            sub.addItem(sectionHeader(L("refresh")))
            for m in rates { sub.addItem(modeItem(m.hzLabel, id, m, checked: m.hz == cur?.hz)) }
        }
        return sub
    }

    /// Output or input: the current device, and a submenu to pick another one.
    func audioRow(input: Bool) -> NSMenuItem? {
        let devices = Audio.devices(input: input)
        guard !devices.isEmpty else { return nil }
        let cur = Audio.defaultDevice(input: input)
        let item = NSMenuItem(title: L(input ? "audioInput" : "audioOutput"), action: nil, keyEquivalent: "")
        item.view = DisplayHeaderView(icon: input ? "mic.circle" : "speaker.wave.2.circle", title: item.title, sub: cur.flatMap(Audio.name) ?? "—", buttons: [], chevron: true)
        let sub = NSMenu()
        for dev in devices {
            let i = NSMenuItem(title: Audio.name(dev) ?? "\(dev)", action: #selector(setAudioDevice(_:)), keyEquivalent: "")
            i.target = self; i.tag = Int(dev); i.representedObject = input; i.state = dev == cur ? .on : .off
            sub.addItem(i)
        }
        item.submenu = sub
        return item
    }

    @objc func setAudioDevice(_ sender: NSMenuItem) {
        guard let input = sender.representedObject as? Bool else { return }
        if !Audio.setDefault(AudioObjectID(sender.tag), input: input) { alertLater(L("failed")) }
    }

    func sliderItem(_ view: SliderView) -> NSMenuItem { let i = NSMenuItem(); i.view = view; return i }

    func brightnessRow(_ id: CGDirectDisplayID) -> NSMenuItem? {
        let view = SliderView(symbol: "sun.max", tip: L("brightness"))
        if CGDisplayIsBuiltin(id) != 0 {
            guard let v = BuiltIn.brightness(id) else { return nil }
            view.show(Int((v * 100).rounded()), max: 100)
            view.onChange = { BuiltIn.setBrightness(id, Float($0) / 100) }
        } else {
            guard let svc = DDC.services[id] else { return nil }
            loadDDC(view, svc, id, DDC.brightness)
        }
        return sliderItem(view)
    }

    func volumeRow(_ dev: AudioObjectID) -> NSMenuItem? {
        let view = SliderView(symbol: "speaker.wave.2", tip: L("volume"))
        // Muted, then one more wave per third, as the system's own volume icon does.
        view.symbolFor = { $0 == 0 ? "speaker.slash" : $0 < 34 ? "speaker.wave.1" : $0 < 67 ? "speaker.wave.2" : "speaker.wave.3" }
        if let v = Audio.volume(dev) {
            view.show(Int((v * 100).rounded()), max: 100)
            view.onChange = { Audio.setVolume(dev, Float($0) / 100) }
        } else if let id = Audio.ddcDisplay(for: dev), let svc = DDC.services[id] {
            loadDDC(view, svc, id, DDC.volume)
        } else { return nil }
        return sliderItem(view)
    }

    /// Show the cached value right away, then read the real one off the main thread (DDC is slow).
    func loadDDC(_ view: SliderView, _ svc: AnyObject, _ id: CGDirectDisplayID, _ vcp: UInt8) {
        let k = DDC.key(id, vcp)
        if let c = DDC.cache[k] { view.show(c.cur, max: c.max) }
        view.onChange = { DDC.set(svc, id, vcp, $0) }
        DDC.queue.async {
            let r = DDC.read(svc, vcp)
            DispatchQueue.main.async {
                guard let r else {
                    if DDC.cache[k] == nil { view.label.stringValue = ""; view.toolTip = L("unsupported") }
                    return
                }
                DDC.cache[k] = r
                if !view.touched { view.show(r.cur, max: r.max) }
            }
        }
    }

    func titled(_ title: String, sub: String) -> NSAttributedString {
        let s = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        s.append(NSAttributedString(string: "\n" + sub, attributes: [
            .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor]))
        return s
    }

    func sectionHeader(_ t: String) -> NSMenuItem {
        if #available(macOS 14.0, *) { return .sectionHeader(title: t) }
        let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""); i.isEnabled = false; return i
    }

    func modeItem(_ title: String, _ id: CGDirectDisplayID, _ m: Mode, checked: Bool) -> NSMenuItem {
        let i = ModeItem(title: title, action: #selector(setMode(_:)), keyEquivalent: "")
        i.displayID = id; i.target_mode = m; i.target = self; i.state = checked ? .on : .off
        return i
    }

    // Display changes run on the next run loop pass, after the menu has fully closed, so the
    // status bar isn't being torn down and relaid out while our menu is still tracking.
    func toggle(_ id: CGDirectDisplayID) {
        DispatchQueue.main.async {
            let on = !Displays.isEnabled(id)
            if let d = Displays.known().first(where: { $0.id == id }),
               Displays.setSession(d, enabled: on, done: { [weak self] in if let err = $0 { self?.alert(err) } }) { return }
            if let err = Displays.set(id, enabled: on) { self.alertLater(err) }
        }
    }

    @objc func setMode(_ sender: ModeItem) {
        guard let m = sender.target_mode else { return }
        let id = sender.displayID
        DispatchQueue.main.async {
            if let err = Modes.apply(id, m) { self.alertLater(err) }
        }
    }

    @objc func resetConnections() {
        DispatchQueue.main.async {
            // Wait for reconnected displays to come online without blocking the main thread.
            let delay: Double = reconnectAll() ? 1.5 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { forgetUnplugged() }
        }
    }

    /// Make the logical state match the physical one: reconnect if still plugged in, otherwise forget.
    func reset(_ id: CGDirectDisplayID) {
        DispatchQueue.main.async {
            Displays.set(id, enabled: true)
            // Wait for it to come online without blocking the main thread.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { forgetIfGone(id) }
        }
    }

    func setAwake(_ mode: AwakeMode) {
        DispatchQueue.main.async {
            KeepAwake.mode = mode  // the assertions work right away; the helper only adds lid-closed on battery
            guard KeepAwake.needsHelper(mode) else { return }
            // If the dialog is cancelled the menu header says so; picking the mode again asks again.
            KeepAwake.installHelper { if $0 { KeepAwake.update() } }
        }
    }

    @objc func setLanguage(_ sender: NSMenuItem) {
        let code = sender.representedObject as? String ?? ""
        if code.isEmpty { UserDefaults.standard.removeObject(forKey: "language") }
        else { UserDefaults.standard.set(code, forKey: "language") }
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        switch svc.status {
        case .enabled:
            do { try svc.unregister() } catch { alert("\(L("failed")): \(error.localizedDescription)") }
        case .requiresApproval:
            // Registered but blocked by the user in System Settings — only they can allow it.
            requestApproval()
        default:
            do { try svc.register() } catch {
                if svc.status != .requiresApproval { alert("\(L("failed")): \(error.localizedDescription)"); return }
            }
            if svc.status == .requiresApproval { requestApproval() }
        }
    }

    /// Tell the user via a system notification (click opens Login Items); fall back to an alert
    /// if notifications aren't allowed for this app.
    func requestApproval() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                guard granted else { self.approvalAlert(); return }
                let content = UNMutableNotificationContent()
                content.title = L("approvalTitle")
                content.body = L("approvalBody")
                center.add(UNNotificationRequest(identifier: "login-approval", content: content, trigger: nil)) { err in
                    if err != nil { DispatchQueue.main.async { self.approvalAlert() } }
                }
            }
        }
    }

    func approvalAlert() {
        let a = NSAlert()
        a.messageText = L("approvalTitle"); a.informativeText = L("approvalBody")
        a.addButton(withTitle: L("openSettings")); a.addButton(withTitle: L("later"))
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
    }

    // Clicking the notification opens Login Items.
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        SMAppService.openSystemSettingsLoginItems(); done()
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }

    // A menu bar app is never frontmost, so activate first or the alert opens behind other windows.
    func alert(_ s: String) { let a = NSAlert(); a.messageText = s; NSApp.activate(ignoringOtherApps: true); a.runModal() }

    /// Show an error once the display change has settled, so the modal doesn't block the relayout.
    func alertLater(_ s: String) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.alert(s) } }
}

// MARK: - Entry

let args = Array(CommandLine.arguments.dropFirst())
if args.isEmpty {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
} else {
    _ = NSApplication.shared  // makes NSScreen available
    func usage() -> Never {
        print("""
        Usage: DisplayToggle                        launch the menu bar app
               DisplayToggle list                   list displays
               DisplayToggle off|on|toggle <display>
               DisplayToggle modes <display>        list resolutions
               DisplayToggle res <display> <W>x<H> [hidpi] [<Hz>]
               DisplayToggle brightness <display> [0-100]
               DisplayToggle volume [0-100]         volume of the current output device
               DisplayToggle reset [<display>]      reconnect if plugged in, else forget (all if omitted)
               DisplayToggle login [on|off]         launch at login
        <display> = index, display ID, or part of the name
        """); exit(1)
    }
    func display(_ s: String) -> KnownDisplay {
        guard let d = Displays.resolve(s) else { usage() }
        return d
    }

    switch args.first {
    case "list":
        for (i, d) in Displays.known().enumerated() {
            let on = Displays.isEnabled(d.id)
            let main = on && CGDisplayIsMain(d.id) != 0 ? " (\(L("main")))" : ""
            let mode = on ? Modes.current(d.id).map { "  \($0.sizeLabel) @ \($0.hzLabel)" } ?? "" : ""
            print("\(i + 1). [\(L(on ? "connected" : "disconnected"))] \(d.name)\(main)  id=\(d.id)\(mode)")
        }
    case "on", "off", "toggle":
        guard args.count >= 2 else { usage() }
        let d = display(args[1])
        let target = args[0] == "on" ? true : args[0] == "off" ? false : !Displays.isEnabled(d.id)
        // A Sidecar session answers a moment later; wait for it here, where nothing else is running.
        var answer: String?? = nil
        if Displays.setSession(d, enabled: target, done: { answer = .some($0) }) {
            let limit = Date().addingTimeInterval(20)
            while answer == nil && Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
            if case .some(.some(let err)) = answer { print(err); exit(2) }
            if answer == nil { print(L("failed")); exit(2) }
        } else if let err = Displays.set(d.id, enabled: target) { print(err); exit(2) }
        print("\(d.name): \(L(target ? "connected" : "disconnected"))")
    case "modes":
        guard args.count >= 2 else { usage() }
        let d = display(args[1]); let cur = Modes.current(d.id)
        var seen = Set<String>()
        for m in Modes.all(d.id).sorted(by: { ($0.w, $0.h, $0.hz) > ($1.w, $1.h, $1.hz) })
        where seen.insert("\(m.sizeKey)@\(m.hz)").inserted {
            let mark = (m.sizeKey == cur?.sizeKey && m.hz == cur?.hz) ? "*" : " "
            print("\(mark) \(m.sizeLabel) @ \(m.hzLabel)\(m.isDefault ? "  [\(L("default"))]" : "")")
        }
    case "res":
        guard args.count >= 3 else { usage() }
        let d = display(args[1])
        let wh = args[2].lowercased().split(separator: "x").compactMap { Int($0) }
        guard wh.count == 2 else { usage() }
        let rest = args.dropFirst(3).map { $0.lowercased() }
        let wantHiDPI = rest.contains("hidpi")
        let wantHz = rest.compactMap { Int($0.replacingOccurrences(of: "hz", with: "")) }.first
        let candidates = Modes.all(d.id).filter { $0.w == wh[0] && $0.h == wh[1] && $0.hiDPI == wantHiDPI }
            .filter { wantHz == nil || $0.hz == wantHz }
            .sorted { $0.hz > $1.hz }
        guard let m = candidates.first else { print("No matching mode. Try: DisplayToggle modes \(args[1])"); exit(2) }
        if let err = Modes.apply(d.id, m) { print(err); exit(2) }
        print("\(d.name): \(m.sizeLabel) @ \(m.hzLabel)")
    case "brightness":
        guard args.count >= 2 else { usage() }
        let d = display(args[1])
        var value: Int?
        if args.count >= 3 {
            guard let v = Int(args[2]), (0...100).contains(v) else { usage() }
            // Monitors often ignore DDC reads right after a write, so report the value we set.
            value = Brightness.set(d.id, v) ? v : nil
        } else { value = Brightness.get(d.id) }
        guard let v = value else { print("\(d.name): \(L("brightness")) \(L("unsupported"))"); exit(2) }
        print("\(d.name): \(L("brightness")) \(v)%")
    case "volume":
        guard let dev = Audio.defaultOutput() else { print(L("failed")); exit(2) }
        let name = Audio.name(dev) ?? "?"
        let target = args.count >= 2 ? Int(args[1]) : nil
        if args.count >= 2, target == nil || !(0...100).contains(target!) { usage() }
        if Audio.volume(dev) != nil {
            if let t = target { Audio.setVolume(dev, Float(t) / 100) }
            print("\(name): \(L("volume")) \(Int(((Audio.volume(dev) ?? 0) * 100).rounded()))%")
        } else {
            DDC.refresh()
            guard let id = Audio.ddcDisplay(for: dev), let svc = DDC.services[id], let r = DDC.read(svc, DDC.volume)
            else { print("\(name): \(L("volume")) \(L("unsupported"))"); exit(2) }
            var cur = r.cur
            if let t = target { cur = t * r.max / 100; DDC.write(svc, DDC.volume, cur) }
            print("\(name): \(L("volume")) \(min(100, cur * 100 / r.max))%")
        }
    case "reset", "all-on":
        if args.count >= 2 {
            let d = display(args[1])
            if !Displays.isEnabled(d.id) {
                Displays.set(d.id, enabled: true)
                Thread.sleep(forTimeInterval: 1.5)  // let it come online
            }
            print("\(d.name): \(forgetIfGone(d.id) ? L("forgotten") : L("connected"))")
        } else {
            resetAllConnections()
            print(L("resetConnections") + " ✓")
        }
    case "login":
        let svc = SMAppService.mainApp
        do {
            if args.count >= 2 { try args[1] == "on" ? svc.register() : svc.unregister() }
        } catch { print("\(L("failed")): \(error.localizedDescription)"); exit(2) }
        let state: String
        switch svc.status {
        case .enabled: state = "on"
        case .requiresApproval: state = "off (\(L("needsApproval")))"
        default: state = "off"
        }
        print("\(L("launchAtLogin")): \(state)")
    default: usage()
    }
}

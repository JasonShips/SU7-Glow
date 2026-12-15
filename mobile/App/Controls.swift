import Combine
import SwiftUI

struct Notice: Identifiable {
  let id = UUID()
  let text: String
}
@MainActor final class Controller: ObservableObject {
  @Published var lib = Library.decode(UserDefaults.standard.string(forKey: "studioLibrary")) {
    didSet {
      if let data = try? JSONEncoder().encode(lib) {
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: "studioLibrary")
      }
    }
  }
  @Published var tab = 0
  #if os(iOS)
  @Published var incoming: FirmwareDocument?
  @Published var upgrading = false
  private var openRequest = UUID()
  func openFirmware(_ url: URL) {
    guard !upgrading, url.isFileURL, url.pathExtension.lowercased() == "glow" else { return }
    let request = UUID()
    openRequest = request
    Task {
      do {
        let document = try await Task.detached { try FirmwareDocument(url) }.value
        guard !upgrading, openRequest == request else { return }
        tab = 3
        incoming = document
      } catch {
        if openRequest == request { tell(error.localizedDescription) }
      }
    }
  }
  #endif
  @Published var busy = false
  @Published var online = false
  @Published var on = false
  @Published var enabled = false
  @Published var active = 0
  @Published var version = 0
  @Published var latest = ""
  @Published var message = ""
  @Published var address = ""
  @Published var digest: UInt32 = 0
  @Published var notice: Notice?
  let lan = GlowLink(), finder = LampFinder()
  var tasks: Bool { version >= 6 }
  var missing: Int? { tasks ? lib.missingTask : lib.missing }
  func hue(_ tile: Int) -> String {
    tasks ? taskHues[tile < 4 ? lib.triggers[tile] : tile] : hues[tile]
  }
  func swatch(_ tile: Int) -> String {
    tasks ? taskSwatches[tile < 4 ? lib.triggers[tile] : tile] : swatches[tile]
  }
  var synced: Bool { online && enabled && lib.maps(for: version).map(checksum) == digest }
  var status: String { online ? (on ? "已连接 · 已开灯" : "已连接 · 已关灯") : (busy ? "连接中…" : "未连接") }
  func tell(_ text: String) { notice = Notice(text: text) }
  func find(_ mode: String = "resume") {
    guard !busy else { return }
    busy = true
    online = false
    version = 0
    address = ""
    enabled = false
    latest = ""
    active = 0
    lan.select(nil)
    message = "正在查找灯盒…"
    #if targetEnvironment(simulator)
      if lan.simulation {
        connect("127.0.0.1")
        return
      }
    #endif
    finder.start(mode) { [self] kind, value, n, total in
      switch kind {
      case "progress": message = "正在查找  \(n) / \(total)"
      case "found": connect(value)
      default:
        busy = false
        #if os(iOS)
        if mode == "resume", !upgrading, !Bench.identifierHash.isEmpty, InstallReceipt.load()?.pending == true {
          find("search")
          return
        }
        #endif
        message = value.isEmpty ? "请连接灯盒所在的 Wi-Fi" : value
      }
    }
  }
  func connect(_ ip: String) {
    address = ip
    lan.select(ip)
    Task {
      defer { busy = false }
      guard await powerRead() else { return }
      version = 0
      for candidate in (lan.simulation ? [5, 4] : [6, 5, 4]) {
        if !(await packet([0], candidate)).isEmpty {
          version = candidate
          break
        }
      }
      message = version == 0 ? "未检测到自定义灯效接口" : "已连接灯盒"
    }
  }
  func power(_ op: Int) async -> (Int, Int) {
    await withCheckedContinuation { c in lan.power(op) { a, b, _, _ in c.resume(returning: (a, b)) }
    }
  }
  func powerRead() async -> Bool {
    let (code, value) = await power(0)
    online = code == 0
    if online { on = value == 1 } else { message = "灯盒没有响应，请重新连接" }
    return online
  }
  func packet(_ bytes: [Int], _ v: Int? = nil) async -> [Int] {
    let b: [Int] = await withCheckedContinuation { c in
      lan.studio(bytes, version: v ?? version) { c.resume(returning: $0) }
    }
    if b.isEmpty {
      latest = ""
      enabled = false
      active = 0
      digest = 0
    }
    if b.count == 10 {
      enabled = b[1] == 1
      active = b[2]
      latest = String(format: "%02X%02X%02X", b[3], b[4], b[5])
      digest = b[6...9].reversed().reduce(UInt32(0)) { $0 * 256 + UInt32($1) }
    }
    return b
  }
  func run(_ action: @escaping () async -> Void) {
    guard !busy else { return }
    guard online else {
      tab = 3
      find("search")
      return
    }
    busy = true
    Task {
      defer { busy = false }
      await action()
    }
  }
  func check(_ code: Int?) -> Bool {
    guard code == 1 else {
      switch code {
      case 2: tell("灯盒当前不允许操作。请确认总开关已打开，模式为常亮。")
      case 3: tell("灯盒忙。请先结束联动播放，等 10 秒再保存。")
      case 4: tell("灯盒未接受设置，请检查颜色和固件版本。")
      default: tell("没有收到确认。请在「我的」重新连接并核对。")
      }
      return false
    }
    return true
  }
  func setPower(_ value: Bool) async -> Bool {
    guard await powerRead() else {
      tell(message)
      return false
    }
    if on != value || !value {
      let (result, _) = await power(value ? 2 : 1)
      guard result == 0 || check(result) else { return false }
      try? await Task.sleep(nanoseconds: 500_000_000)
      guard await powerRead(), on == value else {
        tell("未确认灯盒开关状态，请刷新后再试。")
        return false
      }
    }
    return true
  }
  func switchLamp(_ value: Bool) {
    run { [self] in if await setPower(value), version > 0 { _ = await packet([0]) } }
  }
  func refresh() { run { [self] in if await powerRead(), version > 0 { _ = await packet([0]) } } }
  func applyHome(_ i: Int) {
    guard online else {
      tab = 3
      find("search")
      return
    }
    let previous = lib.maps(for: version)
    lib.steady = i
    play(lib.work(i), whole: true, previous: previous)
  }
  func play(_ work: Work, whole: Bool = false, previous: [Int]? = nil) {
    guard work.valid else { return }
    let plan = lib
    run { [self] in
      guard version > 0 else {
        tell("请先升级灯盒固件")
        return
      }
      // Persist only when all other records still match the device. Never
      // overwrite mappings made from a different phone or pending local edits.
      if whole, plan.six, version >= 5, let old = previous, let next = plan.maps(for: version), old != next,
        !(await packet([0])).isEmpty, enabled, digest == checksum(old), active <= 1
      {
        guard check(await packet([2] + next).first) else { return }
        guard !(await packet([0])).isEmpty, enabled, digest == checksum(next) else {
          tell("常驻设置没有通过读回核对。请在联动页重新检查。")
          return
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
      }
      guard await setPower(true) else { return }
      guard check(await packet([1] + work.bytes("000000", 0, whole ? 0 : nil)).first) else {
        return
      }
      try? await Task.sleep(nanoseconds: 380_000_000)
      guard !(await packet([0])).isEmpty, active == 1 else {
        tell("未确认灯效开始播放，请检查灯盒状态。")
        return
      }
      message = "已播放「\(work.name)」"
      if whole {
        tell(enabled && lib.six && !synced ? "已点亮。要更新车机的常驻效果，请到「联动」保存到灯盒。" : "已设为全车常驻并点亮。")
      } else {
        tell(message)
      }
    }
  }
  func sync(_ disable: Bool = false) {
    let plan = lib
    run { [self] in
      guard version > 0 && (disable || version >= 5 || !plan.policies.contains(where: { $0 > 0 }))
      else {
        tell("独立联动需要 RC5 固件。原有成对联动仍可在 RC4 使用。")
        return
      }
      guard disable || plan.maps(for: version) != nil else {
        tell("先补齐四个不同的触发色")
        return
      }
      let result = await packet(disable ? [3] : [2] + (plan.maps(for: version) ?? []))
      guard check(result.first) else { return }
      guard !(await packet([0])).isEmpty,
        disable ? !enabled : (enabled && digest == plan.maps(for: version).map(checksum))
      else {
        tell("未通过读回核对，请刷新灯盒。")
        return
      }
      if disable { tell("联动已关闭，手机保留设置。") }
      else { tell(lan.simulation ? "已保存到模拟灯盒。重启模拟服务后需重新同步。" : "已保存到灯盒，断电后仍保留联动设置。") }
    }
  }
  func classic(_ i: Int, _ level: Int) {
    run { [self] in
      if i > 0 { guard await setPower(true) else { return } }
      let rc: Int = await withCheckedContinuation { c in
        lan.send(i, i == 0 ? 0 : level) { code, _, _, _ in c.resume(returning: code) }
      }
      if rc == 4 {
        tell("当前没有局域网灯效")
        return
      }
      if check(rc) { tell(i == 0 ? "已退出局域网灯效" : "已发送经典灯效") }
    }
  }
}

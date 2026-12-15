import Foundation
import Darwin

private enum WireError: String, LocalizedError {
  case offline = "升级接口没有响应。请确认灯盒已安装 RC9 或更新版本，并连接同一 Wi-Fi。"
  case conflict = "启动记录不一致或暂时无法读取，已停止升级。请勿重复安装。"
  case busy = "灯盒正在试运行或升级，请稍后重新查询。"
  case changed = "灯盒或固件已变化，请重新查询版本并选择升级包。"
  case write = "灯盒未通过写入或读回校验。请保持供电，重新查询版本。"
  case commit = "固件已写入并校验通过，灯盒未能提交启动记录。请先查询版本，暂勿重复安装。"
  case unconfirmed = "尚未确认新版本。请保持供电，等灯盒重新联网后再查询版本，暂勿重复安装。"
  case reverted = "新版本未通过自检，灯盒已回退。请保留升级记录，暂勿重复安装。"
  case identity = "新版本已响应，暂未核对到这台灯盒的编号。请保持供电并刷新版本。"
  case testing = "新版本已启动，自检结果尚未确认。请保持供电，稍后刷新版本。"
  case previous = "灯盒仍在运行原版本。请先核对启动记录，暂勿重复安装。"
  var errorDescription: String? { rawValue }
}

struct GlowStatus: Equatable {
  let version, state, next, slot: UInt32
  let hash: Data
  var available: Bool { (state == 0 || state == 4) && next == 0 }
  init(_ data: Data) throws {
    func word(_ n: Int) -> UInt32 {
      data[n..<n+4].reversed().reduce(0) { ($0 << 8) | UInt32($1) }
    }
    guard data.count == 64 else { throw WireError.offline }
    version = word(16); state = word(20); next = word(24); slot = word(28)
    hash = data.subdata(in: 32..<64)
    let isHistory = word(4) == 6
    guard version >= 9, state <= 5, slot < 2, isHistory || next <= 1408 else { throw WireError.offline }
  }
  func matches(_ other: Self) -> Bool {
    version == other.version && slot == other.slot && hash == other.hash
  }
  func checkCommit(from old: Self) throws {
    guard matches(old) else { throw WireError.changed }
    guard state == 3, next == 1408 else { throw WireError.commit }
  }
  func confirms(_ upgrade: GlowUpgrade) -> Bool {
    version == upgrade.version && slot == 1 - upgrade.from.slot &&
      state == 0 && next == 0 && hash == upgrade.bytes.subdata(in: 96..<128)
  }
}
struct FirmwareDocument: Identifiable {
  let id = UUID()
  let name: String
  let data: Data
  init(_ url: URL) throws {
    name = url.lastPathComponent
    data = try GlowLabPackage.readData(url)
    guard data.count == GlowLabPackage.bytes else { throw GlowLabPackage.Problem.format }
  }
  static func packages(in directory: URL) -> [URL] {
    let files = (try? FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
      options: [.skipsHiddenFiles])) ?? []
    return files.filter { url in
      guard ["glow", "bin"].contains(url.pathExtension.lowercased()),
        let meta = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      else { return false }
      return meta.isRegularFile == true && meta.isSymbolicLink != true
    }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
  }
}

struct GlowUpgrade {
  let from: GlowStatus
  private let image: GlowLabPackage
  var version: UInt32 { image.version }
  fileprivate var bytes: Data { image.blob }
  init(_ url: URL, for current: GlowStatus) throws {
    try self.init(document: FirmwareDocument(url), for: current, source: url)
  }
  init(document: FirmwareDocument, for current: GlowStatus, source: URL? = nil) throws {
    guard current.available else { throw WireError.busy }
    #if os(macOS) && GLOW_MODEL
    guard let url = source else { throw GlowLabPackage.Problem.read }
    let key = try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent("point"))
    #else
    let key = Data(base64Encoded: "BJbqVKdU8PchDjrN14BanT9h1BfCLotlC/sywRxl8RDN8bdsvv15GRfSclgrzyCx8F6Rpg4SR64jtqNiUnpsyp8=")!
    #endif
    from = current
    image = try GlowLabPackage(document.data, magic: "GLOWOTA1", base: current.hash, current: current.version, keyPoint: key)
    try image.verify { _ in }
  }
}

// Stored locally for this single, identity-pinned lamp. Never save package data.
struct InstallReceipt: Codable {
  let source, target, slot: UInt32
  let digest: Data
  var result: String
  var pending: Bool
  var stages: [String]?
  mutating func record(_ text: String) {
    stages = Array(((stages ?? []) + [text]).suffix(10))
  }
  static let key = "Glow.OTA.last.v1"
  init(_ upgrade: GlowUpgrade) {
    source = upgrade.from.version
    target = upgrade.version
    slot = 1 - upgrade.from.slot
    digest = upgrade.bytes.subdata(in: 96..<128)
    result = "尚未确认，请查询版本"
    pending = true
  }
  mutating func reconcile(_ status: GlowStatus) {
    if pending && status.version == target && status.slot == slot && status.hash == digest &&
       status.state == 0 && status.next == 0 {
      result = "已确认正常启动"
      pending = false
    }
  }
  static func load(_ store: UserDefaults = .standard) -> Self? {
    guard let data = store.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(Self.self, from: data)
  }
  func save(_ store: UserDefaults = .standard) {
    if let data = try? JSONEncoder().encode(self) { store.set(data, forKey: Self.key) }
  }
}

struct BootReport {
  let reverted: UInt32?
  let text: String
  let blocked: Bool
  init(_ reply: GlowStatus, current: GlowStatus) throws {
    guard reply.matches(current) else { throw WireError.changed }
    blocked = !(reply.state == 1 && reply.next == current.version ||
                reply.state == 3 && reply.next > current.version)
    reverted = !blocked && reply.state == 3 ? reply.next : nil
    switch reply.state {
    case 1 where !blocked: text = "RC\(reply.next) 已确认"
    case 2: text = "首次自检中"
    case 3 where !blocked: text = "RC\(reply.next) 未通过确认，已回退"
    case 4: text = "存在较新的启动记录，暂停安装"
    default: text = "启动记录待核对，请稍后刷新"
    }
  }
}

final class GlowUpdater {
  private let fd: Int32
  private let id = UInt32.random(in: 1...UInt32.max)
  init(_ ip: String) throws {
    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = UInt16(48633).bigEndian
    guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { throw WireError.offline }
    let host = addr.sin_addr.s_addr.bigEndian
    #if os(macOS) && GLOW_MODEL
    guard host == 0x7f000001 else { throw WireError.offline }
    #else
    guard host >> 24 == 10 || host >> 20 == 0xac1 || host >> 16 == 0xc0a8 else { throw WireError.offline }
    #endif
    let sock = socket(AF_INET, SOCK_DGRAM, 0)
    guard sock >= 0 else { throw WireError.offline }
    var timeout = timeval(tv_sec: 0, tv_usec: 550000)
    var bound = true
    #if os(iOS) && !targetEnvironment(simulator)
    var iface = if_nametoindex("en0")
    bound = iface != 0 && setsockopt(sock, IPPROTO_IP, IP_BOUND_IF, &iface, 4) == 0
    #endif
    let ok = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    guard bound, ok == 0, setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
      setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0
    else { close(sock); throw WireError.offline }
    fd = sock
  }
  deinit { close(fd) }
  private func request(_ op: UInt32, _ index: Int = 0, _ body: Data = Data(), tries: Int = 7) throws -> GlowStatus {
    // Delayed pre-boot query replies must not match a new poll. Writes share a session.
    let nonce = (op == 1 || op == 6) ? UInt32.random(in: 1...UInt32.max) : id
    var packet = [0x394f4c47,op,nonce,UInt32(index)].map { $0.littleEndian }.withUnsafeBytes { Data($0) }
    packet.append(body)
    var reply = Data(count: 65)
    for _ in 0..<tries {
      if op != 5 { try Task.checkCancellation() }
      let n = packet.withUnsafeBytes { Darwin.send(fd, $0.baseAddress, $0.count, 0) }
      guard n == packet.count else { continue }
      for _ in 0..<8 {
        let count = reply.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
        if count < 0 { break }
        if count == 64 && reply.prefix(16) == packet.prefix(16) {
          return try GlowStatus(Data(reply.prefix(64)))
        }
      }
    }
    throw WireError.offline
  }
  func query() throws -> GlowStatus { try request(1, tries: 4) }
  func report(_ current: GlowStatus) throws -> BootReport? {
    guard current.version >= 11 else { return nil }
    return try BootReport(request(6, tries: 3), current: current)
  }
  @discardableResult func transfer(_ file: GlowUpgrade, progress: (Int) -> Void) throws -> Bool {
    let old = try query()
    guard old.matches(file.from) else { throw WireError.changed }
    guard old.available else { throw WireError.busy }
    if try report(old)?.blocked == true { throw WireError.conflict }
    let bytes = file.bytes
    do {
      let initial = try request(2,0,bytes.prefix(192),tries: 15)
      if old.version >= 11 && initial.state == 4 { throw WireError.conflict }
      guard old.matches(initial), initial.state == 1, initial.next == 0 else { throw WireError.busy }
      for i in 0..<1408 {
        let start = 192+i*1032
        let ack = try request(3,i,bytes.subdata(in:start..<start+1032),tries: i == 1407 ? 32 : 7)
        guard old.matches(ack), ack.next == UInt32(i+1), ack.state == (i == 1407 ? 2 : 1) else { throw WireError.write }
        if i%16 == 15 { progress(i+1) }
      }
      try Task.checkCancellation()
    } catch {
      _ = try? request(5,tries: 1)
      throw error
    }
    // A lost final ACK is ambiguous. Resolve using the running slot and hash.
    let ack = try? request(4,1408,tries: 2)
    try ack?.checkCommit(from: old)
    progress(1409)
    return ack != nil
  }

  // Discovery runs beside the original unicast poll. A scan never holds up
  // status reads, and an address discovered by the finder is verified again.
  typealias BeginSearch = (@escaping (String?) -> Void) -> () -> Void
  @MainActor static func verifyBoot(_ original: String, _ upgrade: GlowUpgrade,
    read: (String) async -> GlowStatus?, identify: (String) async -> Bool,
    search: BeginSearch, history: (String,GlowStatus) async -> BootReport?,
    update: @MainActor (String) -> Void,
    uptime: () -> Double = { ProcessInfo.processInfo.systemUptime },
    pause: () async throws -> Void = { try await Task.sleep(nanoseconds: 2_000_000_000) }
  ) async throws -> (GlowStatus,String) {
    let deadline = uptime() + 150
    var ip = original, misses = 0, searches = 0
    var last: GlowStatus?, candidate: String?, searching = false
    var cancel: (() -> Void)?
    defer { cancel?() }
    var trialSeen = false, targetSeen = false
    repeat {
      try await pause()
      try Task.checkCancellation()
      if let found = candidate { ip = found; candidate = nil }
      last = await read(ip)
      if let now = last {
        if now.confirms(upgrade) {
          targetSeen = true
          update("RC\(now.version) 已响应，正在核对灯盒编号")
          if await identify(ip) { return (now,ip) }
        } else if now.matches(upgrade.from) {
          if now.state == 4 { throw WireError.commit }
          if now.available, let boot = await history(ip,now), boot.reverted == upgrade.version,
             await identify(ip) { throw WireError.reverted }
          misses = 0
          update("仍收到 RC\(now.version) 的回复，等待切换")
          continue
        } else if now.version == upgrade.version && now.state == 5 &&
                    now.hash == upgrade.bytes.subdata(in: 96..<128) && now.slot != upgrade.from.slot {
          misses = 0
          trialSeen = true
          update("RC\(now.version) 已启动，正在自检")
          continue
        }
      } else {
        update(searching ? "正在重新查找灯盒，同时查询原地址" : "暂未收到版本回复，正在重连")
      }
      misses += 1
      if misses >= 4 && !searching && searches < 2 && deadline - uptime() > 8 {
        searches += 1
        searching = true
        cancel?()
        cancel = search { found in candidate = found; searching = false }
        misses = 0
      }
    } while uptime() < deadline
    if let last, last.matches(upgrade.from), last.available { throw WireError.previous }
    if targetSeen { throw WireError.identity }
    if trialSeen { throw WireError.testing }
    throw WireError.unconfirmed
  }
  #if os(macOS)
  func install(_ file: GlowUpgrade, progress: (Int) -> Void) throws -> GlowStatus {
    try transfer(file, progress: progress)
    let old = file.from
    let clock = ProcessInfo.processInfo
    let deadline = clock.systemUptime + 150
    var last: GlowStatus?
    repeat {
      Thread.sleep(forTimeInterval: 2)
      try Task.checkCancellation()
      last = try? request(1,tries: 2)
      if let now = last {
        if now.confirms(file) { return now }
        if now.matches(old) && now.state == 4 { throw WireError.commit }
      }
    } while clock.systemUptime < deadline
    if let last, last.matches(old), last.available { throw WireError.previous }
    throw WireError.unconfirmed
  }
  #endif
}

#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

struct WirelessSection: View {
  let address: String
  @Binding var installing: Bool
  @EnvironmentObject var box: Controller
  @Environment(\.scenePhase) private var phase
  @State private var localFiles: [URL] = []
  @State private var pinned = ""
  @State private var status: GlowStatus?
  @State private var file: GlowUpgrade?
  @State private var receipt = InstallReceipt.load()
  @State private var report: BootReport?
  @State private var phaseText = ""
  @State private var selectedName = ""
  @State private var reading = false
  @Binding var picker: Bool
  @Binding var pickedURL: URL?
  @State private var confirm = false
  @State private var sent = 0
  @State private var message = ""
  @State private var error = ""
  var body: some View {
    Section {
      if installing {
        if sent > 1408 {
          ProgressView(phaseText.isEmpty ? "正在核对启动状态" : phaseText)
          Text("请保持供电，等待自动确认。").font(.footnote).foregroundStyle(.secondary)
        } else if sent == 1408 {
          ProgressView("写入校验通过，正在提交启动记录…")
        } else {
          ProgressView(value: Double(sent), total: 1408) {
            Text("正在传输和写入 · \(sent * 100 / 1408)%")
          }
        }
      } else if reading {
        ProgressView("正在检查…")
      } else if address.isEmpty {
        Text("请先在「我的」连接灯盒。").foregroundStyle(.secondary)
      } else {
        LabeledContent("灯盒地址", value: address)
        if let status, pinned == address {
          LabeledContent("当前版本", value: "RC\(status.version)")
          if let report { LabeledContent("启动记录", value: report.text) }
          if status.state == 4 {
            Text("上次升级未完成。如果已传完，请先核对启动记录，暂勿重复安装。").foregroundStyle(.orange)
          }
          if report?.blocked == true && status.available {
            Text("请检查启动记录后再升级。").foregroundStyle(.orange)
          } else if status.available {
            if let file {
              LabeledContent("升级至", value: "RC\(file.version)")
              Label(selectedName, systemImage: "checkmark.seal.fill")
                .font(.subheadline).foregroundStyle(.green)
              Button("安装 RC\(file.version)") { confirm = true }
                .font(.headline)
            }
            Button { picker = true } label: {
              Label(file == nil ? "选择 .glow 文件" : "重新选择文件", systemImage: "folder")
            }.accessibilityIdentifier("firmware.pick")
            if !localFiles.isEmpty {
              Text("我的 iPhone › 底盘灯").font(.caption).foregroundStyle(.secondary)
              ForEach(localFiles, id: \.self) { url in
                Button { load(url) } label: {
                  Label(url.lastPathComponent, systemImage: "doc")
                }
              }
            }
          } else {
            Text(status.state == 5 ? "首次启动自检中，请稍后刷新。" : "升级进行中，请稍后刷新。")
          }
        }
        Button(status == nil || pinned != address ? "查询版本" : "刷新版本") { query() }
      }
      if !installing, let receipt {
        LabeledContent("最近升级", value: "RC\(receipt.source) → RC\(receipt.target)")
        if let stages = receipt.stages, !stages.isEmpty {
          DisclosureGroup("查看升级过程") {
            Text(stages.joined(separator: "\n")).font(.footnote).monospacedDigit().textSelection(.enabled)
          }
        }
        if message.isEmpty && error.isEmpty {
          Text(receipt.result).font(.footnote).foregroundStyle(.secondary)
        }
      }
      if let pending = box.incoming, !installing {
        Label("待校验 · " + pending.name, systemImage: "doc").font(.subheadline)
        Button("取消导入") { box.incoming = nil }
      }
      if !message.isEmpty { Label(message, systemImage: "checkmark.seal").foregroundStyle(.green) }
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
    } header: {
      Text("Wi-Fi 升级 · RC9 起")
    } footer: {
      Text("也可把 .glow 文件存到「我的 iPhone → 底盘灯」，然后在这里点文件名。仅在车外升级，保持供电、同一 Wi-Fi 和 App 前台运行。")
    }
    .onChange(of: pickedURL) { url in
      guard let url else { return }
      pickedURL = nil
      load(url)
    }
    .onAppear { refreshList(); resumeCheck() }
    .onChange(of: phase) { if $0 == .active { refreshList() } }
    .onChange(of: box.incoming?.id) { _ in consumeIncoming() }
    .onChange(of: address) { _ in resumeCheck() }
    .alert("安装 RC\(file?.version ?? 0)？", isPresented: $confirm) {
      Button("取消", role: .cancel) {}
      Button("开始升级") { install() }
    } message: {
      Text("将写入 \(pinned) 的备用分区并覆盖其中的旧版本。当前 RC\(status?.version ?? 0) 将作为回退版本。请确认灯盒已离车，升级期间不要断电或退出 App。")
    }
  }
  @MainActor private func refreshList() {
    guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
    localFiles = FirmwareDocument.packages(in: dir)
  }
  @MainActor private func resumeCheck() {
    guard !installing, !reading else { return }
    if receipt?.pending == true && box.incoming == nil && !address.isEmpty { query() }
    else { consumeIncoming() }
  }
  @MainActor private func consumeIncoming() {
    guard box.incoming != nil, !reading, !installing, !address.isEmpty else { return }
    confirm = false
    query()
  }
  @MainActor private func query() {
    let ip = address
    guard !ip.isEmpty, !reading, !installing else { return }
    refreshList()
    pinned = ip; report = nil; reading = true; status = nil; file = nil; message = ""; error = ""
    Task {
      defer { reading = false }
      do {
        let current = try await Task.detached { try GlowUpdater(ip).query() }.value
        guard address == ip else { throw WireError.changed }
        let boot = try await Task.detached { try GlowUpdater(ip).report(current) }.value
        guard address == ip else { throw WireError.changed }
        status = current
        report = boot
        if boot?.blocked != true { receipt?.reconcile(current) }
        receipt?.save()
        if current.available, boot?.blocked != true, let document = box.incoming {
          box.incoming = nil
          try await verify(document, for: current)
        }
      } catch { self.error = error.localizedDescription }
    }
  }
  @MainActor private func load(_ url: URL) {
    guard let current = status, current.available, pinned == address, !installing, !reading
    else { error = WireError.changed.rawValue; return }
    file = nil; reading = true; error = ""; message = ""; box.incoming = nil
    Task {
      defer { reading = false }
      do {
        let document = try await Task.detached { try FirmwareDocument(url) }.value
        try await verify(document, for: current)
      } catch { self.error = error.localizedDescription }
    }
  }
  @MainActor private func verify(_ document: FirmwareDocument, for current: GlowStatus) async throws {
    let checked = try await Task.detached { try GlowUpgrade(document: document, for: current) }.value
    guard pinned == address, current == status else { throw WireError.changed }
    selectedName = document.name
    file = checked
  }
  @MainActor private func install() {
    guard let upgrade = file, !installing, !reading else { return }
    let ip = pinned
    guard ip == address && !ip.isEmpty && !Bench.identifierHash.isEmpty else { error = WireError.changed.rawValue; return }
    installing = true; sent = 0; message = ""; error = ""; phaseText = ""; report = nil
    receipt = InstallReceipt(upgrade)
    receipt?.save()
    let wasDisabled = UIApplication.shared.isIdleTimerDisabled
    UIApplication.shared.isIdleTimerDisabled = true
    Task {
      defer {
        UIApplication.shared.isIdleTimerDisabled = wasDisabled
        file = nil; installing = false
      }
      do {
        guard await locate(ip, limit: 6) == ip, address == ip else { throw WireError.changed }
        let acknowledged = try await Task.detached(priority: .userInitiated) {
          try GlowUpdater(ip).transfer(upgrade) { n in
            Task { @MainActor in sent = max(sent,n) }
          }
        }.value
        let start = ProcessInfo.processInfo.systemUptime
        @MainActor func stage(_ note: String) {
          guard phaseText != note else { return }
          phaseText = note
          receipt?.record("+\(Int(ProcessInfo.processInfo.systemUptime - start)) 秒  " + note)
          receipt?.save()
        }
        stage(acknowledged ? "已收到提交确认，等待重启" : "未收到提交确认，正在查询灯盒")
        let (result, location) = try await GlowUpdater.verifyBoot(ip, upgrade,
          read: { candidate in try? await Task.detached { try GlowUpdater(candidate).query() }.value },
          identify: { await locate($0, limit: 6) == $0 },
          search: { found in
            let finder = LampFinder()
            finder.start("search") { kind, value, _, _ in
              if kind != "progress" { found(kind == "found" ? value : nil) }
            }
            return { finder.cancel() }
          },
          history: { ip, old in try? await Task.detached { try GlowUpdater(ip).report(old) }.value },
          update: stage)
        let currentReport = try await Task.detached { try GlowUpdater(location).report(result) }.value
        guard currentReport?.blocked != true else { throw WireError.conflict }
        stage("已核对 RC\(result.version) 和启动记录")
        report = currentReport
        pinned = location
        status = result
        receipt?.reconcile(result)
        receipt?.save()
        message = "已确认 RC\(result.version) 正常启动"
        if location != box.address { box.busy = true; box.connect(location) }
      } catch {
        status = nil; self.error = error.localizedDescription
        receipt?.result = error.localizedDescription
        receipt?.save()
      }
    }
  }

  // Only read after commit. The existing finder checks the paired lamp ID
  // and the control protocol before returning a new Wi-Fi address.
  @MainActor private func locate(_ mode: String, limit: Double) async -> String? {
    let finder = LampFinder()
    return await withCheckedContinuation { continuation in
      var finished = false
      func finish(_ ip: String?) {
        guard !finished else { return }
        finished = true
        finder.cancel()
        continuation.resume(returning: ip)
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + limit) { finish(nil) }
      finder.start(mode) { kind, value, _, _ in
        if kind != "progress" { finish(kind == "found" ? value : nil) }
      }
    }
  }
}
#endif

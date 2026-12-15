import CryptoKit
import Foundation

// The demo and live envelopes have different magic, source and signing roots.
// Only the live initializer binds the verified image to a device status.
struct GlowLabPackage {
  static let bytes = 192 + 352 * 4128
  private static let point = Data(
    base64Encoded:
      "BIFCmlN8pMyyE1uTV6pNKvdkM625ELuSGSOC1a1zs3AkAOXXQRkVmqdFWn79256OWhyH1mwo6U0MBhlb9xSDOpo=")!
  private static let source = Data(base64Encoded: "afzcvfvMkLyBpVhsQILUwCx8sG0PaCXMaIygwgBq/P8=")!
  let blob: Data
  let version: UInt32
  enum Problem: String, LocalizedError {
    case live = "这是正式升级包，请在上方「Wi-Fi 升级」中查询版本后选择。"
    case demo = "这是演练包。请选择正式升级包，或在下方进行本机演练。"
    case format = "请选择格式正确的 Glow 升级包（.glow）。"
    case incompatible = "升级包与灯盒型号或当前固件不匹配。"
    case invalid = "签名验证失败，请重新获取原始升级包。"
    case damaged = "升级包内容损坏，请重新选择文件。"
    case read = "无法读取文件，请先下载到本机。"
    var errorDescription: String? { rawValue }
  }
  init(_ data: Data) throws {
    try self.init(data, magic: "GLOWLAB1", base: Self.source, current: 9, keyPoint: Self.point)
  }
  init(_ data: Data, magic: String, base: Data, current: UInt32, keyPoint: Data) throws {
    if data.count == Self.bytes {
      if magic == "GLOWLAB1", data.starts(with: "GLOWOTA1".utf8) { throw Problem.live }
      if magic == "GLOWOTA1", data.starts(with: "GLOWLAB1".utf8) { throw Problem.demo }
    }
    guard data.count == Self.bytes, data.prefix(8) == Data(magic.utf8) else {
      throw Problem.format
    }
    let header = Array(data.prefix(192))
    func word(_ n: Int) -> UInt32 {
      header[n..<n + 4].reversed().reduce(0) { ($0 << 8) | UInt32($1) }
    }
    guard word(16) == 0x160000, word(20) == 4096 else { throw Problem.format }
    guard word(8) == current, word(12) > current, Data(header[24..<32]) == Data("cars1\0\0\0".utf8),
      Data(header[32..<64]) == base
    else { throw Problem.incompatible }
    let key = try P256.Signing.PublicKey(x963Representation: keyPoint)
    guard let sig = try? P256.Signing.ECDSASignature(rawRepresentation: Data(header[128..<192])),
      key.isValidSignature(sig, for: Data(header[0..<128]))
    else { throw Problem.invalid }
    blob = Data(data)
    version = word(12)
  }
  static func read(_ url: URL) throws -> Self {
    try Self(readData(url))
  }
  static func readData(_ url: URL) throws -> Data {
    guard url.isFileURL else { throw Problem.read }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard (try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])).map({
      $0.isRegularFile == true && $0.isSymbolicLink != true
    }) == true else { throw Problem.read }
    guard let f = try? FileHandle(forReadingFrom: url) else { throw Problem.read }
    defer { try? f.close() }
    var bytes = Data()
    while bytes.count <= Self.bytes {
      guard let chunk = try f.read(upToCount: Self.bytes + 1 - bytes.count), !chunk.isEmpty else { break }
      bytes.append(chunk)
    }
    guard !bytes.isEmpty else { throw Problem.read }
    return bytes
  }
  func verify(progress: (Int) -> Void) throws {
    var next = blob[64..<96]
    var digest = SHA256()
    for i in 0..<352 {
      try Task.checkCancellation()
      let start = 192 + i * 4128
      let part = blob[start..<start + 4128]
      guard SHA256.hash(data: part).elementsEqual(next) else { throw Problem.damaged }
      next = part.suffix(32)
      digest.update(data: part.prefix(4096))
      if i % 16 == 15 { progress(i + 1) }
    }
    guard next.allSatisfy({ $0 == 0 }), digest.finalize().elementsEqual(blob[96..<128]) else {
      throw Problem.damaged
    }
  }
}

#if os(macOS) || targetEnvironment(simulator)
  import Darwin

  extension GlowLabPackage {
    // Simulator and macOS tests only. No destination address from user input.
    func testLoopback(_ port: UInt16, progress: (Int) -> Void) throws {
      let fd = socket(AF_INET, SOCK_STREAM, 0)
      guard fd >= 0 else { throw Problem.read }
      defer { close(fd) }
      var addr = sockaddr_in()
      addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
      addr.sin_family = sa_family_t(AF_INET)
      addr.sin_port = port.bigEndian
      addr.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
      var timeout = timeval(tv_sec: 4, tv_usec: 0)
      var yes: Int32 = 1
      guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, 4) == 0,
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
          == 0,
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
          == 0
      else { throw Problem.read }
      let connected = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
          Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
      }
      guard connected == 0 else { throw Problem.read }
      for n in 0...352 {
        try Task.checkCancellation()
        let start = n == 0 ? 0 : 192 + (n - 1) * 4128
        let bytes = n == 0 ? 192 : 4128
        try blob.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
          var offset = 0
          while offset < bytes {
            let written = send(fd, buf.baseAddress!.advanced(by: start + offset), bytes - offset, 0)
            guard written > 0 else { throw Problem.read }
            offset += written
          }
        }
        var reply: UInt32 = 0
        guard recv(fd, &reply, 4, MSG_WAITALL) == 4, reply.bigEndian == n else {
          throw Problem.damaged
        }
        progress(n)
      }
    }
  }
#endif

#if os(iOS)
  import SwiftUI
  import UniformTypeIdentifiers

  struct FirmwarePicker: UIViewControllerRepresentable {
    var finish: (URL?) -> Void
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
      let finish: (URL?) -> Void
      init(_ finish: @escaping (URL?) -> Void) { self.finish = finish }
      func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finish(urls.first)
      }
      func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
      // Ask Files for a local copy, including from providers without open-in-place support.
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
      picker.allowsMultipleSelection = false
      if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
        !FirmwareDocument.packages(in: dir).isEmpty { picker.directoryURL = dir }
      picker.delegate = context.coordinator
      return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
  }

  struct UpdatePage: View {
    @EnvironmentObject var box: Controller
    private var installing: Bool { box.upgrading }
    @State private var showFile = false
    @State private var livePicker = false
    @State private var pickedURL: URL?
    @State private var checked = 0
    @State private var result: UInt32?
    @State private var failure: String?
    @State private var running: Task<Void, Never>?
    var body: some View {
      Form {
        WirelessSection(address: box.online && !box.lan.simulation ? box.address : "", installing: $box.upgrading, picker: $livePicker, pickedURL: $pickedURL)
        Section {
          if running == nil && result == nil {
            VStack(alignment: .leading, spacing: 6) {
              Label("本机演练", systemImage: "iphone").font(.headline)
              Text("检查模拟升级包，无需连接灯盒。").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 4)
          }
          if running != nil {
            ProgressView(value: Double(checked), total: 352) {
              Text("正在校验 · \(checked) / 352")
            }
          } else if let result {
            VStack(alignment: .leading, spacing: 8) {
              Label("演练通过", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(
                .green)
              LabeledContent("模拟版本", value: "RC9 → RC\(result)")
              Text("签名和 352 个数据块校验通过。").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 6)
          } else if let failure {
            Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          }
          Button {
            start(Bundle.main.url(forResource: "Glow-RC9-lab", withExtension: "glow"))
          } label: {
            Label(result == nil ? "开始演练" : "重新演练", systemImage: "play.circle")
          }.disabled(running != nil)
          Button {
            showFile = true
          } label: {
            Label("从文件选择演练包", systemImage: "folder")
          }.disabled(running != nil)
        } footer: {
          Text("仅在手机上演练，不会更改灯盒固件。")
        }.disabled(installing)
      }.toolbar(installing ? .hidden : .visible, for: .tabBar).navigationBarBackButtonHidden(installing).navigationTitle("固件升级").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $livePicker) {
          FirmwarePicker { url in
            livePicker = false
            pickedURL = url
          }
        }
        .sheet(isPresented: $showFile) {
          FirmwarePicker { url in
            showFile = false
            if let url { start(url) }
          }
        }
        #if targetEnvironment(simulator)
          .onAppear {
            if ProcessInfo.processInfo.environment["GLOW_UPDATE"] == "1" {
              start(Bundle.main.url(forResource: "Glow-RC9-lab", withExtension: "glow"))
            }
          }
        #endif
        .onDisappear {
          running?.cancel()
          running = nil
        }
    }
    @MainActor private func start(_ url: URL?) {
      checked = 0
      result = nil
      failure = nil
      guard let url else {
        failure = GlowLabPackage.Problem.read.rawValue
        return
      }
      running = Task {
        defer { if !Task.isCancelled { running = nil } }
        let worker = Task.detached(priority: .userInitiated) {
          let file = try GlowLabPackage.read(url)
          try file.verify { n in
            Task { @MainActor in checked = n }
          }
          #if targetEnvironment(simulator)
            if let raw = ProcessInfo.processInfo.environment["GLOW_OTA_LOOP"],
              let port = UInt16(raw)
            {
              try file.testLoopback(port) { _ in }
            }
          #endif
          return file.version
        }
        do {
          let version = try await withTaskCancellationHandler(
            operation: { try await worker.value }, onCancel: { worker.cancel() })
          if !Task.isCancelled { result = version }
        } catch {
          if !Task.isCancelled { failure = error.localizedDescription }
        }
      }
    }
  }
#endif

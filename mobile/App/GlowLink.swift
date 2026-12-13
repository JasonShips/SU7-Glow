import Foundation
import Network

final class GlowLink {
  private var socket: NWConnection?
  private var timer: DispatchWorkItem?
  private(set) var target: String?
  func select(_ address: String?) {
    cancel()
    ready = false
    powerReady = false
    supportsStudio = false
    target = address
    last = .distantPast
  }
  private var ready = false
  private var powerReady = false
  private var last = Date.distantPast
  #if os(macOS) || targetEnvironment(simulator)
    let simulation = true
  #else
    let simulation = false
  #endif
  func cancel() {
    timer?.cancel()
    timer = nil
    socket?.stateUpdateHandler = nil
    socket?.cancel()
    socket = nil
  }
  static func decode(_ data: Data, request: [UInt8]) -> [UInt8]? {
    let b = Array(data)
    guard request.count == 8, b.count == 8, b[6...7] == request[6...7] else { return nil }
    if request[2] == 2 {
      guard b[0...2] == [71, 76, 130], b[3] <= 3, b[4] <= 1, b[5] == 0,
        request[3] <= 2, request[3] != 0 || b[3] == 0
      else { return nil }
      return b
    }
    guard request[2] == 1, b[0...2] == [71, 76, 129],
      b[6...7] == request[6...7], b[3] <= 4, b[4] <= 6, b[5] <= 100,
      (b[4] == 0) == (b[5] == 0)
    else { return nil }
    if request[3] == 0 {
      guard b[3] == 0 else { return nil }
    } else if b[3] == 0 || (b[3] == 1 && b[4...5] != request[4...5]) {
      return nil
    }
    return b
  }
  // -1 checks support, 0 relinquishes a LAN effect, 1...6 request an effect.
  func send(_ id: Int, _ level: Int, _ done: @escaping (Int, Int, Int, Bool) -> Void) {
    guard (-1...6).contains(id), id <= 0 ? level == 0 : (1...100).contains(level),
      socket == nil, id == -1 || ready
    else {
      done(5, 0, 0, simulation)
      return
    }
    guard Date().timeIntervalSince(last) > 0.25 else {
      done(3, 0, 0, simulation)
      return
    }
    last = Date()
    if id == -1 { ready = false }
    let nonce = UInt16.random(in: 0...65535)
    let q: [UInt8] = [
      71, 76, 1, id == -1 ? 0 : 1, UInt8(max(0, id)), UInt8(level), UInt8(nonce >> 8),
      UInt8(nonce & 255),
    ]
    exchange(q, done)
  }

  // 0 reads POWER, 1 explicitly requests off, 2 explicitly requests on.
  // Require a matching v2 read before allowing either state change.
  func power(_ op: Int, _ done: @escaping (Int, Int, Int, Bool) -> Void) {
    guard (0...2).contains(op), socket == nil, op == 0 || powerReady else {
      done(5, 0, 0, simulation)
      return
    }
    if op != 0 && Date().timeIntervalSince(last) < 0.25 {
      done(3, 0, 0, simulation)
      return
    }
    if op != 0 { last = Date() }
    powerReady = false
    let nonce = UInt16.random(in: 0...65535)
    exchange([71, 76, 2, UInt8(op), 0, 0, UInt8(nonce >> 8), UInt8(nonce & 255)], done)
  }

  private func exchange(_ q: [UInt8], _ done: @escaping (Int, Int, Int, Bool) -> Void) {
    request(q) { [weak self] data in
      guard let self = self else { return }
      guard let data = data, let b = Self.decode(data, request: q) else {
        if q[2] == 1 { self.ready = false } else { self.powerReady = false }
        done(-1, 0, 0, self.simulation)
        return
      }
      if q[2] == 1 {
        self.ready = true
      } else if q[3] == 0 {
        self.powerReady = true
        self.ready = true
      }
      done(Int(b[3]), Int(b[4]), Int(b[5]), self.simulation)
    }
  }

  private var supportsStudio = false
  // v4 accepts one complete program or four or six actions as a single datagram.
  func studio(_ payload: [Int], _ done: @escaping ([Int]) -> Void) {
    studio(payload, version: 4, done)
  }
  func studio(_ payload: [Int], version: Int, _ done: @escaping ([Int]) -> Void) {
    guard version == 4 || version == 5, let op = payload.first, (0...3).contains(op),
      payload.count == [1, 101, 401, 1][op] || (op == 2 && payload.count == 501),
      payload.allSatisfy({ (0...255).contains($0) }), socket == nil, ready,
      op == 0 || supportsStudio
    else {
      done([])
      return
    }
    let q: [UInt8] =
      [71, 76, UInt8(version), UInt8(op)] + (0..<4).map { _ in UInt8.random(in: 0...255) }
      + payload.dropFirst().map { UInt8($0) }
    request(q) { [weak self] data in
      guard let self = self else { return }
      let b = Array(data ?? Data())
      guard b.count == 17, b[0...2] == [71, 76, UInt8(version + 128)], b[4...7] == q[4...7],
        b[3] <= 4, (op == 0) == (b[3] == 0), b[8] <= 1, b[9] <= 6
      else {
        self.supportsStudio = false
        done([])
        return
      }
      self.supportsStudio = true
      done([Int(b[3])] + b[8...].map { Int($0) })
    }
  }

  private func request(_ q: [UInt8], _ done: @escaping (Data?) -> Void) {
    let opts = NWParameters.udp
    if !simulation { opts.requiredInterfaceType = .wifi }
    guard let host = simulation ? "127.0.0.1" : target else {
      done(nil)
      return
    }
    let c = NWConnection(host: .init(host), port: 48632, using: opts)
    socket = c
    let finish: (Data?) -> Void = { [weak self, weak c] data in
      guard let self = self, let c = c, self.socket === c else { return }
      self.cancel()
      done(data)
    }
    let expiry = DispatchWorkItem { finish(nil) }
    timer = expiry
    DispatchQueue.main.asyncAfter(
      deadline: .now() + (q[2] >= 4 && q[3] == 0 ? 1.5 : 4), execute: expiry)
    c.stateUpdateHandler = { [weak c] state in
      guard let c = c else { return }
      switch state {
      case .ready:
        c.stateUpdateHandler = nil
        c.send(content: Data(q), completion: .contentProcessed { if $0 != nil { finish(nil) } })
        c.receiveMessage { data, _, _, error in finish(error == nil ? data : nil) }
      case .failed: finish(nil)
      default: break
      }
    }
    c.start(queue: .main)
  }
}

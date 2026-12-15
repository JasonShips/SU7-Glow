import Foundation
import CryptoKit

// Use the synthetic lab payload and a one-run key. No device or signed
// production image is required. The test binary is restricted to loopback.
let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
let lab = try GlowLabPackage.read(fixture)
var verified = 0
try lab.verify { verified = $0 }
precondition(verified == 352 && lab.version == 10)
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: dir) }
let key = P256.Signing.PrivateKey()
try key.publicKey.x963Representation.write(to: dir.appendingPathComponent("point"))
var bytes = lab.blob
bytes.replaceSubrange(0..<8, with: "GLOWOTA1".utf8)
bytes[8] = 10
bytes[12] = 11
let signature = try key.signature(for: bytes.prefix(128))
bytes.replaceSubrange(128..<192, with: signature.rawRepresentation)
func sample(_ version: UInt8, _ slot: UInt8, _ digest: Data) throws -> GlowStatus {
  var d = Data(count: 64)
  d[4] = 1; d[16] = version; d[28] = slot
  d.replaceSubrange(32..<64, with: digest)
  return try GlowStatus(d)
}
let before = try sample(10,1,bytes.subdata(in: 32..<64))
let after = try sample(11,0,bytes.subdata(in: 96..<128))
let url = dir.appendingPathComponent("Test.glow")
try bytes.write(to: url)
let upgrade = try GlowUpgrade(url, for: before)
precondition(after.confirms(upgrade))
precondition(FirmwareDocument.packages(in: dir).map(\.lastPathComponent) == ["Test.glow"])
for at in [130, 200, bytes.count-1] {
  var corrupt = bytes
  corrupt[at] ^= 1
  try corrupt.write(to: url)
  do { _ = try GlowUpgrade(url,for:before); fatalError("accepted corruption") }
  catch GlowLabPackage.Problem.invalid, GlowLabPackage.Problem.damaged {}
}
try lab.blob.write(to: url)
do { _ = try GlowUpgrade(url,for:before); fatalError("accepted lab file") }
catch GlowLabPackage.Problem.demo {}
print("Lab sample, file selection, ephemeral signature, format separation and corruption checks OK")
func status(_ op: UInt8, _ state: UInt8, _ value: UInt8) throws -> GlowStatus {
  var d = Data(count: 64)
  d[4] = op; d[16] = 11; d[20] = state; d[24] = value
  d.replaceSubrange(32..<64, with: after.hash)
  return try GlowStatus(d)
}
let trial = try status(1,5,0)
let storeName = UUID().uuidString
let store = UserDefaults(suiteName: storeName)!
defer { store.removePersistentDomain(forName: storeName) }
InstallReceipt(upgrade).save(store)
var restored = InstallReceipt.load(store)!
restored.reconcile(before)
restored.reconcile(trial)
precondition(restored.pending)
var checks = 0, reads = 0
let (result, ip) = try await GlowUpdater.verifyBoot("old", upgrade, read: { ip in
  reads += 1
  precondition(reads <= 7)
  if reads <= 4 { precondition(ip == "old");return nil }
  precondition(ip == "new")
  return reads == 5 ? trial : after
}, identify: { ip in
  checks += 1
  precondition(ip == "new")
  return checks == 3
}, search: { done in
  checks += 1
  done("new")
  return {}
}, history: { _,_ in nil }, update: { _ in }, pause: {})
precondition(ip == "new" && checks == 3 && reads == 7)
restored.reconcile(result)
restored.save(store)
precondition(InstallReceipt.load(store)?.pending == false)
for (state, version, blocked) in [(1,11,false),(2,11,true),(3,12,false),(4,12,true),(5,0,true),(1,12,true)] {
  let report = try BootReport(status(6,UInt8(state),UInt8(version)),current:after)
  precondition(report.blocked == blocked)
}
print("IP change, device check delay, trial, history and persistence OK")
var polls = 0, started = false, stopped = false
let (_, unchanged) = try await GlowUpdater.verifyBoot("fixed",upgrade,read: { ip in
  polls += 1
  precondition(ip=="fixed" && polls<=6)
  if polls <= 4 { return nil }
  precondition(started && !stopped)
  return polls == 5 ? trial : after
}, identify: { $0 == "fixed" }, search: { _ in
  started = true
  return { stopped = true }
}, history: { _,_ in nil }, update: { _ in }, pause: {})
precondition(unchanged=="fixed" && stopped && polls==6)
var clock=0.0
for (response,expected) in [(trial,"自检结果"),(after,"编号"),(before,"原版本")] {
  do {
    _ = try await GlowUpdater.verifyBoot("fixed",upgrade,read: { _ in response },
        identify: { _ in false }, search: { _ in return {} },
        history: { _,_ in nil }, update: { _ in }, uptime:{clock}, pause:{clock+=45})
    fatalError("accepted unresolved reboot")
  } catch { precondition(error.localizedDescription.contains(expected)) }
}
var oldHistory = Data(count:64)
oldHistory[4]=6; oldHistory[16]=10; oldHistory[20]=3; oldHistory[24]=11; oldHistory[28]=1
oldHistory.replaceSubrange(32..<64,with:before.hash)
let rolled = try BootReport(GlowStatus(oldHistory),current:before)
do {
  _ = try await GlowUpdater.verifyBoot("fixed",upgrade,read:{_ in before},
      identify:{_ in true},search:{_ in return {}},history:{_,_ in rolled},
      update:{_ in},uptime:{clock},pause:{clock+=45})
  fatalError("accepted fallback")
} catch {precondition(error.localizedDescription.contains("回退"))}
restored.record("已收到提交确认")
restored.save(store)
precondition(InstallReceipt.load(store)?.stages == ["已收到提交确认"])
print("Overlapping discovery and original-IP poll, cancellation, timeout, identity, rollback and stage log OK")

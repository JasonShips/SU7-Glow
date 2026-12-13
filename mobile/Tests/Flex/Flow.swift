import Foundation
@main struct FlowTest{
 @MainActor static func main() async {
  // A synthetic hello checks byte order and fails closed on an empty pin.
  let hello = Data([0x21,0x31,0,32,0,0,0,0,0x01,0x23,0xab,0xcd] + [UInt8](repeating:0,count:20))
  let hash = Bench.hash(for:"0123ABCD")!
  precondition(Reply.matches(hello, expected:hash))
  precondition(!Reply.matches(hello, expected:""))
  precondition(!Reply.matches(hello, expected:Bench.hash(for:"CDAB2301")!))
  for bad in ["", "00000000", "ffffffff", "1234", "0123456g", "123456789"] {
    precondition(Bench.hash(for:bad) == nil)
  }
  print("Local binding and byte order OK")
  let app=Controller()
  precondition(app.lan.simulation)
  app.lib=Library()
  app.lib.codes=["E6C332","FF66AA","00ABCD","FF6600"]
  func wait() async{
    for _ in 0..<200 {
      if !app.busy{return}
      try? await Task.sleep(nanoseconds:50_000_000)
    }
    fatalError("flow timeout")
  }
  app.busy=true
  app.connect("127.0.0.1")
  await wait()
  precondition(app.online && app.on && app.version==5 && !app.enabled)
  app.sync()
  await wait()
  precondition(app.synced)
  print("initial save and readback OK")
  try? await Task.sleep(nanoseconds:10_100_000_000)
  app.applyHome(6)
  await wait()
  precondition(app.synced && app.active==1 && app.lib.steady==6)
  app.lib.sides[0]=2
  app.applyHome(8)
  await wait()
  precondition(!app.synced && app.active==1)
  print("steady update and draft preservation OK")
  app.switchLamp(false)
  await wait()
  precondition(!app.on && app.active==0)
  app.applyHome(8)
  await wait()
  precondition(app.on && app.active==1)
  app.sync(true)
  await wait()
  precondition(!app.enabled && app.online)
  print("off, wake and disable OK")
 }
}

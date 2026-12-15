import Foundation

let old =
  #"{"items":[],"colors":[1,0,3,2],"codes":["E6C332","FF66AA","00ABCD","FF6600"],"fx":[1,22,8,23],"after":[0,2],"six":true,"steady":8}"#
var lib = Library.decode(old)
let oldBytes = lib.maps!
var taskLib = lib
precondition(taskLib.maps(for: 6)?[1] == 0x29)
taskLib.setTrigger(6, for: 1)
precondition(taskLib.missingTask == 1 && taskLib.maps(for: 6) == nil)
taskLib.taskValues[6] = "8900AA"
precondition(taskLib.maps(for: 6)?[1] == 0x89 && taskLib.maps(for: 5) == oldBytes)
taskLib.setTrigger(0, for: 1)
precondition(taskLib.triggers == [6,0,2,3])
precondition(taskLib == Library.decode(String(data: try! JSONEncoder().encode(taskLib), encoding: .utf8)))
print("RC7 and v6 mapping isolation, calibration and trigger swap OK")
precondition(
  oldBytes.count == 500 && oldBytes[300] == 33 && oldBytes[1] == 255 && oldBytes[101] == 230)
precondition(lib.policies == [0, 0, 0, 0])
lib.independent(0)
lib.independent(2)
lib.sides = [5, 2, 1, 5]
lib.fx[0] = -1
let maps = lib.maps!
precondition(maps[0] == 97 && maps[11] == 5 && maps[4] == 14 && maps[111] == 2 && maps[211] == 1)
precondition(lib == Library.decode(String(data: try! JSONEncoder().encode(lib), encoding: .utf8)))
var w = Work(amber)
w.steps = Array(repeating: amber, count: 4)
lib.items.append(w)
precondition(lib.work(25).bytes().count == 100 && lib.work(25).valid)
for clip in presets { precondition(Work(clip).valid) }
let link = GlowLink()
let actions = [[0], [1] + w.bytes(), [0], [2] + maps, [0], [3], [0]]
func step(_ i: Int) {
  if i == actions.count {
    link.power(0) { q, v, _, _ in
      precondition(q == 0 && v == 1)
      link.power(1) { a, _, _, _ in
        precondition(a == 1)
        link.power(0) { a, v, _, _ in
          precondition(a == 0 && v == 0)
          print(
            "RC5 Swift migration, roundtrip, preset encoding, UDP play, persistent save, digest, disable, off and readback OK"
          )
          exit(0)
        }
      }
    }
    return
  }
  link.studio(actions[i], version: 5) { reply in
    precondition(reply.count == 10 && reply[0] == (i % 2 == 0 ? 0 : 1))
    precondition(reply[1] == ((i == 3 || i == 4) ? 1 : 0))
    if i == 2 { precondition(reply[2] == 1) }
    if i == 4 {
      precondition(
        reply[6...].reversed().reduce(UInt32(0)) { $0 * 256 + UInt32($1) } == checksum(maps))
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { step(i + 1) }
  }
}
link.power(0) { code, _, _, _ in
  precondition(code == 0)
  link.power(2) { code, _, _, _ in
    precondition(code == 0)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { step(0) }
  }
}
dispatchMain()

import Foundation

let patterns = [
  "渐变环绕", "双层波纹", "流星拖尾", "光点追逐", "往返扫描", "分段行进", "柔光呼吸", "星点闪耀", "极光幕", "火焰起伏", "涟漪扩散", "渐次点亮",
  "中心收束", "光带交织", "双峰脉动", "棱镜折射",
]
let groups = ["全部", "流动", "追逐", "自然", "律动", "迎宾"]
let presets = [
  Clip(
    name: "极光帷幕", group: 1, m: 8, colors: ["#30ebda", "#468bff", "#b569ff", "#ff8acc"], speed: 38,
    n: 2, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "五色环绕", group: 1, m: 0, colors: ["#ff327e", "#ffd654", "#57ffbb", "#32aaff", "#9047ff"],
    speed: 46, n: 1, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "蓝色流水", group: 1, m: 1, colors: ["#102578", "#12c9ff", "#c3ffff"], speed: 58, n: 3,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "粉色渐变", group: 1, m: 0, colors: ["#ae3fff", "#ff67aa", "#ffd1a2"], speed: 22, n: 2,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "霓虹交织", group: 1, m: 13, colors: ["#f50c58", "#9d39ed", "#3ffff1"], speed: 48, n: 4,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "棱镜折光", group: 1, m: 15, colors: ["#7863ff", "#ae10fd", "#41bcff", "#ffffff"], speed: 39,
    n: 5, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "金色流星", group: 2, m: 2, colors: ["#fd9b28", "#ffe597", "#ffffe3"], speed: 72, n: 1,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "火焰追逐", group: 2, m: 3, colors: ["#ff354b", "#ff780e", "#ffd576", "#fff5dc"], speed: 69,
    n: 2, zone: 0, dir: 0, fade: 0, width: 36, light: 90, seconds: 5),
  Clip(
    name: "琥珀流水", group: 2, m: 5, colors: ["#fd9b28", "#ffe597", "#ffffe3"], speed: 62, n: 5,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "紫电扫描", group: 2, m: 4, colors: ["#7863ff", "#ae10fd", "#41bcff", "#ffffff"], speed: 57,
    n: 1, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "青芒列车", group: 2, m: 5, colors: ["#00a8ff", "#06e790", "#f4fe75"], speed: 46, n: 8,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "星轨飞梭", group: 2, m: 2, colors: ["#3655a6", "#bbe2ff", "#ffffff"], speed: 58, n: 3,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "冰雪流光", group: 3, m: 7, colors: ["#3655a6", "#bbe2ff", "#ffffff"], speed: 40, n: 5,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "海面磷光", group: 3, m: 7, colors: ["#14668f", "#4affc6", "#e6fffc"], speed: 24, n: 8,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "熔岩余烬", group: 3, m: 9, colors: ["#ff354b", "#ff780e", "#ffd576", "#fff5dc"], speed: 51,
    n: 5, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "雨后涟漪", group: 3, m: 10, colors: ["#102578", "#12c9ff", "#c3ffff"], speed: 34, n: 3,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "翡翠流云", group: 3, m: 8, colors: ["#14668f", "#4affc6", "#e6fffc"], speed: 24, n: 4,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "暮色呼吸", group: 4, m: 6, colors: ["#ae3fff", "#ff67aa", "#ffd1a2"], speed: 28, n: 1,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "双峰心跳", group: 4, m: 14, colors: ["#f50c58", "#9d39ed", "#3ffff1"], speed: 40, n: 2,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "深海声波", group: 4, m: 1, colors: ["#30ebda", "#468bff", "#b569ff", "#ff8acc"], speed: 61,
    n: 6, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "薄荷脉冲", group: 4, m: 10, colors: ["#00a8ff", "#06e790", "#f4fe75"], speed: 42, n: 2,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 5),
  Clip(
    name: "晨光迎宾", group: 5, m: 11, colors: ["#ff8455", "#ffd398", "#fffaf0"], speed: 48, n: 1,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 1.6),
  Clip(
    name: "琥珀收束", group: 5, m: 12, colors: ["#fd9b28", "#ffe597", "#ffffe3"], speed: 49, n: 1,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 1.6),
  Clip(
    name: "冰蓝收束", group: 5, m: 12, colors: ["#102578", "#12c9ff", "#c3ffff"], speed: 53, n: 2,
    zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 1.6),
  Clip(
    name: "繁星启幕", group: 5, m: 11, colors: ["#7863ff", "#ae10fd", "#41bcff", "#ffffff"], speed: 40,
    n: 4, zone: 0, dir: 0, fade: 0, width: 62, light: 90, seconds: 1.6),
]

let hues = ["极光幻黄", "沙粉流金", "清澈海蓝", "温暖香橙", "日出丹霞", "晶莹白雪", "冷杉丛林", "璀璨洋红"]
let swatches = ["ecac46", "f2adaf", "71c6cc", "dc885d", "c32b43", "fcf3f4", "95d594", "d84783"]
let reserved = ["000000", "FFFFFF", "29FCA1", "FA0000", "E62F94"]
let taskHues = ["极光幻黄", "冷杉丛林", "清澈海蓝", "温暖香橙", "璀璨洋红", "晶莹白雪", "迷幻紫雾", "静谧星蓝"]
let taskSwatches = ["ecac46", "95d594", "71c6cc", "dc885d", "d84783", "fcf3f4", "b49aec", "637fe2"]
let taskChoices = [2, 1, 6, 3, 7, 0]
let taskCodes = ["E6C332", "29FCA1", "0AFCED", "EBAF55", "E62F94", "FFFFFF", "", ""]
let taskReserved = ["000000", "FFFFFF", "FA0000", "E62F94"]
let legacy = ["左转开始", "左转结束", "右转开始", "右转结束"]
let amber = Clip(
  name: "琥珀双闪", group: 4, m: 14, colors: ["#FFAD28"], speed: 80, n: 1, zone: 0, dir: 0, fade: 0,
  width: 62, light: 90, seconds: 4.1)
func channels(_ hex: String) -> [Int] {
  let rgb = Int(hex.suffix(6), radix: 16) ?? 0
  return [(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255]
}
struct Clip: Codable, Equatable {
  var name: String, group: Int, m: Int, colors: [String], speed: Int, n: Int, zone: Int, dir: Int,
    fade: Int, width: Int, light: Int, seconds: Double
  var valid: Bool {
    (0...15).contains(m) && (1...5).contains(colors.count)
      && colors.allSatisfy { $0.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil }
      && (1...100).contains(speed) && (1...8).contains(n) && (0...4).contains(zone)
      && (0...3).contains(dir) && (0...2).contains(fade) && (5...100).contains(width)
      && (1...100).contains(light) && (0.5...15).contains(seconds)
  }
}
struct Work: Codable, Equatable {
  var name: String, steps: [Clip]
  init(_ s: Clip) {
    name = s.name
    steps = [s]
  }
  var valid: Bool {
    !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 20
      && (1...4).contains(steps.count) && steps.allSatisfy { $0.valid }
  }
  func bytes(_ rgb: String = "000000", _ policy: Int = 0, _ region: Int? = nil) -> [Int] {
    var b = [steps.count + 16 * policy] + channels(rgb)
    for s in steps {
      let row = [
        s.m, s.colors.count, s.n, s.speed, (s.width * 255 + 50) / 100, (s.light * 255 + 50) / 100,
        s.dir, (region ?? s.zone) + 16 * s.fade, Int((s.seconds * 10).rounded()),
      ]
      b += row + s.colors.flatMap(channels) + Array(repeating: 0, count: 15 - s.colors.count * 3)
    }
    return b + Array(repeating: 0, count: 100 - b.count)
  }
}
struct Exchange: Codable {
  var version = 1
  var work: Work
}
func checksum(_ bytes: [Int]) -> UInt32 {
  bytes.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
}
struct Library: Codable, Equatable {
  var items = [Work](), colors = [0, 1, 2, 3], fx = [8, -1, 8, 6], after = [0, 0],
    codes = ["", "", "", ""], six = true, swap = false, steady = 0
  var triggers = [0, 1, 2, 3], taskValues = taskCodes
  // 0 keeps a legacy start/end pair on its original slot.
  var policies = [6, 6, 6, 4], sides = [1, 5, 2, 5]
  static func decode(_ text: String?) -> Self {
    guard let text,
      let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
    else { return Self() }
    var x = Self()
    if let list = obj["items"],
      let data = try? JSONSerialization.data(withJSONObject: list, options: .fragmentsAllowed),
      let items = try? JSONDecoder().decode([Work].self, from: data), items.count <= 100,
      items.allSatisfy({ $0.valid })
    {
      x.items = items
    }
    x.six = obj["six"] as? Bool ?? false
    x.swap = obj["swap"] as? Bool ?? false
    if let a = obj["colors"] as? [Int], a.sorted() == [0, 1, 2, 3] { x.colors = a }
    if let a = obj["codes"] as? [String], a.count == 4 {
      x.codes = a.map { String($0.prefix(6)).uppercased() }
    }
    if let a = obj["triggers"] as? [Int], a.count == 4, Set(a).count == 4,
      a.allSatisfy({ taskChoices.contains($0) }) { x.triggers = a }
    if let a = (obj["taskValues"] ?? obj["codes"]) as? [String], a.count == taskCodes.count {
      for i in taskChoices { x.taskValues[i] = String(a[i].prefix(6)).uppercased() }
    } else {
      for i in [0, 2, 3] where !x.codes[i].isEmpty { x.taskValues[i] = x.codes[i] }
    }
    if let a = obj["after"] as? [Int], a.count == 2, a.allSatisfy({ (0...2).contains($0) }) {
      x.after = a
    }
    if let a = obj["fx"] as? [Int], a.count == 4, a.allSatisfy({ x.ids.contains($0) }) { x.fx = a }
    if let a = obj["steady"] as? Int, x.ids.contains(a) { x.steady = a }
    if let a = obj["policies"] as? [Int], let z = obj["sides"] as? [Int], a.count == 4,
      z.count == 4,
      a.allSatisfy({ [0, 4, 5, 6, 7, 8].contains($0) }), z.allSatisfy({ [1, 2, 5].contains($0) })
    {
      x.policies = a
      x.sides = z
    } else {
      x.policies = [0, 0, 0, 0]
      x.sides = [1, 1, 2, 2]
    }
    return x
  }
  var ids: [Int] { Array(0..<(25 + items.count)) + [-1] }
  func work(_ i: Int) -> Work {
    if i == -1 { return Work(amber) }
    if items.indices.contains(i - 25) { return items[i - 25] }
    return Work(presets[presets.indices.contains(i) ? i : 0])
  }
  mutating func setTrigger(_ hue: Int, for tile: Int) {
    guard taskChoices.contains(hue), triggers.indices.contains(tile) else { return }
    if let other = triggers.firstIndex(of: hue) { triggers.swapAt(other, tile) }
    else { triggers[tile] = hue }
  }
  func validCode(_ hex: String, for tile: Int) -> Bool {
    hex.range(of: "^[0-9A-F]{6}$", options: .regularExpression) != nil
      && !taskReserved.contains(hex)
      && !triggers.indices.contains { $0 != tile && taskValues[triggers[$0]] == hex }
  }
  var missingTask: Int? {
    triggers.indices.first { !validCode(taskValues[triggers[$0]], for: $0) }
  }
  var missing: Int? {
    codes.indices.first { i in
      codes[i].range(of: "^[0-9A-F]{6}$", options: .regularExpression) == nil
        || reserved.contains(codes[i]) || codes.prefix(i).contains(codes[i])
    }
  }
  var maps: [Int]? {
    maps(for: 5)
  }
  func maps(for version: Int) -> [Int]? {
    guard (version >= 6 ? missingTask : missing) == nil else { return nil }
    let selectedCodes = version >= 6 ? triggers.map { taskValues[$0] } : codes
    var result = [Int]()
    for i in 0..<4 {
      let paired = policies[i] == 0
      let flag = paired ? (i % 2 == 1 ? after[i / 2] : 0) : policies[i]
      result += work(fx[i]).bytes(selectedCodes[colors[i]], flag, paired ? nil : sides[i])
    }
    if six { result += work(steady).bytes(swap ? "FA0000" : "FFFFFF", 0, 0) }
    return result
  }
  mutating func independent(_ i: Int) {
    // Convert both members together, never leave an orphan legacy end command.
    if policies[i] == 0 {
      policies[i] = 6
      policies[i ^ 1] = 4
    }
  }
  mutating func remove(_ k: Int) {
    items.remove(at: k)
    fx = fx.map { $0 > k + 25 ? $0 - 1 : $0 }
    if steady > k + 25 { steady -= 1 }
  }
}

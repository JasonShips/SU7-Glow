import SwiftUI

@main struct GlowApp: App {
  @StateObject var box = Controller()
  @Environment(\.scenePhase) var phase
  var body: some Scene {
    WindowGroup {
      TabView(selection: $box.tab) {
        Stage { Dashboard() }.tabItem { Label("首页", systemImage: "car.fill") }.tag(0)
        Stage { Mapping() }.tabItem { Label("联动", systemImage: "link") }.tag(1)
        Studio().tabItem { Label("创作", systemImage: "slider.horizontal.3") }.tag(2)
        Device().tabItem { Label("我的", systemImage: "person.crop.circle") }.tag(3)
      }.environmentObject(box).preferredColorScheme(.dark)
        .alert(item: $box.notice) { n in
          Alert(title: Text(n.text), dismissButton: .default(Text("好")))
        }
        .onOpenURL { box.openFirmware($0) }
        .onAppear {
          #if targetEnvironment(simulator)
            if box.lan.simulation {
              if UserDefaults.standard.string(forKey: "studioLibrary") == nil {
                box.lib.codes = ["E6C332", "FF66AA", "00ABCD", "FF6600"]
              }
              if ProcessInfo.processInfo.environment["GLOW_WIDE"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                  (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
                    .requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) {
                      print($0)
                    }
                }
              }
              if ProcessInfo.processInfo.environment["GLOW_DUAL"] == "1" {
                box.lib.sides[0] = 5
                box.lib.fx[0] = -1
              }
              box.tab = Int(ProcessInfo.processInfo.environment["GLOW_SCREEN"] ?? "0") ?? 0
            }
          #endif
          box.find()
        }
        .onChange(of: phase) { p in
          if p == .active && !box.upgrading && !box.busy && !box.address.isEmpty { box.find() }
        }
    }
  }
}
extension Color {
  init(rgb: String) {
    let c = channels(rgb)
    self.init(red: Double(c[0]) / 255, green: Double(c[1]) / 255, blue: Double(c[2]) / 255)
  }
  var hex: String {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
    let v = [r, g, b].map { min(255, max(0, Int(($0 * 255).rounded()))) }
    return String(format: "#%02X%02X%02X", v[0], v[1], v[2])
  }
}
struct Primary: View {
  var title: String
  var action: () -> Void
  var body: some View {
    Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 32) }
      .controlSize(.large).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
  }
}
private struct ExpandedView: EnvironmentKey { static var defaultValue = false }
extension EnvironmentValues {
  var expandedView: Bool {
    get { self[ExpandedView.self] }
    set { self[ExpandedView.self] = newValue }
  }
}
private struct ShortView: EnvironmentKey { static var defaultValue = false }
extension EnvironmentValues {
  var shortView: Bool {
    get { self[ShortView.self] }
    set { self[ShortView.self] = newValue }
  }
}
struct Heading: View {
  @Environment(\.shortView) var short
  @EnvironmentObject var box: Controller
  let name: String
  var body: some View {
    HStack {
      let layout =
        short
        ? AnyLayout(HStackLayout(spacing: 16))
        : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      layout {
        Text(name).font(short ? .title2.bold() : .largeTitle.bold()).minimumScaleFactor(0.7)
          .lineLimit(1)
        Button {
          box.tab = 3
        } label: {
          HStack(spacing: 6) {
            Circle().fill(box.online ? Color.green : Color.secondary).frame(width: 7, height: 7)
            Text(box.status).font(.subheadline).foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.secondary)
          }
        }.buttonStyle(.plain)
      }
      Spacer()
      if name == "全车常驻" {
        Button {
          box.switchLamp(false)
        } label: {
          Label("关灯", systemImage: "power").font(.headline).fixedSize().padding(.vertical, 3)
        }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(.red)
          .disabled(box.busy)
      } else {
        Button {
          box.refresh()
        } label: {
          Image(systemName: "arrow.clockwise").frame(width: 30, height: 30)
        }.buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(box.busy).accessibilityLabel(
          "刷新灯盒")
      }
    }.padding(.top, short ? 2 : 10).padding(.horizontal, 20)
  }
}
struct Vehicle: View {
  let work: Work
  var side: Int = 0
  var top = false
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var paused = false
  @State private var base = Date()
  @State private var offset: TimeInterval = 0
  var body: some View {
    VStack(spacing: 4) {
      let record = work.bytes("000000", 0, side < 0 ? nil : side).map { UInt8($0) }
      TimelineView(.animation(minimumInterval: 1 / 24, paused: paused || reduced)) { time in
        let t = reduced ? 0 : paused ? offset : time.date.timeIntervalSince(base) + offset
        ZStack {
          Image(top ? "Overhead" : "Hero").resizable().scaledToFit()
          let rgb =
            reduced
            ? EffectCover.poster(record)
            : EffectCover.frame(
              record, UInt32(max(0, t * 1000).truncatingRemainder(dividingBy: 600000)))
          Canvas { ctx, size in
            let w = size.width
            let h = size.height
            ctx.blendMode = .plusLighter
            for layer in 0..<2 {
              var g = ctx
              if layer == 0 { g.addFilter(.blur(radius: w * (top ? 0.041 : 0.027))) }
              for i in 0..<63 {
                let j = i * 3
                let c = Color(
                  red: Double(rgb[j]) / 255, green: Double(rgb[j + 1]) / 255,
                  blue: Double(rgb[j + 2]) / 255)
                let left = i < 32
                let p = CGFloat(left ? i : 62 - i) / 31
                let x =
                  w * (top ? (left ? 0.148 : 0.852) : (left ? 0.12 + 0.405 * p : 0.529 + 0.357 * p))
                let y =
                  h * (top ? (0.135 + 0.72 * p) : (left ? 0.795 + 0.046 * p : 0.855 - 0.127 * p))
                let dx = w * (top ? (layer == 0 ? 0.08 : 0.017) : (layer == 0 ? 0.055 : 0.019))
                let dy = h * (top ? 0.021 : (layer == 0 ? 0.085 : 0.014))
                let rect = CGRect(x: x - dx / 2, y: y - dy / 2, width: dx, height: dy)
                g.fill(
                  Path(roundedRect: rect, cornerRadius: dx / 3),
                  with: .color(c.opacity(layer == 0 ? 0.68 : 1)))
              }
            }
          }
        }
      }.aspectRatio(top ? 2 / 3 : 2, contentMode: .fit).accessibilityHidden(true)
      HStack(spacing: 14) {
        VStack(spacing: 3) {
          Text(work.name).font(.title3.bold()).lineLimit(1)
          Text("手机预览").font(.caption).foregroundStyle(.secondary)
        }
        Button {
          if !paused { offset += Date().timeIntervalSince(base) }
          base = Date()
          paused.toggle()
        } label: {
          Image(systemName: paused ? "play.fill" : "pause.fill").frame(width: 30, height: 30)
        }.buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityLabel(
          paused ? "播放预览" : "暂停预览"
        )
        .disabled(reduced)
      }
    }.onChange(of: work) { _ in
      base = Date()
      offset = 0
    }
  }
}
// Landscape top view. The nose faces left, so the driver's side runs along the bottom.
struct EffectCover: View {
  let work: Work
  let side: Int
  var compact = false
  var paused = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  @State private var visible = false
  @State private var start = Date()

  var body: some View {
    let bytes = work.bytes("000000", 0, side < 0 ? nil : side).map(UInt8.init)
    let still = reduced || paused || phase != .active || !visible
    let poster = still ? Self.poster(bytes) : []
    GeometryReader { g in
      let w = min(g.size.width, g.size.height * 1.65)
      let h = w / 1.65
      ZStack {
        Image("Overhead").resizable().frame(width: w * 2 / 3, height: w)
          .rotationEffect(.degrees(-90)).frame(width: w, height: h)
          .opacity(compact ? 0.74 : 0.86).blendMode(.plusLighter)
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: still)) { clock in
          let elapsed = max(0, clock.date.timeIntervalSince(start))
          let rgb =
            still
            ? poster
            : Self.frame(bytes, UInt32((elapsed * 1000).truncatingRemainder(dividingBy: 600000)))
          Canvas { context, size in
            for left in [true, false] {
              let count = left ? 32 : 31
              let colors = (0..<count).map { i -> Color in
                let j = (left ? i : 62 - i) * 3
                return Color(
                  red: Double(rgb[j]) / 255, green: Double(rgb[j + 1]) / 255,
                  blue: Double(rgb[j + 2]) / 255)
              }
              let y = size.height * (left ? 0.892 : 0.108)
              let a = CGPoint(x: size.width * 0.105, y: y)
              let b = CGPoint(x: size.width * 0.895, y: y)
              var path = Path()
              path.move(to: a)
              path.addLine(to: b)
              let thickness = max(2.5, size.height * 0.045)
              let fill = GraphicsContext.Shading.linearGradient(
                Gradient(colors: colors), startPoint: a, endPoint: b)
              context.stroke(
                path, with: .color(.white.opacity(0.1)),
                style: StrokeStyle(lineWidth: thickness, lineCap: .round))
              var halo = context
              halo.addFilter(.blur(radius: thickness * 1.55))
              halo.blendMode = .plusLighter
              halo.stroke(
                path, with: fill, style: StrokeStyle(lineWidth: thickness * 2.6, lineCap: .round))
              context.blendMode = .plusLighter
              context.stroke(
                path, with: fill, style: StrokeStyle(lineWidth: thickness, lineCap: .round))
            }
          }
        }.frame(width: w, height: h)
      }.frame(width: g.size.width, height: g.size.height).clipped()
    }.accessibilityHidden(true)
      .onAppear {
        start = Date()
        visible = true
      }
      .onDisappear { visible = false }
      .onChange(of: work) { _ in start = Date() }
  }

  static func frame(_ record: [UInt8], _ ms: UInt32) -> [UInt8] {
    var pixels = [UInt8](repeating: 0, count: 189)
    renderGlow(record, ms, &pixels)
    return pixels
  }

  // A breathing or welcome animation can start in complete darkness.
  static func poster(_ record: [UInt8]) -> [UInt8] {
    let length = (0..<Int(record[0] & 15)).reduce(0) { $0 + Int(record[12 + 24 * $1]) * 100 }
    var best = frame(record, 0)
    var score = best.reduce(0) { $0 + Int($1) }
    for i in 1..<16 {
      let pixels = frame(record, UInt32(length * i / 16))
      let next = pixels.reduce(0) { $0 + Int($1) }
      if next > score {
        best = pixels
        score = next
      }
    }
    return best
  }
}
struct Adaptive<Preview: View, Options: View, Commit: View>: View {
  @Environment(\.shortView) var short
  var compactHeight: CGFloat = 330
  @ViewBuilder var preview: () -> Preview
  @ViewBuilder var options: () -> Options
  @ViewBuilder var commit: () -> Commit
  @Environment(\.dynamicTypeSize) var type
  var body: some View {
    GeometryReader { geo in
      let wide = geo.size.width >= 560 && !type.isAccessibilitySize
      let span = wide ? geo.size.width * 0.41 : 0
      HStack(spacing: 0) {
        if wide {
          preview().frame(width: span).frame(maxHeight: .infinity)
          Divider()
        }
        ScrollView {
          VStack(spacing: 20) {
            if !wide { preview().frame(maxHeight: compactHeight) }
            options()
          }.frame(maxWidth: 540).frame(maxWidth: .infinity).padding(.horizontal, 18).padding(
            .vertical, short ? 3 : 12)
        }.safeAreaInset(edge: .bottom, spacing: 0) {
          commit().frame(maxWidth: 540).padding(.horizontal, 18).padding(.vertical, short ? 4 : 10)
            .frame(maxWidth: .infinity).background(.black)
        }
      }
    }
  }
}
struct Stage<Content: View>: View {
  @ViewBuilder var content: () -> Content
  var body: some View {
    GeometryReader { g in
      let small = g.size.width >= 560 && g.size.height < 550
      content().environment(\.shortView, small).environment(
        \.expandedView, g.size.width >= 600 && g.size.height >= 610)
    }
  }
}
struct Dashboard: View {
  @EnvironmentObject var box: Controller
  @Environment(\.expandedView) var expanded
  @State var choice: Int?
  @State var picker = false
  var body: some View {
    let i = choice ?? box.lib.steady
    let w = box.lib.work(i)
    let shortcuts = expanded ? [0, 1, 8, 2, 6, 12, 3, 17, 21] : [0, 1, 8]
    let ids = shortcuts.contains(i) ? shortcuts : Array(shortcuts.dropLast()) + [i]
    VStack(spacing: 8) {
      Heading(name: "全车常驻")
      Adaptive {
        Vehicle(work: w).frame(maxHeight: 340)
      } options: {
        HStack {
          Text("选择灯效").font(.headline)
          Spacer()
          Button {
            picker = true
          } label: {
            HStack(spacing: 4) {
              Text("全部灯效")
              Image(systemName: "chevron.right").font(.caption)
            }
          }.font(.subheadline)
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10
        ) {
          ForEach(ids, id: \.self) { k in
            let work = box.lib.work(k)
            Button {
              choice = k
            } label: {
              VStack(spacing: 8) {
                EffectCover(work: work, side: 0, compact: true, paused: picker).frame(height: 59)
                HStack(spacing: 3) {
                  if i == k {
                    Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(
                      Color.accentColor)
                  }
                  Text(work.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    .minimumScaleFactor(0.75)
                }.padding(.horizontal, 4)
              }.padding(.vertical, 8).frame(maxWidth: .infinity)
                .background(
                  Color(white: 0.09), in: RoundedRectangle(cornerRadius: 18)
                )
                .overlay {
                  if i == k {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentColor, lineWidth: 2)
                  }
                }
            }.buttonStyle(.plain).accessibilityAddTraits(i == k ? .isSelected : [])
          }
        }
        if box.lib.six {
          HStack {
            Circle().fill(Color(rgb: box.swatch(box.lib.swap ? 4 : 5))).frame(width: 13, height: 13)
            Text(box.hue(box.lib.swap ? 4 : 5) + " · " + box.lib.work(box.lib.steady).name).lineLimit(
              1)
            Spacer()
            Button(box.synced ? "已同步" : "联动设置") { box.tab = 1 }
          }.font(.footnote).foregroundStyle(.secondary)
        }
      } commit: {
        Primary(title: box.online ? "设为常驻并点亮" : "连接灯盒") {
          box.applyHome(i)
          if box.online { choice = nil }
        }.disabled(box.busy)
      }
    }
    .onChange(of: box.lib.items) { _ in choice = nil }
    #if targetEnvironment(simulator)
      .onAppear {
        if box.lan.simulation && ProcessInfo.processInfo.environment["GLOW_PICKER"] == "1" {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { picker = true }
        }
      }
    #endif
    .sheet(isPresented: $picker) { LibraryPicker(id: i) { choice = $0 } }
  }
}

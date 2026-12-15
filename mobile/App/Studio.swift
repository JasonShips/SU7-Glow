import SwiftUI
import UniformTypeIdentifiers

struct LibraryPicker: View {
  @EnvironmentObject var box: Controller
  @Environment(\.dismiss) var close
  @Environment(\.dynamicTypeSize) var type
  @Environment(\.accessibilityReduceMotion) var reduced
  let id: Int
  var side: Int = 0
  let choose: (Int) -> Void
  @State private var family = 0
  @State private var query = ""
  @State private var paused = false

  private func matches(_ ids: [Int]) -> [Int] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return ids.filter { i in
      let w = box.lib.work(i)
      return term.isEmpty || w.name.localizedCaseInsensitiveContains(term)
        || w.steps.contains { patterns[$0.m].localizedCaseInsensitiveContains(term) }
    }
  }

  var body: some View {
    NavigationStack {
      let works = family == 0 ? matches(Array(25..<(25 + box.lib.items.count))) : []
      let standard = matches(presets.indices.filter { family == 0 || presets[$0].group == family })
      let featured = family == 0 || family == 4 ? matches([-1]) : []
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          if works.isEmpty && standard.isEmpty && featured.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
              Text("没有匹配的灯效").font(.headline)
              Button("显示全部") {
                family = 0
                query = ""
              }
            }.frame(maxWidth: .infinity).padding(.top, 48)
          }
          grid("我的作品", works)
          grid(
            family == 0 ? "预设灯效" : groups[family],
            [1, 2, 5].contains(side) ? featured + standard : standard + featured)
        }.padding(.horizontal, 16).padding(.vertical, 12)
      }.background(Color.black)
        .navigationTitle("选择灯效").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索名称或动画")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("取消") { close() } }
          ToolbarItemGroup(placement: .primaryAction) {
            if !reduced {
              Button {
                paused.toggle()
              } label: {
                Image(systemName: paused ? "play.fill" : "pause.fill")
              }.accessibilityLabel(paused ? "播放封面" : "查看静态封面")
            }
            Menu(groups[family]) {
              Picker("分类", selection: $family) {
                ForEach(groups.indices, id: \.self) { Text(groups[$0]).tag($0) }
              }
            }
          }
        }
    }
  }
  @ViewBuilder func grid(_ title: String, _ ids: [Int]) -> some View {
    if !ids.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(title).font(.headline)
          Spacer()
          Text(
            (side == 1 ? "左侧" : side == 2 ? "右侧" : side == 5 ? "双侧" : side == 0 ? "全车" : "分段")
              + " · 手机预览"
          )
          .font(.caption).foregroundStyle(.secondary)
        }
        LazyVGrid(
          columns: [
            GridItem(.adaptive(minimum: type.isAccessibilitySize ? 260 : 144), spacing: 12)
          ], spacing: 12
        ) {
          ForEach(ids, id: \.self) { i in
            let w = box.lib.work(i)
            let detail = w.steps.count > 1 ? "\(w.steps.count) 个片段" : patterns[w.steps[0].m]
            Button {
              choose(i)
              close()
            } label: {
              VStack(spacing: 3) {
                EffectCover(work: w, side: side, paused: paused)
                  .aspectRatio(1.7, contentMode: .fit).padding(.horizontal, 6).padding(.vertical, 6)
                HStack(spacing: 4) {
                  if i == id {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                      .foregroundStyle(.white, Color.accentColor).font(.subheadline)
                  }
                  Text(w.name).font(.body.weight(.semibold)).lineLimit(2).multilineTextAlignment(
                    .center)
                }.padding(.horizontal, 6)
                Text(detail).font(.caption).foregroundStyle(.secondary)
              }.padding(.bottom, 12).frame(maxWidth: .infinity)
                .background(
                  Color(white: 0.09), in: RoundedRectangle(cornerRadius: 18)
                )
                .overlay {
                  if id == i {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentColor, lineWidth: 2)
                  }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(id == i ? .isSelected : [])
          }
        }
      }
    }
  }
}
struct Mapping: View {
  @Environment(\.expandedView) var expanded
  @Environment(\.shortView) var short
  @EnvironmentObject var box: Controller
  @State var selected = 0
  @State var picker = false
  @State var settings = false
  @State var replace = false
  @State var convert = false
  @Environment(\.dynamicTypeSize) var type
  var i: Int { box.lib.colors.firstIndex(of: selected) ?? 0 }
  var mode: Int { box.lib.policies[i] }
  var side: Int { box.lib.sides[i] }
  var body: some View {
    VStack(spacing: short ? 0 : 8) {
      Heading(name: "颜色联动")
      Adaptive(compactHeight: 190) {
        Vehicle(work: box.lib.work(box.lib.fx[i]), side: side, top: true).frame(
          maxHeight: expanded ? 472 : 360)
      } options: {
        VStack(alignment: .leading, spacing: short ? 6 : 12) {
          if !short {
            HStack {
              Text("触发颜色").font(.headline)
              Spacer()
              Button {
                settings = true
              } label: {
                HStack(spacing: 5) {
                  Text("设置")
                  Image(systemName: "gearshape")
                }
              }.font(.subheadline)
            }
          }
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.flexible(), spacing: 10), count: type.isAccessibilitySize ? 1 : 2
            ), spacing: short ? 6 : 10
          ) {
            ForEach(0..<4, id: \.self) { k in
              Button {
                selected = k
              } label: {
                HStack(spacing: 8) {
                  Circle().fill(Color(rgb: box.swatch(k))).frame(width: 15, height: 15)
                  Text(box.hue(k)).font(.subheadline.weight(.medium)).minimumScaleFactor(0.8)
                    .lineLimit(1)
                  Spacer(minLength: 0)
                  if selected == k {
                    Image(systemName: "checkmark").font(.caption.bold()).foregroundColor(
                      .accentColor)
                  }
                }.padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: short ? 44 : 46)
                  .background(
                    Color(uiColor: .secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 14)
                  )
                  .overlay {
                    if selected == k {
                      RoundedRectangle(cornerRadius: 14).strokeBorder(
                        Color.accentColor, lineWidth: 2)
                    }
                  }
              }.buttonStyle(.plain).accessibilityAddTraits(selected == k ? .isSelected : [])
            }
          }
          if mode == 0 {
            HStack {
              Text(legacy[i]).font(.headline)
              Spacer()
              Button("改为独立联动") { convert = true }
            }
          } else {
            if !short { Text("点亮区域").font(.headline).padding(.top, 6) }
            Picker("点亮区域", selection: $box.lib.sides[i]) {
              Text("左侧").tag(1)
              Text("右侧").tag(2)
              Text("双侧").tag(5)
            }.pickerStyle(.segmented)
          }
          actionRows
          Button {
            settings = true
          } label: {
            HStack {
              Text(
                box.missing != nil
                  ? "校准触发色" : box.synced ? "已同步 · 已开启" : box.enabled ? "修改待保存" : "联动未开启")
              Spacer()
              Text(box.lib.six ? "常驻和关灯" : "四项联动")
              Image(systemName: "chevron.right")
            }.font(.footnote).foregroundStyle(.secondary).frame(minHeight: 32)
          }.buttonStyle(.plain)
        }
      } commit: {
        HStack {
          if short {
            Button {
              settings = true
            } label: {
              Image(systemName: "gearshape").frame(width: 36, height: 36)
            }.accessibilityLabel("联动设置")
          }
          Primary(
            title: !box.online
              ? "连接灯盒" : box.missing != nil ? "校准触发色" : box.synced ? "已保存到灯盒" : "保存到灯盒"
          ) {
            if !box.online {
              box.tab = 3
              box.find("search")
            } else if box.missing != nil {
              settings = true
            } else if box.enabled {
              replace = true
            } else {
              box.sync()
            }
          }.disabled(box.busy || box.synced)
        }
      }
    }
    .confirmationDialog("保存整套设置会替换灯盒原来的联动", isPresented: $replace, titleVisibility: .visible) {
      Button("保存到灯盒") { box.sync() }
    }
    .alert("将这组转向改为独立联动？", isPresented: $convert) {
      Button("转换") { box.lib.independent(i) }
      Button("取消", role: .cancel) {}
    } message: {
      Text("当前颜色与配对色将分别触发，不再等待开始或结束。可在设置中恢复配对。")
    }
    #if targetEnvironment(simulator)
      .onAppear {
        if box.lan.simulation && ProcessInfo.processInfo.environment["GLOW_PICKER"] == "1" {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { picker = true }
        }
      }
    #endif
    .sheet(isPresented: $picker) {
      LibraryPicker(id: box.lib.fx[i], side: side) { box.lib.fx[i] = $0 }
    }
    .sheet(isPresented: $settings) { if box.tasks { TaskSettings() } else { MapSettings() } }
  }
  var actionRows: some View {
    VStack(spacing: 0) {
      Button {
        picker = true
      } label: {
        HStack {
          Text("灯效")
          Spacer()
          Text(box.lib.work(box.lib.fx[i]).name).foregroundStyle(.secondary).lineLimit(1)
          Image(systemName: "chevron.right").foregroundStyle(.tertiary).font(.caption.bold())
        }.frame(minHeight: 44).contentShape(Rectangle())
      }.buttonStyle(.plain)
      if mode > 0 {
        Divider()
        Picker(
          "播放方式",
          selection: Binding(
            get: { mode == 8 ? 8 : mode & ~1 },
            set: { box.lib.policies[i] = $0 == 8 ? 8 : $0 + (mode & 1) })
        ) {
          Text("播放一次").tag(4)
          Text("循环 8 秒").tag(6)
          Text("持续到切换").tag(8)
        }.pickerStyle(.menu).modifier(MenuLine(title: "播放方式"))
        if mode != 8 {
          Divider()
          Picker(
            "结束后",
            selection: Binding(get: { mode & 1 }, set: { box.lib.policies[i] = (mode & ~1) + $0 })
          ) {
            Text("恢复原状态").tag(0)
            Text("关灯").tag(1)
          }.pickerStyle(.menu).modifier(MenuLine(title: "结束后"))
        }
      } else if i % 2 == 1 {
        Divider()
        Picker("结束后", selection: $box.lib.after[i / 2]) {
          Text("恢复原状态").tag(0)
          Text("保持画面").tag(1)
          Text("关灯").tag(2)
        }.modifier(MenuLine(title: "结束后"))
      }
    }.padding(.horizontal, 16).background(
      Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
  }
}
struct MenuLine: ViewModifier {
  let title: String
  func body(content: Content) -> some View {
    HStack {
      Text(title)
      Spacer()
      content.labelsHidden().tint(.secondary)
    }.frame(minHeight: 44)
  }
}
struct TaskSettings: View {
  @EnvironmentObject var box: Controller
  @Environment(\.dismiss) var close
  @State var confirm = false
  @State var color = 0
  @State var code = ""
  var triggerSettings: some View {
    Section {
      ForEach(0..<4, id: \.self) { slot in
        let tile = box.lib.colors[slot]
        let side = box.lib.sides[slot]
        let region = side == 1 ? "左侧" : side == 2 ? "右侧" : "双侧"
        let name = box.lib.policies[slot] == 0 ? legacy[slot] : "联动 \(tile + 1) · " + region
        Picker(selection: Binding(
          get: { box.lib.triggers[tile] },
          set: { hue in
            box.lib.setTrigger(hue, for: tile)
            color = box.lib.missingTask ?? tile
            code = box.lib.taskValues[box.lib.triggers[color]]
          }
        )) {
          ForEach(taskChoices, id: \.self) { hue in
            Text(taskHues[hue] + (box.lib.taskValues[hue].isEmpty ? " · 需校准" : "")).tag(hue)
          }
        } label: {
          HStack {
            Circle().fill(Color(rgb: taskSwatches[box.lib.triggers[tile]])).frame(width: 12, height: 12)
            Text(name)
          }
        }
      }
    } header: {
      Text("超级任务触发色")
    } footer: {
      Text("车机选「底盘灯驻车点亮颜色」，与这里保持一致。选已用颜色会互换。完成后回到联动页保存到灯盒。")
    }
  }
  var calibrate: some View {
    Section {
      Picker("需要校准", selection: $color) {
        ForEach(0..<4, id: \.self) {
          let hue = box.lib.triggers[$0]
          Text(taskHues[hue] + (box.lib.taskValues[hue].isEmpty ? " · 未记录" : "")).tag($0)
        }
      }
      .onChange(of: color) { k in code = box.lib.taskValues[box.lib.triggers[k]] }
      Button(box.busy ? "正在读取…" : "读取最近颜色") { box.refresh() }.disabled(!box.online || box.busy)
      if !box.busy && box.online && !box.latest.isEmpty && !taskReserved.contains(box.latest) {
        Button("使用最近颜色 #" + box.latest) { code = box.latest }
      }
      TextField("六位 RGB", text: $code).textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
      let hex = code.uppercased().replacingOccurrences(of: "#", with: "")
      let valid = box.lib.validCode(hex, for: color)
      Button("确认" + taskHues[box.lib.triggers[color]]) {
        box.lib.taskValues[box.lib.triggers[color]] = hex
        if let n = box.lib.missingTask { color = n } else { close() }
      }.disabled(!valid)
      if !hex.isEmpty && !valid { Text("请使用不同的六位色值，避开黑、白、日出丹霞和璀璨洋红。").font(.caption) }
    } header: {
      Text("校准触发色")
    } footer: {
      Text("请在车机或米家选择上面指定的颜色，再读取并确认。默认四种颜色已填好。")
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        triggerSettings
        if box.lib.missingTask != nil { calibrate }
        Section {
          Toggle("常驻和关灯触发色", isOn: $box.lib.six)
          if box.lib.six {
            LabeledContent("全车常驻", value: taskHues[box.lib.swap ? 4 : 5])
            LabeledContent("关灯", value: taskHues[box.lib.swap ? 5 : 4])
            Button("互换这两个颜色") { box.lib.swap.toggle() }
          }
        } footer: {
          Text("常驻灯效在首页选择。米家「日出丹霞」沿用「璀璨洋红」的动作。关闭后只保存四个联动颜色。")
        }
        Section {
          ForEach(0..<2, id: \.self) { k in
            Toggle(
              k == 0 ? "左转开始和结束" : "右转开始和结束",
              isOn: Binding(
                get: { box.lib.policies[2 * k] == 0 },
                set: { paired in
                  let j = 2 * k
                  if paired {
                    for n in j...j + 1 {
                      box.lib.policies[n] = 0
                      box.lib.sides[n] = k + 1
                    }
                  } else {
                    box.lib.independent(j)
                  }
                }))
          }
        } header: {
          Text("转向配对")
        } footer: {
          Text("开启后，上方两种颜色分别控制开始和结束。关闭后可单独设置点亮区域和播放方式。")
        }
        if box.lib.missingTask == nil { calibrate }
        if box.enabled {
          Button("关闭灯盒联动", role: .destructive) { confirm = true }.disabled(box.busy)
        }
      }.navigationTitle("联动设置").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("完成") { close() } }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
          color = box.lib.missingTask ?? 0
          code = box.lib.taskValues[box.lib.triggers[color]]
        }
        .confirmationDialog("关闭后手机保留设置", isPresented: $confirm, titleVisibility: .visible) {
          Button("关闭联动", role: .destructive) {
            close()
            box.sync(true)
          }
        }
    }
  }
}

struct MapSettings: View {
  @EnvironmentObject var box: Controller
  @Environment(\.dismiss) var close
  @State var confirm = false
  @State var color = 0
  @State var code = ""
  var calibrate: some View {
    Section {
      Picker("需要校准", selection: $color) {
        ForEach(0..<4, id: \.self) {
          Text(hues[$0] + (box.lib.codes[$0].isEmpty ? " · 未记录" : "")).tag($0)
        }
      }
      .onChange(of: color) { k in code = box.lib.codes[k] }
      Button(box.busy ? "正在读取…" : "读取最近颜色") { box.refresh() }.disabled(!box.online || box.busy)
      if !box.busy && box.online && !box.latest.isEmpty && !reserved.contains(box.latest) {
        Button("使用最近颜色 #" + box.latest) { code = box.latest }
      }
      TextField("六位 RGB", text: $code).textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
      let hex = code.uppercased().replacingOccurrences(of: "#", with: "")
      let valid =
        hex.range(of: "^[0-9A-F]{6}$", options: .regularExpression) != nil
        && !reserved.contains(hex)
        && !box.lib.codes.indices.contains(where: { $0 != color && box.lib.codes[$0] == hex })
      Button("确认" + hues[color]) {
        box.lib.codes[color] = hex
        if let n = box.lib.missing { color = n } else { close() }
      }.disabled(!valid)
      if !hex.isEmpty && !valid { Text("请输入不同的六位颜色，避开白、红及经典保留色。").font(.caption) }
    } header: {
      Text("校准触发色")
    } footer: {
      Text("在米家点选上面指定的颜色，回到这里读取并确认。已有四个颜色时无需重做。")
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        if box.lib.missing != nil { calibrate }
        Section {
          Toggle("常驻和关灯触发色", isOn: $box.lib.six)
          if box.lib.six {
            LabeledContent("全车常驻", value: hues[box.lib.swap ? 4 : 5])
            LabeledContent("关灯", value: hues[box.lib.swap ? 5 : 4])
            Button("互换这两个颜色") { box.lib.swap.toggle() }
          }
        } footer: {
          Text("常驻灯效在首页选择。关闭此选项后只保存四个联动颜色。")
        }
        Section {
          ForEach(0..<2, id: \.self) { k in
            Toggle(
              k == 0 ? "左转开始和结束" : "右转开始和结束",
              isOn: Binding(
                get: { box.lib.policies[2 * k] == 0 },
                set: { paired in
                  let j = 2 * k
                  if paired {
                    for n in j...j + 1 {
                      box.lib.policies[n] = 0
                      box.lib.sides[n] = k + 1
                    }
                  } else {
                    box.lib.independent(j)
                  }
                }))
            if box.lib.policies[k * 2] == 0 {
              ForEach(k * 2..<k * 2 + 2, id: \.self) { n in
                Picker(
                  legacy[n],
                  selection: Binding(
                    get: { box.lib.colors[n] },
                    set: { v in
                      if let j = box.lib.colors.firstIndex(of: v) { box.lib.colors.swapAt(n, j) }
                    })
                ) {
                  ForEach(0..<4, id: \.self) { Text(hues[$0]).tag($0) }
                }
              }
            }
          }
        } header: {
          Text("沿用转向配对")
        } footer: {
          Text("关闭配对后，两种颜色各自触发。更改配对色会与原来的颜色互换。")
        }
        if box.lib.missing == nil { calibrate }
        if box.enabled {
          Button("关闭灯盒联动", role: .destructive) { confirm = true }.disabled(box.busy)
        }
      }.navigationTitle("联动设置").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("完成") { close() } }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
          color = box.lib.missing ?? 0
          code = box.lib.codes[color]
        }
        .confirmationDialog("关闭后手机保留设置", isPresented: $confirm, titleVisibility: .visible) {
          Button("关闭联动", role: .destructive) {
            close()
            box.sync(true)
          }
        }
    }
  }
}

struct Studio: View {
  @EnvironmentObject var box: Controller
  @State var work = Work(presets[0])
  @State var index = 0
  @State var picking = false
  @State var importing = false
  @State var replacing = false
  @State var deleting: Int?
  @State var initial = Work(presets[0])
  var changed: Bool { initial != work }
  @State var pending: Work?
  @State var pasted = ""
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Vehicle(work: work, side: -1).frame(maxWidth: 420, maxHeight: 246).frame(
            maxWidth: .infinity)
          TextField("作品名称", text: $work.name).onChange(of: work.name) { v in
            if v.count > 20 { work.name = String(v.prefix(20)) }
          }
          Button("从灯效库开始") { picking = true }
        }
        Section {
          Picker("编辑片段", selection: $index) {
            ForEach(work.steps.indices, id: \.self) { i in Text("第 \(i+1) 段").tag(i) }
          }.pickerStyle(.segmented)
          HStack {
            Button("复制一段") {
              work.steps.insert(work.steps[index], at: index + 1)
              index += 1
            }.disabled(work.steps.count >= 4)
            Spacer()
            Button("前移") {
              work.steps.swapAt(index, index - 1)
              index -= 1
            }.disabled(index == 0)
            Spacer()
            Button("删除", role: .destructive) {
              let old = index
              index = max(0, index - 1)
              work.steps.remove(at: old)
            }.disabled(work.steps.count == 1)
          }.buttonStyle(.borderless)
        } header: {
          Text("播放顺序 · 最多 4 段")
        }
        if work.steps.indices.contains(index) {
          ClipForm(
            clip: Binding(
              get: { work.steps[min(index, work.steps.count - 1)] },
              set: { if work.steps.indices.contains(index) { work.steps[index] = $0 } })
          ).id(index)
        }
        Section("我的作品 · \(box.lib.items.count) / 100") {
          ForEach(box.lib.items.indices, id: \.self) { k in
            HStack {
              Button(box.lib.items[k].name) { load(box.lib.items[k]) }
              Spacer()
              Button(role: .destructive) {
                deleting = k
              } label: {
                Image(systemName: "trash")
              }.accessibilityLabel("删除作品")
            }.buttonStyle(.borderless)
          }
          if box.lib.items.isEmpty { Text("保存后，可在首页和联动中选择。").foregroundStyle(.secondary) }
        }
        Section("分享作品") {
          if let data = try? JSONEncoder().encode(Exchange(work: work)), work.valid {
            ShareLink(item: String(decoding: data, as: UTF8.self)) {
              Label("分享作品 JSON", systemImage: "square.and.arrow.up")
            }
          }
          Button("打开 JSON 文件") { importing = true }
          TextField("粘贴作品 JSON", text: $pasted, axis: .vertical).lineLimit(1...3)
          if !pasted.isEmpty {
            Button("导入粘贴内容") {
              decode(Data(pasted.utf8))
              pasted = ""
            }
          }
        }
      }
      .navigationTitle("创作")
      .safeAreaInset(edge: .bottom) {
        HStack(spacing: 16) {
          Button("试播") { box.play(work) }.disabled(box.busy || !work.valid).buttonStyle(.bordered)
            .controlSize(.large)
          Primary(title: changed ? "保存作品" : "另存作品") {
            if box.lib.items.contains(where: { $0.name == work.name }) {
              replacing = true
            } else {
              save()
            }
          }.disabled(!work.valid)
        }.padding(.horizontal, 18).padding(.vertical, 8).background(.ultraThinMaterial)
      }
      #if targetEnvironment(simulator)
        .onAppear {
          if box.lan.simulation && ProcessInfo.processInfo.environment["GLOW_PICKER"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { picking = true }
          }
        }
      #endif
      .sheet(isPresented: $picking) { LibraryPicker(id: -2, side: -1) { load(box.lib.work($0)) } }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { result in
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let f = try? FileHandle(forReadingFrom: url), let data = try? f.read(upToCount: 16385)
        else {
          box.tell("无法读取文件")
          return
        }
        decode(data)
      }

      .confirmationDialog(
        "替换同名作品？已绑定的联动也会使用新版本。", isPresented: $replacing, titleVisibility: .visible
      ) { Button("替换") { save() } }
      .confirmationDialog(
        "放弃未保存的编辑？",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        titleVisibility: .visible
      ) {
        Button("放弃修改", role: .destructive) {
          if let w = pending {
            index = 0
            work = w
            initial = w
            pending = nil
          }
        }
      }
      .confirmationDialog(
        "删除这个作品？",
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        titleVisibility: .visible
      ) {
        Button("删除", role: .destructive) {
          guard let k = deleting else { return }
          if box.lib.fx.contains(k + 25) || box.lib.steady == k + 25 {
            box.tell("请先在首页和联动中改选其他灯效。")
          } else {
            box.lib.remove(k)
          }
        }
      }
    }
  }
  func load(_ w: Work) {
    if changed && work != w {
      pending = w
    } else {
      index = 0
      work = w
      initial = w
    }
  }
  func decode(_ data: Data) {
    guard data.count <= 16384, let v = try? JSONDecoder().decode(Exchange.self, from: data),
      v.version == 1, v.work.valid
    else {
      box.tell("作品内容无效，请使用本 App 导出的 JSON。")
      return
    }
    load(v.work)
  }
  func save() {
    if let k = box.lib.items.firstIndex(where: { $0.name == work.name }) {
      box.lib.items[k] = work
    } else if box.lib.items.count < 100 {
      box.lib.items.append(work)
    } else {
      box.tell("已满 100 个作品，请先整理。")
      return
    }
    initial = work
    box.tell("已保存。可在首页和联动的灯效库中选择。")
  }
}
struct ClipForm: View {
  @Binding var clip: Clip
  var body: some View {
    Section("灯效") {
      Picker("动画", selection: $clip.m) {
        ForEach(patterns.indices, id: \.self) { Text(patterns[$0]).tag($0) }
      }
      option("区域", $clip.zone, ["全车", "左侧", "右侧", "前部", "后部"])
      option("方向", $clip.dir, ["正向", "反向", "向外", "向内"])
      option("衔接", $clip.fade, ["直接切换", "渐变过渡", "淡出"])
      slider("亮度", $clip.light, 1...100, "%")
      slider("速度", $clip.speed, 1...100, "")
      slider("宽度", $clip.width, 5...100, "%")
      Stepper("密度  \(clip.n)", value: $clip.n, in: 1...8)
      Stepper(
        "时长  \(clip.seconds,specifier:"%.1f") 秒", value: $clip.seconds, in: 0.5...15, step: 0.1)
    }
    Section("配色") {
      ForEach(clip.colors.indices, id: \.self) { j in
        HStack {
          ColorPicker(
            "颜色 \(j+1)",
            selection: Binding(
              get: { Color(rgb: clip.colors.indices.contains(j) ? clip.colors[j] : "000000") },
              set: { if clip.colors.indices.contains(j) { clip.colors[j] = $0.hex } }),
            supportsOpacity: false)
          if clip.colors.count > 1 {
            Button {
              clip.colors.remove(at: j)
            } label: {
              Image(systemName: "minus.circle")
            }.buttonStyle(.borderless).accessibilityLabel("移除颜色")
          }
        }
      }
      if clip.colors.count < 5 { Button("添加颜色") { clip.colors.append("#FFFFFF") } }
    }
  }
  func option(_ title: String, _ value: Binding<Int>, _ names: [String]) -> some View {
    Picker(title, selection: value) {
      ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) }
    }
  }
  func slider(_ label: String, _ value: Binding<Int>, _ range: ClosedRange<Double>, _ unit: String)
    -> some View
  {
    VStack {
      LabeledContent(label, value: "\(value.wrappedValue)" + unit)
      Slider(
        value: Binding(
          get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
        in: range, step: 1
      ).accessibilityLabel(label)
    }
  }
}
struct Device: View {
  @State private var showUpdate = false
  @EnvironmentObject var box: Controller
  @State var ip = ""
  @State var level = 80.0
  @State var probe = Probe()
  @State private var deviceID = ""
  @State private var bound = !Bench.identifierHash.isEmpty

  private func bind(_ hash: String?) {
    probe.cancel()
    UserDefaults.standard.removeObject(forKey: InstallReceipt.key)
    Bench.bind(hash)
    deviceID = ""
    bound = hash != nil
    box.find()
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          LabeledContent("底盘灯", value: box.status)
          if !box.address.isEmpty { LabeledContent("地址", value: box.address) }
          if box.online {
            LabeledContent("联动", value: box.synced ? "已同步" : box.enabled ? "与手机设置不同" : "未开启")
            LabeledContent(
              "控制接口", value: box.tasks ? "v6 · 超级任务" : box.version == 5 ? "v5 · 独立联动" : box.version == 4 ? "兼容模式" : "仅开关")
            HStack {
              Button("开灯") { box.switchLamp(true) }
              Spacer()
              Button("关灯", role: .destructive) { box.switchLamp(false) }
              Spacer()
              Button("刷新状态") { box.refresh() }
            }.buttonStyle(.borderless)
          }
        } footer: {
          Text(box.message)
        }
        if box.lan.simulation {
          Section("本机模拟") {
            Button("重新连接模拟灯盒") { box.find() }
            Text("在 Mac 上运行 make demo，模拟器仅访问本机。").font(.footnote)
          }
        } else {
          Section {
            if bound {
              Button("解除本机绑定", role: .destructive) { bind(nil) }
            } else {
              TextField("8 位十六进制设备编号", text: $deviceID)
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
              Button("绑定灯盒") {
                if let hash = Bench.hash(for: deviceID) { bind(hash) }
              }.disabled(Bench.hash(for: deviceID) == nil)
            }
          } header: {
            Text("设备绑定")
          } footer: {
            Text(bound ? "仅保留设备编号摘要。换灯盒前请先解除绑定。" : "使用自己的测试灯盒编号。请勿输入账号、密码或 Token。")
          }
          if bound {
            Section("局域网") {
              Button("搜索灯盒") { box.find("search") }
              DisclosureGroup("手动连接") {
                TextField("输入灯盒 IP 地址", text: $ip).keyboardType(.decimalPad)
                Button("连接") { box.find(ip) }.disabled(LampSubnet.number(ip) == nil)
              }
              if box.online {
                Button("检查原厂连接") { probe.run(at: box.address) { box.tell($0) } }
              }
            }
          }
        }
        if box.online {
          Section("控制") {
            Button("退出局域网灯效") { box.classic(0, 0) }
            DisclosureGroup("经典六款") {
              Text("亮度  \(Int(level))%")
              Slider(value: $level, in: 1...100, step: 1)
              ForEach(0..<6, id: \.self) { i in
                Button {
                  box.classic(i + 1, Int(level))
                } label: {
                  Text(["五色环绕", "蓝色流水", "火焰追逐", "金色流星", "粉色渐变", "冰雪流光"][i])
                }
              }
              Text("开灯后直接点选灯效。要用米家或超级任务触发，请在「颜色联动」里设置单个颜色。").font(.footnote)
            }
          }
        }
        Section {
          Button { showUpdate = true } label: {
            HStack {
              Text("固件升级").foregroundStyle(.primary)
              Spacer()
              Text(box.incoming == nil ? "Wi-Fi" : "有待验证的文件").foregroundStyle(.secondary)
              Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
          }.buttonStyle(.plain)
          LabeledContent("App 版本", value: "2.5.2 (21)")
        } footer: {
          Text("仅在可信 Wi-Fi 和车外台架使用。灯盒的局域网控制无需认证。")
        }
      }.disabled(box.busy).navigationTitle("我的").scrollDismissesKeyboard(.interactively)
      .navigationDestination(isPresented: $showUpdate) { UpdatePage() }
      .onChange(of: box.incoming?.id) { if $0 != nil { showUpdate = true } }
      .onAppear { if box.incoming != nil { showUpdate = true } }
      #if targetEnvironment(simulator)
      .task {
        if box.lan.simulation && ProcessInfo.processInfo.environment["GLOW_UPDATE"] == "1" { showUpdate=true }
      }
      #endif
    }
  }
}

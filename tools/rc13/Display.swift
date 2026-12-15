import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let box = NSAlert()
box.messageText = "小米账号扫码登录 · 仅查询底盘灯固件"
box.informativeText = "请用米家扫一扫，核对为本人本次登录后确认。\n仅下载原厂 2.3.0_0210，不会升级设备。登录完成后窗口自动关闭。"
let view = NSImageView(frame: NSRect(x:0,y:0,width:320,height:320))
guard let qr = NSImage(data:FileHandle.standardInput.readDataToEndOfFile()) else {exit(1)}
view.image = qr
view.imageScaling = .scaleProportionallyUpOrDown
box.accessoryView = view
box.addButton(withTitle:"取消")
app.activate(ignoringOtherApps:true)
box.runModal()

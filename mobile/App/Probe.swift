import Foundation
import Darwin
import Network
import CryptoKit

enum Reply {
    // Only compare the public four-byte identifier and the hello header.
    // A match is not proof of authentication or permission to control.
    static func matches(_ data: Data, expected: String = Bench.identifierHash) -> Bool {
        guard data.count == 32, data.prefix(4).elementsEqual([0x21,0x31,0,0x20]) else { return false }
        let id = data.dropFirst(8).prefix(4)
        return SHA256.hash(data:id).map { String(format:"%02x",$0) }.joined() == expected
    }
}

final class Probe {
    private var socket: NWConnection?
    private var wait: DispatchWorkItem?
    private var last = Date.distantPast
    func cancel() {
        wait?.cancel()
        wait = nil
        socket?.stateUpdateHandler = nil
        socket?.cancel()
        socket = nil
    }
    func run(at ip:String, _ callback: @escaping (String)->Void) {
        guard socket == nil, Date().timeIntervalSince(last)>2 else {callback("稍后再试");return}
        last = Date()
        let options = NWParameters.udp
        options.requiredInterfaceType = .wifi
        let c = NWConnection(host: .init(ip), port: 54321, using: options)
        socket=c
        let finish: (String)->Void = { [weak self,weak c] text in
            guard let self=self, let c=c, self.socket === c else {return}
            self.cancel()
            callback(text)
        }
        let timer=DispatchWorkItem {finish("未收到响应，请检查 Wi-Fi、权限和地址")}
        wait=timer
        DispatchQueue.main.asyncAfter(deadline:.now()+6,execute:timer)
        c.stateUpdateHandler = { [weak c] state in
            guard let c=c else {return}
            switch state {
            case .ready:
                c.stateUpdateHandler=nil
                let hello=Data([0x21,0x31,0,0x20]+[UInt8](repeating:255,count:28))
                c.send(content:hello,completion:.contentProcessed {error in
                    if error != nil {finish("发送失败，请检查本地网络权限")}
                })
                c.receiveMessage { data,_,_,error in
                    guard let data=data,error==nil else {finish("设备未响应");return}
                    finish(Reply.matches(data) ? "灯盒编号匹配 · 原厂握手正常" : "响应与灯盒不匹配")
                }
            case .failed: finish("无法访问局域网，请检查 Wi-Fi")
            default: break
            }
        }
        c.start(queue:.main)
    }
}

// Only the active Wi-Fi interface and private IPv4 addresses supported by the box.
struct LampSubnet: Equatable {
    let local:UInt32, mask:UInt32
    static func number(_ s:String)->UInt32? {
        var addr=in_addr()
        guard inet_pton(AF_INET,s,&addr)==1, !s.utf8.contains(0) else{return nil}
        return UInt32(bigEndian:addr.s_addr)
    }
    static func text(_ n:UInt32)->String {
        [24,16,8,0].map{String((n >> $0)&255)}.joined(separator:".")
    }
    static func valid(_ n:UInt32,_ mask:UInt32)->Bool {
        let host=n & ~mask
        return host != 0 && host != ~mask &&
            (n>>24==10 || n>>20==0xac1 || n>>16==0xc0a8)
    }
    init?(_ local:UInt32,_ mask:UInt32){
        let bits = ~mask
        guard mask != 0, bits>=3, bits & (bits &+ 1)==0, Self.valid(local,mask) else{return nil}
        self.local=local;self.mask=mask
    }
    func accepts(_ ip:String)->Bool {
        guard let n=Self.number(ip) else{return false}
        return n != local && (n & mask)==(local & mask) && Self.valid(n,mask)
    }
    func candidates(saved:String?)->[String] {
        // Limit discovery even on unusually broad networks. Try the phone's
        // immediate /24 first, then the rest of the local /22 if available.
        let bound=max(mask,0xfffffc00)
        let lo=local & bound
        let nearby=local & 0xffffff00
        var addresses=[String](), others=[String]()
        if let saved=saved,accepts(saved){addresses.append(saved)}
        for n in lo...(lo | ~bound) where n != local && Self.valid(n,mask){
            let ip=Self.text(n)
            if ip==saved {continue}
            if n & 0xffffff00==nearby {addresses.append(ip)} else {others.append(ip)}
        }
        return addresses+others
    }
    static func current(_ name:String)->LampSubnet? {
        var list:UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list)==0,let first=list else{return nil}
        defer{freeifaddrs(first)}
        var cursor=list
        while let ptr=cursor {
            let nic=ptr.pointee
            cursor=nic.ifa_next
            guard String(cString:nic.ifa_name)==name,
                  let addr=nic.ifa_addr,let mask=nic.ifa_netmask,
                  addr.pointee.sa_family==AF_INET else{continue}
            func ipv4(_ address:UnsafeMutablePointer<sockaddr>)->UInt32 {
                address.withMemoryRebound(to:sockaddr_in.self,capacity:1){
                    UInt32(bigEndian:$0.pointee.sin_addr.s_addr)
                }
            }
            if let subnet=LampSubnet(ipv4(addr),ipv4(mask)){return subnet}
        }
        return nil
    }
}

// First ask for the custom read-only POWER reply. Only a matching box gets a
// miIO hello. Discard unrelated responses, never expose a device inventory.
final class LampCheck {
    private var socket:NWConnection?
    private var deadline:DispatchWorkItem?
    func cancel(){
        deadline?.cancel();deadline=nil
        socket?.stateUpdateHandler=nil;socket?.cancel();socket=nil
    }
    func check(_ ip:String, slow:Bool, completion:@escaping (Bool)->Void){
        let nonce=UInt16.random(in:0...65535)
        let query:[UInt8]=[71,76,2,0,0,0,UInt8(nonce>>8),UInt8(nonce&255)]
        func read(_ identity:Bool){
            let options=NWParameters.udp
            options.requiredInterfaceType = .wifi
            let c=NWConnection(host:.init(ip),port:identity ? 54321:48632,using:options)
            self.socket=c
            let finish:(Data?)->Void = { [weak self,weak c] data in
                guard let self=self,let c=c,self.socket===c else{return}
                self.cancel()
                guard let data=data else{completion(false);return}
                if identity {completion(Reply.matches(data));return}
                guard GlowLink.decode(data,request:query) != nil else{completion(false);return}
                read(true)
            }
            let expiry=DispatchWorkItem{finish(nil)}
            self.deadline=expiry
            DispatchQueue.main.asyncAfter(deadline:.now()+(identity || slow ? 2.5:0.75),execute:expiry)
            c.stateUpdateHandler={ [weak c] state in
                guard let c=c else{return}
                switch state {
                case .ready:
                    c.stateUpdateHandler=nil
                    let frame=identity ? Data([33,49,0,32]+[UInt8](repeating:255,count:28)):Data(query)
                    c.send(content:frame,completion:.contentProcessed{if $0 != nil {finish(nil)}})
                    c.receiveMessage{data,_,_,err in finish(err==nil ? data:nil)}
                case .failed:finish(nil)
                default:break
                }
            }
            c.start(queue:.main)
        }
        read(false)
    }
}

final class LampFinder {
    typealias Report=(String,String,Int,Int)->Void
    private var monitor:NWPathMonitor?
    private var jobs=[String:LampCheck]()
    private var next=0,finished=0,session=0
    private var candidates=[String]()
    private var wifi:String?
    private var network:LampSubnet?
    private var report:Report?
    private var retry:DispatchWorkItem?
    private var saved:String? {UserDefaults.standard.string(forKey:Bench.addressKey)}
    func cancel(){
        session+=1
        monitor?.cancel();monitor=nil
        retry?.cancel();retry=nil
        for job in jobs.values {job.cancel()}
        jobs.removeAll();candidates=[];next=0;finished=0
        network=nil;wifi=nil;report=nil
    }
    private func end(_ state:String,_ value:String){
        let cb=report
        cancel()
        cb?(state,value,0,0)
    }
    func start(_ mode:String,report:@escaping Report){
        cancel()
        self.report=report
        if mode=="resume" && saved==nil {end("idle","");return}
        guard !Bench.identifierHash.isEmpty else {
            end("error","请先在「我的」绑定自己的灯盒编号。");return
        }
        let id=session
        let watcher=NWPathMonitor(requiredInterfaceType:.wifi)
        monitor=watcher
        watcher.pathUpdateHandler={ [weak self] path in
            guard let self=self,self.session==id else{return}
            guard path.status == .satisfied,
                  let iface=path.availableInterfaces.first(where:{$0.type == .wifi && LampSubnet.current($0.name) != nil}),
                  let subnet=LampSubnet.current(iface.name) else{
                self.end("error","请连接灯盒所在的 Wi-Fi，检查本地网络权限。");return
            }
            if let previous=self.network {
                if previous != subnet || self.wifi != iface.name {self.end("error","Wi-Fi 已变更，请重新搜索。")}
                return
            }
            self.network=subnet;self.wifi=iface.name
            if mode=="search" {
                self.candidates=subnet.candidates(saved:self.saved)
            }else{
                let ip=mode=="resume" ? self.saved ?? "":mode
                guard subnet.accepts(ip) else{
                    self.end("error",mode=="resume" ? "当前 Wi-Fi 已变化，请搜索灯盒。":"请输入当前 Wi-Fi 内的灯盒 IPv4 地址。");return
                }
                self.candidates=[ip]
            }
            self.pump()
        }
        watcher.start(queue:.main)
    }
    private func pump(){
        guard let wifi=wifi, let network=network, LampSubnet.current(wifi)==network else{
            end("error","Wi-Fi 已变更，请重新搜索。");return
        }
        let id=session
        while jobs.count<16 && next<candidates.count {
            let ip=candidates[next]
            next+=1
            let job=LampCheck()
            jobs[ip]=job
            job.check(ip,slow:candidates.count==1 || ip==saved){ [weak self,weak job] found in
                guard let self=self,self.session==id,let job=job,self.jobs[ip]===job else{return}
                self.jobs[ip]=nil;self.finished+=1
                if found && LampSubnet.current(wifi)==network {
                    UserDefaults.standard.set(ip,forKey:Bench.addressKey)
                    self.end("found",ip);return
                }
                if self.retry==nil {
                    let task=DispatchWorkItem{[weak self] in
                        guard let self=self,self.session==id else{return}
                        self.retry=nil;self.pump()
                    }
                    self.retry=task
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.12,execute:task)
                }
            }
        }
        if jobs.isEmpty {
            end("error",candidates.count==1 ? "未核对到灯盒，请重新搜索。":"未找到灯盒，请检查 Wi-Fi、权限或手动输入地址。")
        }else{report?("progress","",finished,candidates.count)}
    }
}

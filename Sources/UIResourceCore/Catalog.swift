import Foundation
public enum ResourceKind: UInt8, Codable, Sendable { case glyph=1, icon, component, screen, animation, image }
public struct Asset: Identifiable, Sendable {
    public var id: UInt32; public var name, category: String; public var kind: ResourceKind; public var raster: Raster; public var advance: UInt16; public var duration: UInt16
    public init(id:UInt32,name:String,category:String,kind:ResourceKind,raster:Raster,advance:UInt16=0,duration:UInt16=0){self.id=id;self.name=name;self.category=category;self.kind=kind;self.raster=raster;self.advance=advance;self.duration=duration}
}
public enum Catalog {
    public static let icons: [(String,[String])] = [
        ("门锁安全",["lock","unlock","key","shield","shield_check","fingerprint","card","face","eye","eye_off","door","alarm","camera","user","users","password"]),
        ("系统状态",["battery","battery_low","battery_full","charge","wifi","wifi_off","bluetooth","signal","signal_off","cloud","sync","clock","calendar","temperature","bell","bell_off"]),
        ("交互导航",["home","back","forward","up","down","check","close","plus","minus","menu","more","search","settings","info","help","warning","error","power","refresh","edit","trash","save"]),
        ("多媒体与功能",["play","pause","stop","next","previous","volume","mute","music","sun","moon","flashlight","download","upload","folder","file","star","heart","qr","link","mail"])
    ]
    public static func icon(_ name:String)->Raster {
        var r=Raster(32,32);let c=RGBA.white
        func L(_ a:Int,_ b:Int,_ x:Int,_ y:Int){r.line(a,b,x,y,c,2)}
        func R(_ x:Int,_ y:Int,_ w:Int,_ h:Int){r.rect(x,y,w,h,c,2)}
        func F(_ x:Int,_ y:Int,_ w:Int,_ h:Int){r.fill(x,y,w,h,c)}
        func C(_ x:Int,_ y:Int,_ rad:Int,_ fill:Bool=false){r.circle(x,y,rad,c,2,filled:fill)}
        func P(_ p:[(Int,Int)]){r.poly(p,c)}
        func A(_ x:Int,_ y:Int,_ rad:Int,_ s:Double,_ e:Double){r.arc(x,y,rad,s,e,c)}
        func tick(){P([(7,16),(13,22),(25,9)])}
        func cross(){L(8,8,24,24);L(24,8,8,24)}
        func arrow(_ dir:String){switch dir {case "back":P([(19,7),(9,16),(19,25)]);L(9,16,27,16);case "forward":P([(13,7),(23,16),(13,25)]);L(5,16,23,16);case "up":P([(7,19),(16,9),(25,19)]);L(16,9,16,27);default:P([(7,13),(16,23),(25,13)]);L(16,5,16,23)}}
        switch name {
        case "lock","unlock": R(6,14,21,15);A(name=="unlock" ? 22:16,13,8,180,360);L(name=="unlock" ? 14:8,13,name=="unlock" ? 14:8,16);if name=="lock"{L(24,13,24,16)};C(16,20,2,true);L(16,21,16,25)
        case "key": C(10,11,6);L(14,15,27,28);L(22,23,26,19);L(25,26,29,22)
        case "shield","shield_check":P([(16,3),(27,8),(26,18),(22,24),(16,29),(10,24),(6,18),(5,8),(16,3)]);if name=="shield_check"{P([(10,15),(14,20),(22,11)])}
        case "fingerprint":for rad in [5,9,13]{A(16,16,rad,180,400)};P([(16,11),(18,14),(18,20),(14,27)]);L(7,15,6,23)
        case "card":R(3,7,26,18);F(4,12,24,3);F(7,19,7,2)
        case "face":for (x,y,dx,dy) in [(4,4,1,1),(27,4,-1,1),(4,27,1,-1),(27,27,-1,-1)]{L(x,y,x+6*dx,y);L(x,y,x,y+6*dy)};C(11,12,1,true);C(21,12,1,true);A(16,17,6,20,160)
        case "eye","eye_off":P([(2,16),(8,10),(16,7),(24,10),(30,16),(24,22),(16,25),(8,22),(2,16)]);C(16,16,5);if name=="eye_off"{L(3,3,29,29)}
        case "door":R(7,3,18,26);P([(7,3),(20,7),(20,25),(7,29)]);C(16,17,1,true)
        case "alarm":C(16,17,10);L(16,17,16,10);L(16,17,22,17);L(4,7,10,2);L(22,2,28,7);L(8,25,5,29);L(24,25,27,29)
        case "camera":R(3,9,26,19);R(10,5,12,5);C(16,18,6)
        case "user","users":C(16,10,5);A(16,28,10,180,360);if name=="users"{A(25,10,4,260,450);A(25,28,6,270,360)}
        case "password":R(2,10,28,12);for x in [8,16,24]{C(x,16,2,true)}
        case "battery","battery_low","battery_full","charge":R(2,9,25,14);F(27,13,3,6);let n=name=="battery_low" ? 4 : name=="battery_full" ? 19 : 11;F(5,12,n,8);if name=="charge"{P([(17,3),(12,16),(18,16),(14,28)])}
        case "wifi","wifi_off":for rad in [8,14,20]{A(16,28,rad,225,315)};C(16,26,2,true);if name=="wifi_off"{L(4,4,28,28)}
        case "bluetooth":P([(9,7),(23,22),(16,29),(16,3),(23,10),(9,25)])
        case "signal","signal_off":for i in 0..<4{F(4+i*7,26-(i+1)*5,4,(i+1)*5)};if name=="signal_off"{L(3,3,28,28)}
        case "cloud":A(10,19,7,80,270);A(17,13,8,180,350);A(24,19,6,250,90+360);L(9,25,24,25)
        case "sync","refresh":A(16,16,11,30,310);P([(17,4),(26,7),(27,16)]);if name=="sync"{P([(15,28),(6,25),(5,16)])}
        case "clock":C(16,16,13);L(16,16,16,7);L(16,16,23,20)
        case "calendar":R(3,6,26,23);L(3,13,28,13);L(10,3,10,9);L(22,3,22,9);for x in [9,16,23]{for y in [18,24]{C(x,y,1,true)}}
        case "temperature":R(13,3,6,19);C(16,24,6);L(16,11,16,24);C(16,24,3,true)
        case "bell","bell_off":A(16,13,8,180,360);P([(8,13),(7,21),(4,24),(28,24),(25,21),(24,13)]);A(16,25,4,0,180);if name=="bell_off"{L(3,3,28,28)}
        case "home":P([(2,14),(16,3),(30,14)]);R(6,13,20,16);R(13,20,6,9)
        case "back","forward","up","down":arrow(name)
        case "check":tick()
        case "close":cross()
        case "plus","minus":L(5,16,27,16);if name=="plus"{L(16,5,16,27)}
        case "menu":for y in [7,16,25]{L(4,y,28,y)}
        case "more":for x in [6,16,26]{C(x,16,2,true)}
        case "search":C(13,13,9);L(20,20,28,28)
        case "settings":C(16,16,10);C(16,16,4);for i in 0..<8 {let a=Double(i)*Double.pi/4;L(16+Int(10*cos(a)),16+Int(10*sin(a)),16+Int(14*cos(a)),16+Int(14*sin(a)))}
        case "info","help","error":C(16,16,13);if name=="error"{cross()}else{r.text(name=="info" ? "i":"?",11,9,2,c)}
        case "warning":P([(16,3),(30,28),(2,28),(16,3)]);L(16,11,16,19);C(16,23,1,true)
        case "power":A(16,16,12,-65,245);L(16,2,16,15)
        case "edit":P([(5,21),(23,3),(29,9),(11,27),(3,29),(5,21)]);L(19,7,25,13)
        case "trash":R(7,9,18,20);L(3,8,29,8);R(11,3,10,5);L(13,13,13,25);L(19,13,19,25)
        case "save":P([(3,3),(24,3),(29,8),(29,29),(3,29),(3,3)]);R(9,3,14,10);R(8,18,16,11)
        case "play","next","previous":let flip=name=="previous";P(flip ? [(23,5),(7,16),(23,27),(23,5)]:[(8,5),(25,16),(8,27),(8,5)]);if name=="next"{L(28,5,28,27)};if flip{L(4,5,4,27)}
        case "pause":F(7,5,6,22);F(19,5,6,22)
        case "stop":F(6,6,20,20)
        case "volume","mute":P([(3,12),(9,12),(17,5),(17,27),(9,20),(3,20),(3,12)]);if name=="volume"{A(17,16,9,-60,60);A(17,16,13,-60,60)}else{L(22,11,29,21);L(29,11,22,21)}
        case "music":L(13,7,13,24);L(25,3,25,20);L(13,7,25,3);C(9,24,4,true);C(21,20,4,true)
        case "sun":C(16,16,7);for i in 0..<8{let a=Double(i)*Double.pi/4;L(16+Int(10*cos(a)),16+Int(10*sin(a)),16+Int(14*cos(a)),16+Int(14*sin(a)))}
        case "moon":A(16,16,13,60,290);A(24,10,12,80,220)
        case "flashlight":P([(8,4),(24,4),(24,10),(20,16),(20,29),(12,29),(12,16),(8,10),(8,4)]);L(8,10,24,10)
        case "download","upload":L(3,26,29,26);L(3,21,3,26);L(29,21,29,26);if name=="download"{L(16,3,16,21);P([(9,14),(16,21),(23,14)])}else{L(16,3,16,21);P([(9,10),(16,3),(23,10)])}
        case "folder":P([(3,7),(13,7),(17,11),(29,11),(29,26),(3,26),(3,7)])
        case "file":P([(6,3),(20,3),(27,10),(27,29),(6,29),(6,3)]);P([(20,3),(20,10),(27,10)]);L(10,17,23,17);L(10,22,23,22)
        case "star":var p:[(Int,Int)]=[];for i in 0...10 {let a=Double(i)*Double.pi/5-Double.pi/2,rad=Double(i%2==0 ? 14:6);p.append((16+Int(rad*cos(a)),16+Int(rad*sin(a))))};P(p)
        case "heart":P([(16,28),(4,17),(3,10),(7,5),(12,5),(16,10),(20,5),(25,5),(29,10),(28,17),(16,28)])
        case "qr":for (x,y) in [(3,3),(20,3),(3,20)]{R(x,y,9,9);F(x+3,y+3,3,3)};for (x,y) in [(17,17),(24,17),(17,24),(24,26),(28,21)]{F(x,y,3,3)}
        case "link":P([(13,19),(8,24),(4,24),(2,20),(2,16),(11,7),(16,7),(19,10)]);P([(13,22),(16,25),(21,25),(30,16),(30,12),(26,8),(22,8),(17,13)]);L(11,21,21,11)
        case "mail":R(3,7,26,19);P([(3,8),(16,19),(29,8)])
        default:r.text("?",11,9,2,c)
        };return r
    }
    public static let screens:[(String,String,String,RGBA)] = [
        ("boot","XYD","SMART LOCK",.white),("standby","18:43","WED  DEC 30",.blue),("locked","LOCKED","TOUCH TO WAKE",.white),("unlock_success","UNLOCKED","WELCOME HOME",.green),("unlock_failed","TRY AGAIN","ACCESS DENIED",.red),("fingerprint","FINGERPRINT","PLACE YOUR FINGER",.blue),("card_scan","SCAN CARD","HOLD CARD NEAR",.blue),("pin_entry","ENTER PIN","",.white),("admin_pin","ADMIN PIN","",.white),("main_menu","MENU","",.white),("settings","SETTINGS","",.white),("enroll_finger","ADD FINGER","TOUCH SENSOR",.blue),("enroll_card","ADD CARD","HOLD CARD NEAR",.blue),("enroll_pin","NEW PIN","",.white),("enroll_success","ADDED","SAVED SUCCESSFULLY",.green),("delete_confirm","DELETE?","CONFIRM ACTION",.red),("low_battery","LOW BATTERY","REPLACE BATTERY",.red),("alarm","WARNING","CHECK THE DOOR",.red),("lockout","LOCKOUT","PLEASE WAIT",.red),("reset_confirm","RESET?","ERASE ALL USERS",.red),("about","ABOUT","XYD SMART LOCK",.white),("updating","UPDATING","DO NOT POWER OFF",.blue),("offline","OFFLINE","CHECK CONNECTION",.gray),("language","LANGUAGE","",.white)]
    public static let chineseTitles:[String:String] = ["locked":"已锁定","unlock_success":"开锁成功","unlock_failed":"请重试","fingerprint":"请放置手指","card_scan":"请刷卡","pin_entry":"请输入密码","admin_pin":"管理员密码","main_menu":"主菜单","settings":"设置","enroll_finger":"添加指纹","enroll_card":"添加卡片","enroll_pin":"新密码","enroll_success":"添加成功","delete_confirm":"确认删除","low_battery":"电量不足","alarm":"安全警告","lockout":"暂时锁定","reset_confirm":"恢复出厂","about":"关于设备","updating":"正在升级","offline":"网络离线","language":"语言设置"]
    public static func screen(_ name:String)->Raster {
        let item=screens.first{$0.0==name} ?? screens[0]; var r=Raster(240,240,background:.black);let c=item.3
        let ink=RGBA(170,180,194), panel=RGBA(23,27,34)
        if name=="boot" {r.circle(120,104,47,.white,3);r.centered("XYD",90,4,.white);r.centered("SMART LOCK",175,2,ink);return r}
        r.blit(icon("battery_full").resized(25,25),205,5,ink);r.blit(icon("wifi").resized(22,22),179,7,ink);r.text("XYD",12,13,2,ink)
        if ["pin_entry","admin_pin","enroll_pin"].contains(name){r.chineseCentered(chineseTitles[name] ?? "密码",34,24,.white);for i in 0..<6 {r.circle(75+i*18,66,3,ink,1)};let keys=["1","2","3","4","5","6","7","8","9","<","0","OK"];for i in 0..<12{let x=30+(i%3)*61,y=80+(i/3)*37;r.fill(x,y,57,32,panel);r.text(keys[i],x+(57-keys[i].count*12)/2,y+9,2,.white)};return r}
        let menu:[String:[(String,String)]]=["main_menu":[("user","USERS"),("lock","SECURITY"),("settings","SETTINGS"),("info","ABOUT")],"settings":[("volume","SOUND"),("sun","DISPLAY"),("clock","TIME"),("refresh","RESET")],"language":[("check","ENGLISH"),("menu","CHINESE"),("back","BACK")]]
        if let rows=menu[name] {r.chineseCentered(chineseTitles[name] ?? "菜单",35,24,.white);for (i,row) in rows.enumerated(){let y=72+i*37;r.fill(18,y,204,32,panel);r.blit(icon(row.0).resized(24,24),26,y+4);r.text(row.1,62,y+9,2,.white);r.blit(icon("forward").resized(16,16),198,y+8,ink)};return r}
        let mapping=["standby":"lock","locked":"lock","unlock_success":"unlock","unlock_failed":"error","fingerprint":"fingerprint","card_scan":"card","enroll_finger":"fingerprint","enroll_card":"card","enroll_success":"check","delete_confirm":"trash","low_battery":"battery_low","alarm":"warning","lockout":"clock","reset_confirm":"refresh","about":"info","updating":"download","offline":"wifi_off"]
        if name=="standby"{r.centered(item.1,72,7,.white);r.centered(item.2,132,2,ink);r.blit(icon("lock"),104,169);return r}
        r.blit(icon(mapping[name] ?? "info").resized(78,78),81,47,c);r.chineseCentered(chineseTitles[name] ?? "提示",140,24,c);r.centered(item.2,177,1,ink)
        if ["delete_confirm","reset_confirm"].contains(name){r.fill(20,201,95,28,panel);r.fill(125,201,95,28,RGBA(99,35,39));r.text("CANCEL",32,208,2,.white);r.text("OK",161,208,2,.white)}else if name=="updating"{r.fill(25,202,190,6,panel);r.fill(25,202,114,6,c)}else{r.fill(92,227,56,3,ink)};return r
    }
    public static let components=["button","button_active","button_disabled","toggle_on","toggle_off","checkbox_on","checkbox_off","radio_on","radio_off","progress_25","progress_50","progress_75","progress_100","pin_dot","pin_empty","divider","slider","badge","toast","nav_bar"]
    public static func component(_ name:String)->Raster {
        var r=Raster(96,32);let p=RGBA(32,40,50),c=RGBA.white
        switch name {
        case "button","button_active","button_disabled":r.fill(0,0,96,32,name=="button_active" ? .blue:p);r.centered("OK",9,2,name=="button_disabled" ? .gray:c)
        case "toggle_on","toggle_off":r.fill(25,5,46,22,name=="toggle_on" ? .green:p);r.circle(name=="toggle_on" ? 60:36,16,9,c,filled:true)
        case "checkbox_on","checkbox_off":r.rect(35,3,26,26,c,2);if name=="checkbox_on"{r.poly([(40,16),(46,22),(57,9)],.green,3)}
        case "radio_on","radio_off":r.circle(48,16,12,c);if name=="radio_on"{r.circle(48,16,7,.blue,filled:true)}
        case "pin_dot","pin_empty":r.circle(48,16,5,c,filled:name=="pin_dot")
        case "divider":r.fill(0,15,96,1,.gray)
        case "slider":r.fill(5,15,86,3,.gray);r.fill(5,15,56,3,.blue);r.circle(61,16,7,c,filled:true)
        case "badge":r.fill(20,5,56,22,.red);r.centered("NEW",12,1,c)
        case "toast":r.fill(0,0,96,32,p);r.blit(icon("check").resized(20,20),5,6,.green);r.text("SAVED",30,12,1,c)
        case "nav_bar":for (i,n) in ["home","menu","settings"].enumerated(){r.blit(icon(n).resized(22,22),5+i*32,5,c)}
        default:let percent=Int(name.split(separator:"_").last ?? "0") ?? 0;r.fill(5,12,86,8,p);r.fill(5,12,86*percent/100,8,.blue)
        };return r
    }
    public static func bootFrame(_ i:Int)->Raster {var r=Raster(240,240,background:.black);if i==0{return r};let rad=min(47,5+i*7);r.arc(120,104,rad,-90,-90+Double(min(i,10))*36,.white,3);if i>=7{r.centered("XYD",90,4,.white)};if i>=10{r.centered("SMART LOCK",175,2,.gray)};return r}
    // Frozen from v0.1 UIF1 manifest. Never recycle an ID.
    static let fixedIDs: [String: UInt32] = [
        "2:lock": 0x10000,
        "2:unlock": 0x10001,
        "2:key": 0x10002,
        "2:shield": 0x10003,
        "2:shield_check": 0x10004,
        "2:fingerprint": 0x10005,
        "2:card": 0x10006,
        "2:face": 0x10007,
        "2:eye": 0x10008,
        "2:eye_off": 0x10009,
        "2:door": 0x1000A,
        "2:alarm": 0x1000B,
        "2:camera": 0x1000C,
        "2:user": 0x1000D,
        "2:users": 0x1000E,
        "2:password": 0x1000F,
        "2:battery": 0x10010,
        "2:battery_low": 0x10011,
        "2:battery_full": 0x10012,
        "2:charge": 0x10013,
        "2:wifi": 0x10014,
        "2:wifi_off": 0x10015,
        "2:bluetooth": 0x10016,
        "2:signal": 0x10017,
        "2:signal_off": 0x10018,
        "2:cloud": 0x10019,
        "2:sync": 0x1001A,
        "2:clock": 0x1001B,
        "2:calendar": 0x1001C,
        "2:temperature": 0x1001D,
        "2:bell": 0x1001E,
        "2:bell_off": 0x1001F,
        "2:home": 0x10020,
        "2:back": 0x10021,
        "2:forward": 0x10022,
        "2:up": 0x10023,
        "2:down": 0x10024,
        "2:check": 0x10025,
        "2:close": 0x10026,
        "2:plus": 0x10027,
        "2:minus": 0x10028,
        "2:menu": 0x10029,
        "2:more": 0x1002A,
        "2:search": 0x1002B,
        "2:settings": 0x1002C,
        "2:info": 0x1002D,
        "2:help": 0x1002E,
        "2:warning": 0x1002F,
        "2:error": 0x10030,
        "2:power": 0x10031,
        "2:refresh": 0x10032,
        "2:edit": 0x10033,
        "2:trash": 0x10034,
        "2:save": 0x10035,
        "2:play": 0x10036,
        "2:pause": 0x10037,
        "2:stop": 0x10038,
        "2:next": 0x10039,
        "2:previous": 0x1003A,
        "2:volume": 0x1003B,
        "2:mute": 0x1003C,
        "2:music": 0x1003D,
        "2:sun": 0x1003E,
        "2:moon": 0x1003F,
        "2:flashlight": 0x10040,
        "2:download": 0x10041,
        "2:upload": 0x10042,
        "2:folder": 0x10043,
        "2:file": 0x10044,
        "2:star": 0x10045,
        "2:heart": 0x10046,
        "2:qr": 0x10047,
        "2:link": 0x10048,
        "2:mail": 0x10049,
        "3:button": 0x20000,
        "3:button_active": 0x20001,
        "3:button_disabled": 0x20002,
        "3:toggle_on": 0x20003,
        "3:toggle_off": 0x20004,
        "3:checkbox_on": 0x20005,
        "3:checkbox_off": 0x20006,
        "3:radio_on": 0x20007,
        "3:radio_off": 0x20008,
        "3:progress_25": 0x20009,
        "3:progress_50": 0x2000A,
        "3:progress_75": 0x2000B,
        "3:progress_100": 0x2000C,
        "3:pin_dot": 0x2000D,
        "3:pin_empty": 0x2000E,
        "3:divider": 0x2000F,
        "3:slider": 0x20010,
        "3:badge": 0x20011,
        "3:toast": 0x20012,
        "3:nav_bar": 0x20013,
        "4:boot": 0x30000,
        "4:standby": 0x30001,
        "4:locked": 0x30002,
        "4:unlock_success": 0x30003,
        "4:unlock_failed": 0x30004,
        "4:fingerprint": 0x30005,
        "4:card_scan": 0x30006,
        "4:pin_entry": 0x30007,
        "4:admin_pin": 0x30008,
        "4:main_menu": 0x30009,
        "4:settings": 0x3000A,
        "4:enroll_finger": 0x3000B,
        "4:enroll_card": 0x3000C,
        "4:enroll_pin": 0x3000D,
        "4:enroll_success": 0x3000E,
        "4:delete_confirm": 0x3000F,
        "4:low_battery": 0x30010,
        "4:alarm": 0x30011,
        "4:lockout": 0x30012,
        "4:reset_confirm": 0x30013,
        "4:about": 0x30014,
        "4:updating": 0x30015,
        "4:offline": 0x30016,
        "4:language": 0x30017,
    ]
    public static func all()->[Asset] {
        var out:[Asset]=[];for i in 32...126{let ch=Character(UnicodeScalar(i)!);out.append(Asset(id:UInt32(i),name:String(format:"ASCII_%02X",i),category:"ASCII 字库",kind:.glyph,raster:PixelFont.glyph(ch).resized(10,14),advance:12))}
        for cp in CNFont.codepoints {if let r=CNFont.glyph(cp){out.append(Asset(id:0x20000000+cp,name:String(format:"U_%04X",cp),category:"中文常用字库",kind:.glyph,raster:r,advance:24))}}
        for (cat,names) in icons{for n in names{out.append(Asset(id:fixedIDs["2:"+n]!,name:n,category:cat,kind:.icon,raster:icon(n)))}}
        for n in components{out.append(Asset(id:fixedIDs["3:"+n]!,name:n,category:"UI 控件",kind:.component,raster:component(n)))}
        for s in screens{out.append(Asset(id:fixedIDs["4:"+s.0]!,name:s.0,category:"整屏模板",kind:.screen,raster:screen(s.0)))}
        for i in 0..<12{out.append(Asset(id:0x40000+UInt32(i),name:String(format:"boot_%02d",i),category:"开机动画",kind:.animation,raster:bootFrame(i),duration:i==11 ? 700:180))};return out
    }
}

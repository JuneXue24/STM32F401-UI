import Foundation

public extension StudioProject {
    // Optional collection. Installing twice keeps existing IDs and user edits.
    mutating func installDeviceIcons() throws {
        let category = "设备扩展"
        let known = Set(assets.filter { $0.category == category }.map(\.name))
        var batch = self
        for level in 0...4 {
            var cell = Raster(32,32)
            cell.rect(2,9,26,15,.white,2)
            cell.fill(28,13,2,7,.white)
            var bars = Raster(32,32)
            bars.fill(3,27,26,2,.white)
            for i in 0..<level {
                cell.fill(5+i*5,12,4,9,.white)
                bars.fill(4+i*7,22-i*6,4,5+i*6,.white)
            }
            for (name,raster) in [("power_\(25*level)",cell),("link_\(level)",bars)] where !known.contains(name) {
                try batch.add(name:name,category:category,kind:.icon,raster:raster)
            }
        }
        for i in 0..<8 {
            let name = "loading_\(i)"
            guard !known.contains(name) else { continue }
            var ring = Raster(32,32)
            let start = Double(45*i)
            ring.arc(16,16,12,start,start+260,.white,3)
            try batch.add(name:name,category:category,kind:.icon,raster:ring)
        }
        self = batch
    }
}

public extension StudioProject {
    // Paired normal/alert glyphs, separate from the original stable-ID library.
    mutating func installSensorIcons() throws {
        let category = "门锁传感器"
        let known = Set(assets.filter { $0.category == category }.map(\.name))
        var batch = self
        for sensor in ["bolt","contact","tamper","rfid","motor","sensor"] {
            for alert in [false,true] {
                let name = sensor + (alert ? "_alert" : "_ok")
                guard !known.contains(name) else { continue }
                var r = Raster(32,32)
                switch sensor {
                case "bolt":
                    r.rect(2,7,12,18,.white,2)
                    r.rect(13,12,alert ? 4 : 11,8,.white,2)
                    r.line(25,6,25,21,.white,2)
                case "contact":
                    r.rect(4,4,9,22,.white,2)
                    r.rect(alert ? 21 : 15,6,7,13,.white,2)
                    r.fill(7,8,3,3,.white)
                case "tamper":
                    r.poly([(13,2),(24,7),(23,16),(13,27),(3,16),(2,7),(13,2)],.white,2)
                    r.poly([(15,6),(10,13),(16,13),(11,20)],.white,2)
                case "rfid":
                    r.rect(2,10,14,16,.white,2)
                    r.fill(5,14,8,2,.white)
                    for rad in [5,10] { r.arc(15,12,rad,-60,44,.white,2) }
                case "motor":
                    r.rect(3,7,18,16,.white,2)
                    r.fill(21,13,7,4,.white)
                    r.text("M",9,11,1,.white)
                default:
                    for rad in [6,11] { r.arc(13,15,rad,125,235,.white,2) }
                    r.circle(13,15,2,.white,filled:true)
                    r.line(18,3,18,26,.white,2)
                }
                r.fill(19,20,13,12,.clear)
                if alert {
                    r.line(22,22,29,29,.white,2)
                    r.line(29,22,22,29,.white,2)
                } else {
                    r.poly([(20,25),(24,29),(30,22)],.white,2)
                }
                try batch.add(name:name,category:category,kind:.icon,raster:r)
            }
        }
        self=batch
    }
}

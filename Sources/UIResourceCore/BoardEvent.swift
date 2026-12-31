import Foundation

// IDs cross the firmware boundary. Keep them stable when rearranging the UI.
public enum BoardEvent: Int, CaseIterable, Sendable {
    case fingerMatch = 1, fingerRejected = 2, cardAccepted = 3, cardRejected = 4
    case pinAccepted = 5, pinRejected = 6, wifiOnline = 7, wifiOffline = 8
    case voiceStarted = 9, voiceFinished = 10

    private var info: (String,String,String) {
        switch self {
        case .fingerMatch: return ("FINGER_MATCH","指纹匹配","MG200")
        case .fingerRejected: return ("FINGER_REJECTED","指纹未匹配","MG200")
        case .cardAccepted: return ("CARD_ACCEPTED","卡片通过","MFRC522")
        case .cardRejected: return ("CARD_REJECTED","卡片拒绝","MFRC522")
        case .pinAccepted: return ("PIN_ACCEPTED","密码通过","CY8CMBR3116")
        case .pinRejected: return ("PIN_REJECTED","密码拒绝","CY8CMBR3116")
        case .wifiOnline: return ("WIFI_ONLINE","网络已连接","Wi-Fi")
        case .wifiOffline: return ("WIFI_OFFLINE","网络已断开","Wi-Fi")
        case .voiceStarted: return ("VOICE_STARTED","语音开始","NV400F")
        case .voiceFinished: return ("VOICE_FINISHED","语音结束","NV400F")
        }
    }
    public var symbol: String { "UI_SL_" + info.0 }
    public var title: String { info.1 }
    public var module: String { info.2 }
}

public extension StudioProject {
    func eventTarget(_ event: BoardEvent) -> UInt32? {
        eventTargets[event.symbol]
    }

    @discardableResult
    mutating func bindEvent(_ event: BoardEvent, to target: UInt32?) -> Bool {
        guard display == .smartLock, target == nil || sheets.contains(where:{ $0.id == target }) else { return false }
        eventTargets[event.symbol] = target
        return true
    }

    @discardableResult
    mutating func simulateEvent(_ event: BoardEvent, session: inout ControlSession) -> Bool {
        guard display == .smartLock, let target = eventTarget(event),
              sheets.contains(where:{ $0.id == target }) else { return false }
        session = ControlSession()
        selectPage(target)
        return true
    }

    internal func writeEvents(to folder: URL) throws {
        struct Entry: Encodable {
            let id: Int
            let symbol, module, title: String
            let target: UInt32?
        }
        let entries = BoardEvent.allCases.map {
            Entry(id:$0.rawValue,symbol:$0.symbol,module:$0.module,title:$0.title,target:eventTarget($0))
        }
        var header = "#ifndef UI_SL_EVENTS_H\n#define UI_SL_EVENTS_H\n"
        var map = "static uint32_t sl_event_target(unsigned event) {\n    switch(event) {\n"
        for item in entries {
            header += "#define \(item.symbol) \(item.id)u\n"
            if let id = item.target {
                guard sheets.contains(where:{ $0.id == id }) else { throw ProjectError.invalid }
                map += "    case \(item.symbol): return \(id)u;\n"
            }
        }
        header += "#endif\n"
        map += "    default: return 0;\n    }\n}\n"
        try header.write(to:folder.appendingPathComponent("ui_sl_events.h"),atomically:true,encoding:.utf8)
        try map.write(to:folder.appendingPathComponent("ui_sl_events.inc"),atomically:true,encoding:.utf8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(entries).write(to:folder.appendingPathComponent("events.json"))
    }
}

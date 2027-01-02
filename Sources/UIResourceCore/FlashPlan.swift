import Foundation

public struct FlashGap: Encodable, Sendable, Equatable {
    public let start, endExclusive, bytes, sectors: Int

    fileprivate init(_ start:Int, _ end:Int) {
        self.start = start
        endExclusive = end
        bytes = end - start
        sectors = bytes / FlashReport.sector
    }
}

public enum FlashPlan {
    /// Candidate whole sectors only. Contents outside declared reservations are unknown.
    public static func gaps(from base:Int, avoiding regions:[FlashReservation]) -> [FlashGap] {
        guard (0..<FlashReport.capacity).contains(base) else { return [] }
        let unit = FlashReport.sector
        func aligned(_ n:Int) -> Int { (n+unit-1)/unit*unit }
        var cursor = aligned(base)
        var gaps = [FlashGap]()
        for item in regions.sorted(by:{ $0.start < $1.start }) {
            let stop = item.start / unit * unit
            if cursor < stop { gaps.append(FlashGap(cursor,stop)) }
            cursor = max(cursor,aligned(item.endExclusive))
        }
        if cursor < FlashReport.capacity { gaps.append(FlashGap(cursor,FlashReport.capacity)) }
        return gaps
    }

    public static func capacity(at base:Int, avoiding regions:[FlashReservation]) -> Int {
        guard let first = gaps(from:base,avoiding:regions).first, first.start == base else { return 0 }
        return first.bytes
    }

    public static func firstFit(from base:Int, bytes:Int, avoiding regions:[FlashReservation]) -> Int? {
        guard bytes > 0 else { return nil }
        return gaps(from:base,avoiding:regions).first { $0.bytes >= bytes }?.start
    }
}

extension FlashReservation: Decodable {
    public init(from decoder:Decoder) throws {
        let values = try decoder.container(keyedBy:CodingKeys.self)
        let a = try values.decode(Int.self,forKey:.start)
        let b = try values.decode(Int.self,forKey:.endExclusive)
        try self.init(start:String(a,radix:16),end:String(b,radix:16))
    }
}

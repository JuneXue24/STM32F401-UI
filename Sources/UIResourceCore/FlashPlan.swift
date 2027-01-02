import Foundation

public enum FlashPlan {
    /// Whole sectors starting at base, stopping before the first reserved byte.
    public static func capacity(at base:Int, avoiding regions:[FlashReservation]) -> Int {
        guard base >= 0, base < FlashReport.capacity, base % FlashReport.sector == 0 else { return 0 }
        let end = regions.filter { $0.endExclusive > base }.map(\.start).min() ?? FlashReport.capacity
        return max(0,end-base) / FlashReport.sector * FlashReport.sector
    }

    /// Scan forward only. Never move into an unregistered gap below the requested base.
    public static func firstFit(from base:Int, bytes:Int, avoiding regions:[FlashReservation]) -> Int? {
        guard (0..<FlashReport.capacity).contains(base), (1...FlashReport.capacity).contains(bytes) else { return nil }
        let unit = FlashReport.sector
        func aligned(_ n:Int) -> Int { (n+unit-1)/unit*unit }
        var candidate = aligned(base)
        let span = aligned(bytes)
        for item in regions.sorted(by:{ $0.start < $1.start }) {
            if candidate+span <= item.start { break }
            candidate = max(candidate,aligned(item.endExclusive))
        }
        return candidate+span <= FlashReport.capacity ? candidate : nil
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

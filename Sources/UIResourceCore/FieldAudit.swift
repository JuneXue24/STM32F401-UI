public struct FieldReview: Identifiable, Sendable {
    public let pageID: UInt32
    public let title: String
    public let slot: Int
    public let field: LiveField
    public let messages: [String]
    public let expansion: LiveField?
    public var id: String { "\(pageID)-\(slot)" }
}

public struct FieldAudit: Sendable {
    public let rows: [FieldReview]
    public let expandedProject: StudioProject
    public var issueCount: Int { rows.filter { !$0.messages.isEmpty }.count }
    public var expansionCount: Int { rows.filter { $0.expansion != nil }.count }
}

extension LiveField {
    func overlap(with other: LiveField) -> (width:Int,height:Int)? {
        let w = min(x+width,other.x+other.width) - max(x,other.x)
        let h = min(y+height,other.y+other.height) - max(y,other.y)
        return w > 0 && h > 0 ? (w,h) : nil
    }
}

public extension StudioProject {
    func auditFields(values: PreviewValues) -> FieldAudit {
        let catalog = assets
        let fits = LiveField.titles.indices.map { values.fieldFit($0,assets:catalog) }
        var result = self
        var rows = [FieldReview]()
        for sheet in sheets {
            let boxes = sheet.content.fields
            let enabled = boxes.indices.filter { boxes[$0].enabled }
            var proposed = boxes
            var reasons = Array(repeating:[String](),count:boxes.count)
            var changes = Set<Int>()
            for i in enabled {
                let fit = fits[i]
                if let problem = fit.problem {
                    reasons[i].append(problem)
                    continue
                }
                guard fit.width > boxes[i].width || fit.height > boxes[i].height else { continue }
                let size = "\(fit.width)×\(fit.height) px"
                guard fit.width <= display.width, fit.height <= display.height else {
                    reasons[i].append("需要 \(size)，超出屏幕")
                    continue
                }
                reasons[i].append("至少需要 \(size)")
                proposed[i].width = max(boxes[i].width,fit.width)
                proposed[i].height = max(boxes[i].height,fit.height)
                proposed[i].x = min(boxes[i].x,display.width-proposed[i].width)
                proposed[i].y = min(boxes[i].y,display.height-proposed[i].height)
                changes.insert(i)
            }
            // Compare the complete proposal before accepting any edit. Every
            // proposed box contains its original, even at the display edge.
            var updated = sheet.content
            for i in enabled {
                var blocked = false
                for j in enabled where i != j {
                    let peer = LiveField.titles[j]
                    if let area = boxes[i].overlap(with:boxes[j]) {
                        reasons[i].append("与\(peer)重叠 \(area.width)×\(area.height) px")
                        blocked = true
                    } else if changes.contains(i), proposed[i].overlap(with:proposed[j]) != nil {
                        reasons[i].append("扩展后与\(peer)冲突")
                        blocked = true
                    }
                }
                let expansion = changes.contains(i) && !blocked ? proposed[i] : nil
                if let expansion { updated.fields[i] = expansion }
                rows.append(FieldReview(pageID:sheet.id,title:sheet.title,slot:i,field:boxes[i],
                                        messages:reasons[i],expansion:expansion))
            }
            if !changes.isEmpty {
                result.selectPage(sheet.id)
                result.page = updated
            }
        }
        result.selectPage(active)
        return FieldAudit(rows:rows,expandedProject:result)
    }
}

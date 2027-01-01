import Foundation

public struct FieldReview: Identifiable, Sendable, Encodable {
    public let pageID: UInt32
    public let title: String
    public let slot: Int
    public let field: LiveField
    public let rgb565: UInt16?
    public let requiredWidth, requiredHeight: Int?
    public let messages: [String]
    public let expansion: LiveField?
    public var id: String { "\(pageID)-\(slot)" }
}

public struct FieldAudit: Sendable {
    public let labelSampleCount: Int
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
    func auditFields(values input: PreviewValues) -> FieldAudit {
        let values = previewValues(input)
        let catalog = assets
        let fits = LiveField.titles.indices.map { values.fieldFit($0,assets:catalog) }
        let labels = values.labels.count > 1 ? values.labelFits(assets:catalog) : []
        var result = self
        var rows = [FieldReview]()
        for sheet in sheets {
            let boxes = sheet.content.fields
            let palette = sheet.content.palette
            let enabled = boxes.indices.filter { boxes[$0].enabled }
            var proposed = boxes
            var reasons = Array(repeating:[String](),count:boxes.count)
            var changes = Set<Int>()
            for i in enabled {
                guard palette.indices.contains(boxes[i].color), boxes[i].color != 0 else {
                    reasons[i].append("无效的字段颜色")
                    continue
                }
                let fit = fits[i]
                if let problem = fit.problem {
                    reasons[i].append(problem)
                    continue
                }
                guard fit.width > boxes[i].width || fit.height > boxes[i].height else { continue }
                if i == 3 && !labels.isEmpty {
                    let indices = labels.indices.filter { labels[$0].width > boxes[i].width || labels[$0].height > boxes[i].height }
                    reasons[i].append("超出字段框的样例序号 " + indices.map { String($0+1) }.joined(separator:"、"))
                }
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
                                        rgb565:palette.indices.contains(boxes[i].color) ? palette[boxes[i].color].rgb565 : nil,
                                        requiredWidth:fits[i].problem == nil ? fits[i].width : nil,
                                        requiredHeight:fits[i].problem == nil ? fits[i].height : nil,
                                        messages:reasons[i],expansion:expansion))
            }
            if !changes.isEmpty {
                result.selectPage(sheet.id)
                result.page = updated
            }
        }
        result.selectPage(active)
        return FieldAudit(labelSampleCount:values.labels.count,rows:rows,expandedProject:result)
    }
}

public extension FieldAudit {
    private struct Report: Encodable {
        let version = 1
        let screenWidth, screenHeight, pageCount, fieldCount, issueCount, expansionCount: Int
        let labelFontSlot: Int?
        let labelSampleCount: Int
        let scope = ["全天时间","0–100% 电量","0–12 位密码","动态文本样例"]
        let fields: [FieldReview]
    }

    func reportData() throws -> Data {
        let panel = expandedProject.display
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(Report(screenWidth:panel.width,screenHeight:panel.height,
                                         pageCount:expandedProject.sheets.count,fieldCount:rows.count,
                                         issueCount:issueCount,expansionCount:expansionCount,labelFontSlot:expandedProject.labelFontSlot,labelSampleCount:labelSampleCount,fields:rows))
    }
}

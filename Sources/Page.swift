import CoreGraphics

struct GrayImage {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    init(_ image: CGImage, limit: Int) {
        let scale = min(1, Double(limit) / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * scale))
        let h = max(1, Int(Double(image.height) * scale))
        var data = [UInt8](repeating: 0, count: w * h)
        data.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
            context?.interpolationQuality = .medium
            context?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        width = w
        height = h
        pixels = data
    }

    func changed(from previous: GrayImage) -> Bool {
        guard width == previous.width, height == previous.height else { return true }
        var changes = 0
        for i in pixels.indices where abs(Int(pixels[i]) - Int(previous.pixels[i])) > 16 {
            changes += 1
            if changes > pixels.count / 100 { return true }
        }
        return false
    }
}

struct Page {
    private let image: GrayImage
    private let width: CGFloat
    private let height: CGFloat

    init(_ page: CGImage) {
        image = GrayImage(page, limit: 1800)
        width = CGFloat(page.width)
        height = CGFloat(page.height)
    }

    func ordered(_ bubbles: [Bubble]) -> [Bubble] {
        let visible = bubbles.filter { bubble in
            let line = bubble.lines.last!.box
            let complete = bubble.text.last.map { ".!?…".contains($0) } ?? false
            let clearance = line.height * (complete ? 0.5 : 1.5)
            return height - line.maxY > clearance && bubble.box.minY > 1
        }
        let breaks = rowBreaks()
        return zip([0] + breaks, breaks + [height]).flatMap { start, end -> [Bubble] in
            let row = visible.filter { $0.box.midY >= start && $0.box.midY < end }
            guard !row.isEmpty else { return [] }
            let rect = CGRect(x: 0, y: start, width: width, height: end - start)
            let cropped = end == height && rect.height < height * 0.42 && !hasBottomEdge()
            return panels(story(in: row), in: rect, cropped: cropped)
        }
    }

    private func story(in row: [Bubble]) -> [Bubble] {
        let nutrition = ["energy", "vitamins", "calcium", "carbs", "fat", "protein", "calories", "sodium", "iron"]
        let labels = row.filter { nutrition.contains($0.key) }
        let list = row.first { $0.lines.first?.text.lowercased().hasPrefix("ingredients") == true }
        guard labels.count >= 3 || list != nil else { return row }
        return row.filter { bubble in
            if let list, bubble.box.minY >= list.box.minY - 1,
                abs(bubble.box.minX - list.box.minX) < list.box.width * 0.3
            {
                return false
            }
            if bubble.lines.count == 1 && !bubble.text.contains(where: { ".!?…".contains($0) }) { return false }
            return !nutrition.contains(bubble.key)
        }
    }

    private func ink(_ y: Int, below threshold: UInt8) -> Int {
        let start = y * image.width
        return image.pixels[start..<(start + image.width)].count { $0 < threshold }
    }

    private func hasBottomEdge() -> Bool {
        let start = max(0, image.height - image.height / 12)
        return (start..<image.height).contains { ink($0, below: 95) * 3 > image.width }
    }

    private func rowBreaks() -> [CGFloat] {
        var cuts = [CGFloat]()
        var white = 0
        for y in 0..<image.height {
            if ink(y, below: 226) * 30 <= image.width {
                white += 1
                continue
            }
            defer { white = 0 }
            let top = y - white
            guard white >= 4, top >= 3, y + 3 <= image.height else { continue }
            let above = (top - 3..<top).contains { ink($0, below: 95) * 3 > image.width }
            let below = (y..<y + 3).contains { ink($0, below: 95) * 3 > image.width }
            if above && below { cuts.append(CGFloat(y - white / 2) * height / CGFloat(image.height)) }
        }
        return cuts
    }

    private func panels(_ bubbles: [Bubble], in rect: CGRect, cropped: Bool = false) -> [Bubble] {
        guard bubbles.count > 1 else { return bubbles }
        for horizontal in [true, false] {
            if let cut = gutter(in: rect, horizontal: horizontal, between: bubbles) {
                let first = bubbles.filter { horizontal ? $0.box.midY < cut : $0.box.midX > cut }
                let second = bubbles.filter { horizontal ? $0.box.midY >= cut : $0.box.midX <= cut }
                let (a, b) = rect.divided(
                    atDistance: horizontal ? cut - rect.minY : rect.maxX - cut,
                    from: horizontal ? .minYEdge : .maxXEdge)
                if cropped && !horizontal {
                    return panels(first, in: a)
                }
                return panels(first, in: a) + panels(second, in: b)
            }
        }
        return Self.rows(bubbles)
    }

    private func gutter(in rect: CGRect, horizontal: Bool, between bubbles: [Bubble]) -> CGFloat? {
        let scale = CGFloat(horizontal ? image.height : image.width) / (horizontal ? height : width)
        let across = CGFloat(horizontal ? image.width : image.height) / (horizontal ? width : height)
        let start = Int(((horizontal ? rect.minX : rect.minY) * across).rounded())
        let end = Int(((horizontal ? rect.maxX : rect.maxY) * across).rounded())
        let boxes = bubbles.map(\.box)
        let lower = boxes.map { horizontal ? $0.maxY : $0.maxX }.min()!
        let upper = boxes.map { horizontal ? $0.minY : $0.minX }.max()!
        guard upper > lower, end > start else { return nil }
        var run = 0
        for i in Int(lower * scale)..<Int(upper * scale) {
            var ink = 0
            for j in start..<end {
                let offset = horizontal ? i * image.width + j : j * image.width + i
                if image.pixels[offset] < 226 { ink += 1 }
                if ink * 30 > end - start { break }
            }
            run = ink * 30 <= end - start ? run + 1 : 0
            if run >= 2 {
                let position = CGFloat(i) / scale
                if position > lower
                    && !boxes.contains(where: {
                        horizontal ? ($0.minY...$0.maxY).contains(position) : ($0.minX...$0.maxX).contains(position)
                    })
                {
                    return position
                }
            }
        }
        return nil
    }

    private static func rows(_ bubbles: [Bubble]) -> [Bubble] {
        var remaining = bubbles.sorted { $0.box.minY < $1.box.minY }
        var result: [Bubble] = []
        while let top = remaining.first {
            var edge = top.box.maxY
            let row = remaining.prefix { bubble in
                guard bubble.box.minY < edge else { return false }
                edge = max(edge, bubble.box.maxY)
                return true
            }
            result += row.sorted { $0.box.midX > $1.box.midX }
            remaining.removeFirst(row.count)
        }
        return result
    }
}

struct ReadingHistory {
    private var spoken: [Bubble] = []

    mutating func finish(_ bubble: Bubble) {
        spoken.append(bubble)
    }

    mutating func unread(_ bubbles: [Bubble]) -> [Bubble] {
        var matches: [Bubble] = []
        var new: [Bubble] = []
        for bubble in bubbles {
            let key = bubble.key
            let index = spoken.firstIndex { previous in
                let margin = max(previous.box.width, bubble.box.width) * 0.45
                guard abs(bubble.box.midX - previous.box.midX) < margin else { return false }
                if previous.key == key { return true }
                return bubble.box.minY < bubble.lines[0].box.height * 1.6 && previous.key.hasSuffix(key)
            }
            if let index {
                spoken.remove(at: index)
                matches.append(bubble)
            } else {
                new.append(bubble)
            }
        }
        spoken = matches
        return new
    }
}

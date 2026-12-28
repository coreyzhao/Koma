import Vision

struct Line {
    let text: String
    let box: CGRect

    func overlaps(_ other: Line) -> Bool {
        box.contains(CGPoint(x: other.box.midX, y: other.box.midY))
            || other.box.contains(CGPoint(x: box.midX, y: box.midY))
    }
}

struct Bubble {
    let lines: [Line]
    let box: CGRect
    let text: String
    let lineStarts: [Int]

    private static let dictionary = try? Data(
        contentsOf: URL(fileURLWithPath: "/usr/share/dict/words"), options: .mappedIfSafe)

    private static func joinsWord(_ left: String, _ right: String) -> Bool {
        guard let prefix = left.dropLast().split(whereSeparator: { !$0.isLetter }).last else { return false }
        let suffix = right.prefix(while: \.isLetter)
        guard !suffix.isEmpty else { return false }
        let word = (prefix + suffix).lowercased()
        if known(word) { return true }
        guard word.hasSuffix("s"), !known(String(suffix.dropLast())) else { return false }
        return known(String(word.dropLast()))
    }

    static func known(_ word: String) -> Bool {
        dictionary?.range(of: Data("\n\(word.lowercased())\n".utf8)) != nil
    }

    init(_ lines: [Line]) {
        precondition(!lines.isEmpty)
        self.lines = lines
        box = lines.reduce(CGRect.null) { $0.union($1.box) }
        var starts: [Int] = []
        var phrase = ""
        for line in lines {
            if phrase.hasSuffix("-") {
                if Self.joinsWord(phrase, line.text) { phrase.removeLast() }
            } else if !phrase.isEmpty {
                phrase += " "
            }
            starts.append(phrase.utf16.count)
            phrase += line.text
        }
        lineStarts = starts
        text = phrase
    }

    var key: String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    func line(at location: Int) -> CGRect {
        let index = lineStarts.lastIndex { $0 <= location } ?? 0
        return lines[index].box
    }
}

enum Dialogue {
    static func isDialogue(_ text: String) -> Bool {
        let letters = text.filter(\.isLetter)
        if letters.count == 1 {
            return text.hasSuffix("-")
                || (["A", "I", "O"].contains(letters.uppercased()) && !text.contains(where: \.isNumber))
        }
        guard letters.count >= 2, letters.count * 3 >= text.count else { return false }
        let lower = text.lowercased()
        if lower.contains(/^(chapter|chap\.|ch\.)\s*\d+\b/) { return false }
        let navigation = ["next chapter", "previous chapter", "next page", "previous page", "back to top"]
        return !navigation.contains(lower) && !lower.contains("://") && !lower.contains("www.")
    }

    private static func readingSize(_ image: CGImage) -> CGImage {
        let targetWidth = image.width < 800 ? 1200.0 : 1500.0
        let scale = min(2, max(1.4, targetWidth / Double(image.width)), 2800 / Double(max(image.width, image.height)))
        guard scale > 1.05 else { return image }
        let w = Int(Double(image.width) * scale)
        let h = Int(Double(image.height) * scale)
        guard
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage() ?? image
    }

    static func recognize(_ image: CGImage) throws -> [Line] {
        var lines = try scan(image, in: image)
        let w = image.width
        let h = image.height
        var extra = [Line]()
        let horizontal = h > w * 3 / 4
        let length = horizontal ? h : w
        let extent = length / 2 + min(26, length / 12)
        if length > 800 {
            for start in [0, length - extent] {
                let rect =
                    horizontal
                    ? CGRect(x: 0, y: start, width: w, height: extent)
                    : CGRect(x: start, y: 0, width: extent, height: h)
                guard let strip = image.cropping(to: rect) else { continue }
                let local = try scan(strip, in: strip)
                for line in local {
                    let axisMin = horizontal ? line.box.minY : line.box.minX
                    let axisMax = horizontal ? line.box.maxY : line.box.maxX
                    if (start > 0 && axisMin < 4) || (start == 0 && axisMax > CGFloat(extent - 4)) { continue }
                    extra.append(Line(text: line.text, box: line.box.offsetBy(dx: rect.minX, dy: rect.minY)))
                }
            }
        }
        if w < 1280 || lines.isEmpty {
            let larger = readingSize(image)
            if larger.width > w { extra += try scan(larger, in: image) }
        }
        for line in extra {
            if let index = lines.firstIndex(where: { $0.overlaps(line) }) {
                let current = lines[index]
                if current.text != line.text && line.text.allSatisfy(\.isLetter)
                    && line.text.count == current.text.count && !Bubble.known(current.text) && Bubble.known(line.text)
                {
                    lines[index] = line
                }
            } else {
                lines.append(line)
            }
        }
        return lines
    }

    private static func scan(_ frame: CGImage, in image: CGImage) throws -> [Line] {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.004
        try VNImageRequestHandler(cgImage: frame).perform([request])
        return (request.results ?? []).compactMap { observation in
            let choices = observation.topCandidates(3).filter { $0.confidence >= 0.45 }
            guard
                let candidate = choices.first(where: { $0.string.allSatisfy { !$0.isLetter || $0.isASCII } })
                    ?? choices.first
            else { return nil }
            var text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.first?.isNumber == true && text.hasSuffix("-") && text.count == 2,
                let alternate = choices.first(where: { $0.string.first?.isLetter == true && $0.string.hasSuffix("-") })
            {
                text = alternate.string
            }
            if text.wholeMatch(of: /[.…]+[1l]/) != nil {
                text = String(text.dropLast()) + "I"
            }
            let bounds = observation.boundingBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard isDialogue(text), !bounds.isEmpty else { return nil }
            var box = VNImageRectForNormalizedRect(bounds, image.width, image.height)
            box.origin.y = CGFloat(image.height) - box.maxY
            return Line(text: text, box: box)
        }
    }

    static func group(_ lines: [Line]) -> [Bubble] {
        var stacks: [[Line]] = []
        for line in lines.sorted(by: { $0.box.minY < $1.box.minY }) {
            let candidates = stacks.indices.filter { index in
                let last = stacks[index].last!.box
                let height = max(last.height, line.box.height)
                let gap = line.box.minY - last.maxY
                let offset = abs(line.box.midX - last.midX)
                return gap >= -height * 0.42 && gap < height * 0.80
                    && min(last.height, line.box.height) > height * 0.40
                    && offset < max(height * 0.95, max(last.width, line.box.width) * 0.4)
            }
            let closest = candidates.min {
                abs(stacks[$0].last!.box.midX - line.box.midX) < abs(stacks[$1].last!.box.midX - line.box.midX)
            }
            if let closest {
                stacks[closest].append(line)
            } else {
                stacks.append([line])
            }
        }
        return stacks.compactMap { stack in
            if stack.count == 1 && stack[0].text.count == 2 && stack[0].text.hasSuffix("-") { return nil }
            let bubble = Bubble(stack)
            return isSoundEffect(bubble) ? nil : bubble
        }
    }

    private static let sounds: Set<Substring> = [
        "achoo", "bam", "bark", "bzz", "clang", "clank", "clink", "crash", "creak", "gulp", "hiss",
        "gori", "gor", "grind", "pon", "zui", "kun", "meow", "oof", "pow", "rustle", "slam", "sniff", "snort", "splat",
        "swoosh", "thud", "thump",
        "tick", "tock", "wham", "whoosh", "woof", "zap",
    ]

    private static func isSoundEffect(_ bubble: Bubble) -> Bool {
        let words = bubble.text.lowercased().split { !$0.isLetter }
        guard let first = words.first, words.count <= 4 else { return false }
        if words.count == 1 && bubble.text.hasPrefix("(") && !bubble.text.hasSuffix(")") && first.count <= 7 {
            return true
        }
        if words.count > 1 {
            if first.count <= 5 && words.count <= 3 && bubble.text.contains("(") && !bubble.text.hasPrefix("(") {
                return true
            }
            if words.count == 2 && ["pon", "gori", "zui"].contains(first) && words[1].count <= 5 { return true }
            guard words.allSatisfy({ $0.count <= 6 }) else { return false }
            return words.allSatisfy(sounds.contains)
                || (bubble.text.contains("(") && words.last.map(sounds.contains) == true
                    && bubble.text.contains(where: { "=<>".contains($0) }))
        }
        if sounds.contains(first) || first.wholeMatch(of: /(?:g+r{2,}|[gkh]+[wr][aeiou]+[hk]+|b+z{2,}|s{3,})/) != nil {
            return true
        }
        return first.count <= 4 && bubble.text.contains(where: { "><=".contains($0) })
    }
}

import Vision

struct Line {
    let text: String
    let box: CGRect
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
        let entry = "\n" + (prefix + suffix).lowercased() + "\n"
        return dictionary?.range(of: Data(entry.utf8)) != nil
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
            return ["A", "I", "O"].contains(letters.uppercased()) && !text.contains(where: \.isNumber)
        }
        guard letters.count >= 2, letters.count * 3 >= text.count else { return false }
        let lower = text.lowercased()
        let navigation = ["next chapter", "previous chapter", "next page", "previous page", "back to top"]
        return !navigation.contains(lower) && !lower.contains("://") && !lower.contains("www.")
    }

    private static func readingSize(_ image: CGImage) -> CGImage {
        let scale = min(2, max(1.4, 1200 / Double(image.width)), 2800 / Double(max(image.width, image.height)))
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
        let lines = try scan(image, coordinates: image)
        guard lines.isEmpty || lines.contains(where: { $0.box.height < 22 }) else { return lines }
        let larger = readingSize(image)
        guard larger.width > image.width else { return lines }
        let additional = try scan(larger, coordinates: image)
        if lines.isEmpty { return additional }
        return lines
            + additional.filter { extra in
                let center = CGPoint(x: extra.box.midX, y: extra.box.midY)
                guard
                    !lines.contains(where: {
                        $0.box.contains(center) || extra.box.contains(CGPoint(x: $0.box.midX, y: $0.box.midY))
                    })
                else { return false }
                return lines.contains { line in
                    let h = max(line.box.height, extra.box.height)
                    return abs(line.box.midX - extra.box.midX) < max(h, line.box.width * 0.4)
                        && abs(line.box.midY - extra.box.midY) < 1.85 * h
                }
            }
    }

    private static func scan(_ frame: CGImage, coordinates image: CGImage) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.004
        try VNImageRequestHandler(cgImage: frame).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.45 else {
                return nil
            }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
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
        return stacks.map(Bubble.init).filter { !isSoundEffect($0) }
    }

    private static let sounds: Set<Substring> = [
        "achoo", "bam", "bark", "bzz", "clang", "clank", "clink", "crash", "creak", "gulp", "hiss",
        "kun", "meow", "oof", "pow", "rustle", "slam", "sniff", "snort", "splat", "swoosh", "thud", "thump",
        "tick", "tock", "wham", "whoosh", "woof", "zap",
    ]

    private static func isSoundEffect(_ bubble: Bubble) -> Bool {
        let words = bubble.text.lowercased().split { !$0.isLetter }
        guard let first = words.first, words.count <= 4 else { return false }
        if words.count > 1 {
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

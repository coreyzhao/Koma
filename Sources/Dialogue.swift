import Vision

struct Line {
    let text: String
    let box: CGRect
}

struct Bubble {
    let lines: [Line]
    let box: CGRect
    let text: String
    private let lineStarts: [Int]

    init(_ lines: [Line]) {
        precondition(!lines.isEmpty)
        self.lines = lines
        box = lines.reduce(CGRect.null) { $0.union($1.box) }
        var starts: [Int] = []
        var phrase = ""
        for line in lines {
            if phrase.hasSuffix("-") {
                phrase.removeLast()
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
        guard letters.count >= 2 || ["A", "I", "O"].contains(letters.uppercased()),
            letters.count * 3 >= text.count
        else { return false }
        let lower = text.lowercased()
        let navigation = ["next chapter", "previous chapter", "next page", "previous page", "back to top"]
        return !navigation.contains(lower) && !lower.contains("://") && !lower.contains("www.")
    }

    static func recognize(_ image: CGImage) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.006
        try VNImageRequestHandler(cgImage: image).perform([request])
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
        return stacks.map(Bubble.init)
    }
}

import Foundation
import ImageIO

let file = URL(fileURLWithPath: "Resources/Moon.png")
let source = CGImageSourceCreateWithURL(file as CFURL, nil)!
let page = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let lines = try Dialogue.recognize(page)
let bubbles = Dialogue.group(lines)
let phrases = ["HEY, WAIT UP!", "DID THAT CAT JUST TALK?", "I NEED A LIFT.", "WHERE TO?", "THE MOON, PLEASE."]
precondition(Set(bubbles.map(\.text)) == Set(phrases), "\(bubbles.map(\.text))")
let greeting = bubbles.first { $0.text == phrases[0] }!
precondition(greeting.line(at: 5) == greeting.lines[1].box)
print("Recognized five speech bubbles")

let ordered = Page(page).ordered(bubbles)
precondition(ordered.map(\.text) == phrases)
let top = page.cropping(to: CGRect(x: 0, y: 0, width: 1024, height: 689))!
let next = page.cropping(to: CGRect(x: 0, y: 80, width: 1024, height: 900))!
let firstView = Page(top).ordered(Dialogue.group(try Dialogue.recognize(top)))
let secondView = Page(next).ordered(Dialogue.group(try Dialogue.recognize(next)))
precondition(firstView.map(\.text) == Array(phrases.prefix(2)), "\(firstView.map(\.text))")
var history = ReadingHistory()
for bubble in firstView { history.finish(bubble) }
let unread = history.unread(secondView)
precondition(unread.map(\.text) == Array(phrases[2...3]), "\(unread.map(\.text))")
precondition(!GrayImage(top, limit: 96).changed(from: GrayImage(top, limit: 96)))
print("Read from right to left and skipped the overlap after scrolling")

let thumbnailOptions =
    [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: 488,
    ] as CFDictionary
let small = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions)!
let compact = Page(small).ordered(Dialogue.group(try Dialogue.recognize(small)))
precondition(compact.map(\.text) == phrases, "\(compact.map(\.text))")
precondition(!Dialogue.isDialogue("Next chapter"))
precondition(!Dialogue.isDialogue("www.example.com"))
precondition(!Dialogue.isDialogue("23"))
precondition(Dialogue.isDialogue("Wait!"))
let fragment = Bubble([Line(text: "ONE MORE", box: CGRect(x: 30, y: 640, width: 80, height: 20))])
precondition(Page(top).ordered([fragment]).isEmpty)
let repeated = Bubble([Line(text: phrases[0], box: CGRect(x: 50, y: 120, width: 130, height: 32))])
let newBubble = history.unread([greeting, repeated])
precondition(newBubble.count == 1 && newBubble[0].box == repeated.box)
print("Handled small text, navigation, clipped lines and repeated phrases")

let single = CGRect(x: 10, y: 10, width: 90, height: 20)
for effect in ["GRRR...", "GWEH!", "KUN? 7 > KUN = (SNIFF)", "BZZZZ", "THUD!", "CLINK CLINK"] {
    precondition(Dialogue.group([Line(text: effect, box: single)]).isEmpty, effect)
}
for phrase in ["Wait!", "No!", "Hurry!", "I heard a thud.", "Ken-kun!", "What a crash!"] {
    precondition(Dialogue.group([Line(text: phrase, box: single)]).count == 1, phrase)
}
precondition(Dialogue.isDialogue("...A"))
let panelContext = CGContext(
    data: nil, width: 900, height: 1150, bitsPerComponent: 8, bytesPerRow: 900,
    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
)!
panelContext.setFillColor(gray: 1, alpha: 1)
panelContext.fill(CGRect(x: 377, y: 0, width: 4, height: 1150))
let boxes = [
    Line(text: "Top right", box: single.offsetBy(dx: 620, dy: 90)),
    Line(text: "Lower right", box: single.offsetBy(dx: 480, dy: 360)),
    Line(text: "Top left", box: single.offsetBy(dx: 250, dy: 95)),
]
let panels = Page(panelContext.makeImage()!)
let sorted = panels.ordered(Dialogue.group(boxes))
precondition(sorted.map(\.text) == boxes.map(\.text))
print("Kept short replies, skipped effects and followed a narrow panel gutter")

let splitWord = Bubble([Line(text: "INTER-", box: single), Line(text: "ESTING.", box: single)])
precondition(splitWord.text == "INTERESTING.")
let compound = Bubble([Line(text: "LONG-", box: single), Line(text: "EARS!", box: single)])
precondition(compound.text == "LONG-EARS!")

let stammer = [Line(text: "S-", box: single), Line(text: "SAY...", box: single.offsetBy(dx: 0, dy: 24))]
precondition(Dialogue.isDialogue("S-"))
precondition(Dialogue.group(stammer).map(\.text) == ["S-SAY..."])
let plural = Bubble([Line(text: "MON-", box: single), Line(text: "STERS,", box: single)])
precondition(plural.text == "MONSTERS,")
precondition(!Dialogue.isDialogue("Chapter 21: The End"))
for noise in ["GORI (GRIND)", "PON (PAT)", "ZUI (LOOM)"] {
    precondition(Dialogue.group([Line(text: noise, box: single)]).isEmpty)
}
let chart = ["VITAMINS", "IRON", "ENERGY", "Ingredients", "IT'S READY!"].enumerated().map { index, text in
    Bubble([Line(text: text, box: single.offsetBy(dx: CGFloat(100 * index), dy: 50))])
}
precondition(panels.ordered(chart).map(\.text) == ["IT'S READY!"])
let exchange = [
    Bubble([Line(text: "First", box: CGRect(x: 700, y: 110, width: 80, height: 50))]),
    Bubble([Line(text: "Still speaking", box: CGRect(x: 600, y: 175, width: 135, height: 90))]),
    Bubble([Line(text: "Reply", box: CGRect(x: 430, y: 120, width: 70, height: 120))]),
]
precondition(panels.ordered(exchange).map(\.text) == exchange.map(\.text))
print("Preserved stammers, joined split words and excluded labels and chapter footers")

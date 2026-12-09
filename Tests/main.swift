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

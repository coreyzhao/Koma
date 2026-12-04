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

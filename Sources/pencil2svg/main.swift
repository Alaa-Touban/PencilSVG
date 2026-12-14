import Foundation
import PencilKit
import PencilSVG

let usage = """
Usage: pencil2svg <input> [-o output.svg] [--background color] [--padding points] [--tolerance points]

Converts PKDrawing.dataRepresentation() data to SVG.
Use - to read from standard input. Without -o, the SVG goes to standard output.

"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("pencil2svg: \(message)\n".utf8))
    exit(1)
}

var input: String?, output: String?
var options = SVGOptions()
var arguments = Array(CommandLine.arguments.dropFirst())

func value(for flag: String) -> String {
    guard !arguments.isEmpty else { fail("\(flag) needs a value") }
    return arguments.removeFirst()
}
func number(for flag: String) -> CGFloat {
    let text = value(for: flag)
    guard let number = Double(text), number.isFinite, number >= 0 else { fail("\(flag) needs a number, not \"\(text)\"") }
    return CGFloat(number)
}

while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "-h", "--help":
        print(usage, terminator: "")
        exit(0)
    case "-o", "--output": output = value(for: argument)
    case "--background": options.background = value(for: argument)
    case "--padding": options.padding = number(for: argument)
    case "--tolerance": options.tolerance = number(for: argument)
    case _ where argument.hasPrefix("-") && argument != "-": fail("unknown option \(argument)")
    default:
        guard input == nil else { fail("only one input at a time") }
        input = argument
    }
}

guard let input else {
    FileHandle.standardError.write(Data(usage.utf8))
    exit(1)
}

let data: Data
do {
    data = input == "-" ? FileHandle.standardInput.readDataToEndOfFile() : try Data(contentsOf: URL(fileURLWithPath: input))
} catch {
    fail("can't read \(input): \(error.localizedDescription)")
}
guard let drawing = try? PKDrawing(data: data) else { fail("\(input) is not PencilKit drawing data") }

let svg = Data(drawing.svg(options: options).utf8)
if let output {
    do { try svg.write(to: URL(fileURLWithPath: output)) } catch { fail("can't write \(output): \(error.localizedDescription)") }
} else {
    FileHandle.standardOutput.write(svg)
}

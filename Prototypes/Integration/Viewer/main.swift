import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--conversion-selftest" {
    let input=URL(fileURLWithPath:CommandLine.arguments[2]), output=URL(fileURLWithPath:CommandLine.arguments[3]);guard let kind=conversionKind(input) else{fatalError("Kein Zielformat")};let files=try renderConversion(input,output,kind);print("PASS: Viewer-Konvertierung \(files.map{$0.lastPathComponent})");exit(0)
}
let manifest = Bundle.main.url(forResource:"paths",withExtension:"json")!
let paths = try JSONDecoder().decode([String].self,from:Data(contentsOf:manifest)).map { URL(fileURLWithPath:$0) }
let app=NSApplication.shared
let viewer=Viewer(paths)
app.setActivationPolicy(.regular); app.delegate=viewer; app.run()

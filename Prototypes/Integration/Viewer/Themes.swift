import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

let defaultThemes = ["k":"Kathrin","v":"Volker","s":"Schule","h":"Haus-und-Garten","c":"Cartoon","w":"Wir","e":"Enkel","f":"Familie"]
let themePrefs = UserDefaults(suiteName:"local.fotosort.themes")!
var themeKeys = themePrefs.dictionary(forKey:"keys") as? [String:String] ?? defaultThemes
var locallyKnownThemes:Set<String> { Set(Set(defaultThemes.values).union(themeKeys.values).union(themePrefs.stringArray(forKey:"known") ?? []).filter { $0.lowercased() != "andere-jahre" }) }
var knownThemes: Set<String> { locallyKnownThemes }
func validThemeName(_ n:String)->Bool {
 !n.isEmpty && n.count<=100 && n==n.trimmingCharacters(in:.whitespacesAndNewlines) && !n.hasPrefix(".") && !n.contains("/") && !n.contains(":") && !n.unicodeScalars.contains(where:{$0.value<32}) && !["aussortiert","datum_unbekannt","andere-jahre"].contains(n.lowercased()) && n.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression)==nil
}
func validThemeKey(_ k:String)->Bool { k.count==1 && "abcdefghijklmnopqrstuvwxyz".contains(k) && !"rulpimd".contains(k) }



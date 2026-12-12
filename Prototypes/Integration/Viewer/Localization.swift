import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

let fsLanguagePrefs = UserDefaults(suiteName:"local.fotosort.language")!
let fsLanguageMode = (CommandLine.arguments.contains("--documentation-snapshots") ? ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_LANGUAGE"] : nil) ?? fsLanguagePrefs.string(forKey:"mode") ?? "en"
let fsEnglish = fsLanguageMode == "en" || (fsLanguageMode == "system" && !(Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("de"))
func fsText(_ de:String,_ en:String)->String { fsEnglish ? en : de }
func fsGroup(_ name:String)->String { fsEnglish ? (["Dateioperationen":"File operations","Bildbearbeitung":"Image editing","Bearbeiten":"Edit","Anzeigen":"Filter","Vorschauqualität":"Preview quality","Fenster und Hilfe":"Windows and help"][name] ?? name) : name }





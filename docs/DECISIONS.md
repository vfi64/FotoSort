# Entscheidungen

## 2026-12-16 – Bearbeitung bei Dateibaumfokus

Freigegeben sind die Einzelbuchstaben für eine einzelne markierte Datei im Dateibaum und die Korrekturen des Videoschnittfensters. Z wird für Zuschneiden verwendet. Q bleibt Druckqualität. Die vorhandene Leertastenfunktion bleibt erhalten, bis eine Auswahlbedienung gesondert entschieden ist.


## 2026-12-16 – Einheitliches Speichern und Videoeditor

Der Nutzer hat den gemeinsamen Abschluss Abbrechen, Kopie erstellen und Arbeitsdatei ersetzen sowie Videozeitkürzung und Bildbeschnitt im eigenen Fenster freigegeben. Kopien bleiben im aktuellen geprüften Arbeitsordner. Das Überschreiben erfordert Bestätigung. RAW wird nicht zurückgeschrieben. Ein gerendertes Ersetzen lässt sich im Viewer nicht rückgängig machen und benennt dies vorab. Der Videoeditor trennt seine Wiedergabetasten vom Viewer. HDR-Video wird bis zu einer geprüften farbtreuen Ausgabe ausdrücklich abgewiesen.


## Sichtung ab Build 34

Einzeldruck auf ↑ oder ↓ sowie „Zurück“ und „Weiter“ markieren das verlassene ungesichtete Medium nur bei einem tatsächlichen Wechsel. Tastenwiederholungen, Verzeichniswechsel per Tagesbefehl und Sprünge ans Listenende entscheiden nichts. Rot bleibt rot. Eine Verriegelung schaltet den Sichtbarkeitsfilter bei Bedarf mit Hinweis aus.

## Viewer-Bedienung ab Build 30

- F und ⌃⌘F schalten Vollbild, ⌘F öffnet die Datumssuche. Tastatur und Werkzeugleiste wirken auf die Auswahl des zuletzt bedienten Arbeitsbereichs. Ein Klick in die separate Werkzeugleiste wechselt den Arbeitsbereich nicht.
- Ein Zeitraumverzeichnis behält seinen Beschreibungsnamen im Arbeitsordner. Die aus den enthaltenen Tagen berechnete Spanne erscheint im Dateibaum in der Oberflächensprache und beim Export im datierten Ordnernamen.
- Die Fotobuch-Auswahl folgt dem Ablageort. Geeignete Dateien außerhalb eines Unterordners `aussortiert` gehören dazu. Ungesichtete Dateien werden in der Vorschau separat gezählt. Frühere Sternvormerkungen bleiben als Altdaten gespeichert.
- Manuell angelegte Tagesverzeichnisse sollen beim Öffnen und Leeren bestehen bleiben. Der Papierkorb erhält frühere Änderungsschritte für vorhandene Dateien. Die Ziele dieser Schritte werden über eine Dateiidentität geprüft.


## Ist-Stand 1.3.0, Build 7 (13.12.2026)

Die implementierte Oberfläche verwendet Swift/AppKit. Das Repository ist öffentlich.
Ohne gespeicherte Sprachwahl startet die App auf Englisch; Deutsch und Systemmodus
sind auswählbar, persistent und werden beim nächsten Programmstart wirksam.
Die gemeinsame Quelle `docs/help-content.json` erzeugt Offline-HTML-Hilfe und
Webseiten DE/EN; die App öffnet die Hilfe im Standardbrowser, nicht in WKWebView.
Frühere Abschnitte zur geplanten Version 1.1.0 sind historische Planstände.
Sie belegen weder Implementierung noch Abnahme. Originalschutz und anwendbare
Abnahmekriterien gelten weiter. Reales Fotojahr, CEWE und weitere Macs bleiben offen.

Historischer Ausgangsentscheid (08.12.2026): Swift, native macOS-App, FotoSort, eine rekursive Quelle, nur benötigte Tage, beliebiges Jahresziel, Originalarchiv nur lesend, keine endgültige Medienlöschung, Bildvergleich, alle fünf abschließenden Ergänzungen. Privates vfi64/FotoSort, lokales Repo ~/Dropbox/Privat/GitHub/FotoSort, next und ignoriertes Download/.

Entwürfe: SwiftUI/AppKit, native Medienframeworks, SQLite am Ziel, lokaler SSD-Cache, zusätzliche Tastenkürzel, versteckter Verwaltungsordner, Messmethodik. Vor Implementierung bzw. Prototyp konkretisieren. Offene Details: Mindest-macOS, konkrete Sony-Modelle/Formate, Zeitzonen bei fehlenden Angaben, sichere Gruppierung, Cachebudget, Verhalten bei unklaren Metadaten. Keine stillschweigende Annahme eines Aufnahmedatums.

## Qualitätsreview vor Prototyp (Auftrag 0004)
Bestätigt: gezielte Akzeptanzkriterien, konkrete Bedienabläufe, risikobasierte Tests und Messung statt Vermutung; keine zusätzlichen Verwaltungsdokumente oder Personas. Sicherheitsanforderungen bleiben verbindlich.
Experimentell zu klären: konkrete Sony-RAW-/Video-Unterstützung, Mindest-macOS anhand Zielgeräte und APIs, Metadaten-/Zeitzonenfälle, zuverlässige Live-Photo-/RAW-JPEG-Zuordnung, Cachebudget und Prefetch-Tiefe, Dateisystem- und Sperrsemantik. Prototyp liefert Evidenz; keine erfundenen Ergebnisse. Fehlende Zeitzone nicht automatisch als UTC interpretieren; genaue Fallback-Regel nach Untersuchung und Nutzerentscheidung. Schema-Versionierung und Sicherung vor Migration verbindlich, konkretes Schema noch offen.

## Übergang vom Viewer zum Import (0030)
Viewer 0027 bleibt optisch unverändert. Native Kompilierung und isolierte Tests der originalen Zustandsmethoden bestanden. Tastaturereignisse, UI-Latenz und reale Dateioperationen sind damit nicht abgenommen. Indexbasierte Zustände sind nur für unveränderliche Testmanifeste geeignet; produktiv stabile Medienidentitäten und persistentes Journal verwenden. Video-Dekodierung benötigt begrenzte Wartezeiten; veraltete AVFoundation-Benachrichtigung bei Integration ersetzen. Import zunächst mit künstlichen Beständen testen; Originale nur lesen, Kopien vor Veröffentlichung verifizieren, niemals überschreiben. Unklare Datums- und Zeitzonenfälle ausdrücklich kennzeichnen.

## Historischer Plan 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale verlinkte HTML-Hilfe mit WKWebView, Startseite, Zurück/Vorwärts und Suche; Steuerfenster und Viewer, Schnellstart, Sicherheit und Fehlerbehebung. Deutsch/Englisch vollständig, initial Deutsch, persistente Sprachwahl; keine Umbenennung bestehender Ordner.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.


## Lokale Retusche für 1.3.0

Das freigegebene LaMa-Modell wird in Revision
`5ed76e3799ab4cad31381750d29880c267477e18` mit SHA-256-Prüfung jeder Quelldatei
und vollständiger Apache-Lizenz/Attribution kompiliert und gebündelt. Die gepinnte,
mitgelieferte Modellkarte deklariert Apache 2.0 ausdrücklich für die Core-ML-
Konvertierung und nennt deren Autor. Der Build bündelt zusätzlich die
Apache-2.0-Lizenz des Upstream-Projekts, Attribution und Dateiprüfsummen. Die zusätzliche
präzise Objektauswahl nutzt die öffentliche Vision-API ab macOS 27. Die private
Bereinigen-Funktion von Apple Fotos wird nicht aufgerufen. Apple Foundation Models
wurde lokal für Kontextbeschreibungen erprobt, ist aber keine Laufzeitvoraussetzung
des gewählten LaMa-Verfahrens. SDXL wurde nach der isolierten Prüfung verworfen.

Der Renderer liefert das endgültige Bild bereits für die Vorschau; der Export
verwendet dieses unveränderte Ergebnis. Die größere Bestandsrefaktorierung ist
auf ausdrücklichen Wunsch des Owners auf 1.3.1 verschoben.

## Releasefreigabe 1.3.0

Owner-Freigabe zur Veröffentlichung nach Build-6-Prüfung. Finale Hilfebilder in
Build 7 verwenden synthetische Motive; normale Screenshot-Beschriftungen sollen
gleich groß erscheinen wie in den nativen Dialogen. Breite Vergleichsfenster
werden deshalb nicht automatisch verkleinert, sondern seitlich verschoben.
Die lokale Retusche und Filterexporte gehören zu 1.3.0; breitere Architekturarbeit
bleibt ausdrücklich 1.3.1. Bestehende praktische Abnahmegrenzen bleiben sichtbar.

## 1.3.1 · Verteilung und Komponentenlizenzen

FotoSorts eigener Quellcode bleibt Apache-2.0. FFmpeg 7.1.1 läuft als separates Programm ohne GPL- und Nonfree-Build-Optionen. Das DMG enthält das geprüfte entsprechende Quellarchiv, LGPL-Lizenztexte und Buildparameter. LaMa-CoreML bleibt unter der von der Modellkarte erklärten Apache-2.0-Lizenz mit Herkunftsnachweisen. Das gepinnte Sparkle 2.10.1 enthält eine MIT-Lizenz und weitere Hinweise, die vollständig im App-Paket liegen. Die macOS-Systemframeworks werden aus dem Betriebssystem geladen. Python und das Agentic Project Kit dienen der Entwicklung und bleiben außerhalb des App-Pakets.

Sparkle prüft Updates ausschließlich nach dem Menüaufruf. Signierter Appcast und EdDSA-Prüfung vor dem Entpacken binden das Update-ZIP an den projektspezifischen Schlüssel. Das ZIP enthält ausschließlich die bytegleich geprüfte FotoSort.app aus dem DMG. Das manuelle DMG enthält zusätzlich den separaten Deinstaller und das FFmpeg-Quellarchiv. Der private Schlüssel bleibt im Schlüsselbund. Ein eigener Release-Tag und das hochgeladene Appcast-Asset sind Voraussetzung für ein öffentlich verfügbares Update. Signaturherkunft und FFmpeg-Codec-Patentrechte sind getrennte Fragen.

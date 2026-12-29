# Architektur – Ist-Stand und historische Entwürfe

## Bearbeitungsziele und Videogrößen in Build 36

Viewer.editingTargetIndex löst das Ziel nach Fokus und Auswahl auf. prepareEditingTarget zeigt eine abweichend markierte Datei vor dem Aufruf an. Die Verfügbarkeit von Menü und Werkzeugleiste verwendet dieselbe Auflösung. Der Tastaturmonitor überlässt editable Textfelder dem System.

Video-, Standbild- und Zeitleistenansichten melden keine aus Pixelgrößen abgeleitete Mindestbreite. Auto Layout bestimmt ihre Größe. Die Videoansichten werden auf den Vorschaubereich begrenzt. Dies verhindert auch das Fensterwachstum beim späteren Laden der Zeitleistenbilder.


## Bearbeitungsausgabe und Videoeditor in Build 35

EditOutput prüft Dateiidentitäten, kodiert gerenderte Ersatzbilder und veröffentlicht vorbereitete Ergebnisse im geprüften Arbeitsordner. EditWorkflowUI verbindet die Speicherung mit den bestehenden Viewer-Prüfungen und der Importsperre. VideoEditing enthält Bereichsprüfung, Transformationsgeometrie und AVFoundation-Export. VideoEditor enthält die eigene AppKit-Oberfläche. EditWorkflowTests prüft Speichersicherheit und synthetische Videoexporte. Der Export arbeitet asynchron, das fertige Ergebnis wird vor dem Umbenennen geprüft.


## Dateibaum und Navigation in 1.3.5

ViewerNavigation baut pro Filter- und Sortierstand einen gemeinsamen Baum auf. Der Durchlauf in Baumreihenfolge liefert die Medienpositionen unabhängig vom Aufklappzustand. Beim Verriegeln bleibt die bisherige Position für die Suche nach dem nächsten offenen Medium verfügbar. Die Oberfläche verwendet dieselben Knoten.

## Arbeitsjahr und Sichtung in 1.3.3

Das Arbeitsjahr verwaltet Sonderverzeichnisnamen, Sperren, virtuelle Gruppen und
die letzte relative Medienposition in einer versionierten, atomar ersetzten
Datei mit projektspezifischer Schreibsperre. Beim ersten Öffnen können lokale
Voreinstellungen für dieses Arbeitsjahr übernommen werden. Die bisherige
Zeitraumdatei bleibt für die Projektgrenzen zuständig. Globale Tastenkürzel und
Fensterpräferenzen bleiben in den Mac-Einstellungen. Unbekannte oder beschädigte
Verwaltungsdateien werden nicht überschrieben.

Behalten und Fotobuch-Vormerkung werden als erweiterte Attribute einzelner
Arbeitsdateien gespeichert. Der bestehende Aussortierordner bleibt die
Information über Aussortierungen. Dadurch bleiben Entscheidungen bei
Umbenennen und Verschieben der Arbeitsdatei erhalten. Eine Projektkopie muss
die Verwaltungsdatei und erweiterten Dateiattribute erhalten. Ansicht und
Export verwenden denselben Statusfilter. Die Quelle wird dabei nicht verändert.

Die Aufnahmezeit wird außerhalb des Hauptthreads ermittelt. Navigations- und
Baumansicht verwenden den vorbereiteten Wert nur zum Sortieren der Medien
innerhalb eines Ordners. Der Vergleich benutzt die vorhandene Darstellung der
Vorschaubilder und überträgt Zoomfaktor und normierten Ausschnitt zwischen
zwei schreibgeschützten Ansichten.

## Praxisstand für 1.5.2

Der Maintainer nutzt FotoSort erfolgreich auf zwei Macs und mit CEWE. Die folgenden datierten Abschnitte halten den damaligen Stand fest.

## Ist-Stand 1.3.0, Build 7 (13.12.2026)

Die implementierte Oberfläche verwendet Swift/AppKit. Das Repository ist öffentlich.
Ohne gespeicherte Sprachwahl startet die App auf Englisch; Deutsch und Systemmodus
sind auswählbar, persistent und werden beim nächsten Programmstart wirksam.
Die gemeinsame Quelle `docs/help-content.json` erzeugt Offline-HTML-Hilfe und
Webseiten DE/EN; die App öffnet die Hilfe im Standardbrowser, nicht in WKWebView.
Frühere Abschnitte zur geplanten Version 1.1.0 sind historische Planstände.
Sie belegen weder Implementierung noch Abnahme. Originalschutz und anwendbare
Abnahmekriterien gelten weiter. Reales Fotojahr, CEWE und weitere Macs bleiben offen.

## Historischer Architekturentwurf

Die folgenden Zielbilder sind kein Nachweis ihrer vollständigen Implementierung.

SwiftUI mit AppKit bei Bedarf; ImageIO/Core Image für Bilder und RAW, AVFoundation/VideoToolbox für Video, Foundation für Dateisystem, CryptoKit für SHA-256, Swift Concurrency für Hintergrundarbeit. SQLite für Fortschritt und Importjournal; UserDefaults für lokale UI-Einstellungen. Keine externen Bibliotheken ohne nachgewiesenen Bedarf.

Module: Medienerkennung/Datum, Importplanung, sichere Dateioperationen, Katalog/Journal, Vorschau/Cache, Sichtung/Vergleich, UI. Dateizugriffe getrennt von UI; keine blockierende Arbeit im Hauptthread. Datenbank am Jahresziel (versteckter Verwaltungsordner als Entwurf), Cache auf interner SSD mit Größenlimit und Invalidierung bei Dateiänderungen. Relative Medienpfade für Portabilität. Schreibsperre je Jahresziel. Journal mit Wiederabgleich nach Absturz; Dateisystem und SQLite sind keine gemeinsame atomare Transaktion. Kopieren zunächst in temporäre Zieldatei, verifizieren, dann kollisionsfrei veröffentlichen. Keine Löschoperation auf Quellen. Nur app-eigene temporäre Dateien und Cache dürfen bereinigt werden.

Prototyp muss native Unterstützung konkreter Sony-RAW- und Videoformate, Datumssemantik, HDR und Vorschauleistung belegen. Mindestversion des freigegebenen ARM64-Builds: macOS 27.0. Datenbankschema, Cachebudget und exakte Gruppierungsregeln bleiben Entwurfsfragen, soweit nicht durch Implementierung belegt.

## Sicherheits- und Wiederherstellungskonzept
- Quelle und Ziel anhand aufgelöster Pfade und Dateisystemidentität prüfen; Überschneidungen, Symlinks und unerwartete Zielwechsel verhindern. Quelle nur lesend öffnen; NAS-Leserechte als zusätzliche Schutzschicht empfehlen.
- Import: persistente Absicht vor Dateisystemänderung; eindeutige temporäre Datei am Ziel; Kopie verifizieren, Quelländerungen prüfen, kollisionsfrei ohne Ersetzen veröffentlichen; erst dann Erfolg journalisieren. Bei Abbruch nur eindeutig app-eigene temporäre Dateien bereinigen.
- Verschiebungen einschließlich Gruppen und Undo/Redo: Absicht mit relativen Pfaden und Identitäten vorab speichern, einzelne Schritte nachvollziehbar ausführen, anschließend Zustand bestätigen. Beim Neustart tatsächliche Pfade und Identitäten abgleichen; bei Mehrdeutigkeit stoppen und Konflikt melden. Keine gemeinsame atomare SQLite-/Dateisystemtransaktion unterstellen.
- NAS-Ausfall: Import pausieren; Zielverlust: alle Schreiboperationen stoppen; voller Datenträger: keine Erfolgsmeldung für Teilkopien. Wiederaufnahme erst nach Identitätsprüfung. Defekte Medien/Metadaten melden, übrige Verarbeitung fortsetzen.
- Externe Finder-Änderungen erkennen und abgleichen; keine stillschweigende Übernahme widersprüchlicher Zustände. Gleichzeitige Schreiber durch zielbezogene, prozessübergreifende Sperre verhindern; Dateisysteme ohne nachgewiesene sichere Sperr-/Veröffentlichungssemantik nicht beschreiben.
- SQLite: explizite Schema-Version, konsistente Sicherung vor Migration, Migration in Transaktion, unbekannte neuere Version nicht schreibend öffnen. Bei Fehler Sicherung erhalten und Schreibbetrieb stoppen. Rekonstruktion aus Ordnern kann verlorene Sichtungsentscheidungen nicht ersetzen.
- Cache strikt von Verwaltungsdaten trennen, begrenzen und jederzeit neu erzeugbar halten. Hintergrundarbeit begrenzen und abbrechen; Vorschauergebnisse an Medienidentität und Auswahlgeneration binden. Bei Auswahlwechsel alte Vorschau nicht als aktuelle ausgeben.
- Keine privaten Medien, GPS-Daten oder unnötigen Dateinamen in Entwicklungslogs/Git. APFS und gegebenenfalls exFAT hinsichtlich Sperren, Namenskonflikten und Wiederanlauf prüfen. Große Medien dürfen UI und RAM nicht unkontrolliert belasten.

## Historischer Plan 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale verlinkte HTML-Hilfe mit WKWebView, Startseite, Zurück/Vorwärts und Suche; Steuerfenster und Viewer, Schnellstart, Sicherheit und Fehlerbehebung. Deutsch/Englisch vollständig, initial Deutsch, persistente Sprachwahl; keine Umbenennung bestehender Ordner.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.

## Architekturprüfung vor 1.1.0
Vor Änderungen an Import, Viewer, Lokalisierung und Fenstersteuerung tatsächliche Swift-Struktur und Abhängigkeiten prüfen. Obige Entwurfsziele (insbesondere SQLite, Cache und Gruppierung) nicht als implementiert behandeln. Nur bei konkretem Nutzen zusammenhängende Komponenten auslagern; kein pauschales Refactoring nach Dateigröße. Sicherheitsgrenzen und vorhandene Regressionstests erhalten.

### Fremdjahresimport
Datierte Medien außerhalb des gewählten Fotojahres werden direkt unter `Andere-Jahre` abgelegt; unbekannte Daten bleiben in `Datum_unbekannt`. Der Viewer behandelt Andere-Jahre als regulären Sichtungsbereich einschließlich `aussortiert`, nicht als frei benennbares Thema.

### Gemeinsamer Programmabschluss
Das Steuerfenster verfolgt die von ihm gestarteten Viewer über NSRunningApplication. Nach Bestätigung werden normale AppKit-Beendigungswünsche gesendet; laufender Import oder Viewerstart blockiert den Abschluss. Viewer lehnen bei Konvertierung oder modalen Dialogen ab. Nach acht Sekunden ohne vollständigen Abschluss bleibt das Steuerfenster offen. Kein erzwungenes Beenden; bei mehreren Viewern ist der Abschluss nicht atomar. Einstellungen werden gespeichert.

### Steuerfenster
Native AppKit-Kacheln mit paarweise gleichen Höhen, dynamische Ablaufanzeige, Quellenkennzahlen, Jahresanteil, Einstellungen für System/Hell/Dunkel und beschriftungsgenaue Hover-Hinweise. Abbrechen nur während des Imports sichtbar. Automatische Analyse und Sicherheitsabfrage bleiben erhalten.

### About
Natives AppKit-About-Panel mit Logo, Bundle-Version, Lizenz, Technologie und Repository-Link.


## Objektretusche 1.3.0

Neue Retuschefunktionen sind in fokussierte Module aufgeteilt: `Retouching.swift`
enthält Maske, Modellinferenz und den unveränderlichen Exportauftrag;
`RetouchSelection.swift` kapselt Apples Objektauswahl als Actor;
`RetouchCanvas.swift` behandelt Markierung und Ansicht;
`RetouchWindow.swift` steuert Vergleich, Verlauf und Abbruch. Bestehende Viewer-
und Exportfunktionen erhalten nur die erforderlichen Anbindungspunkte.
Der Controller verlinkt das signierte Modellpaket lesend in den temporären Viewer.

Der vollständig berechnete Ergebnis-CGImage wird zusammen mit Quellhash und
Orientierung übernommen. Speichern berechnet die KI nicht erneut. Veränderte
Eingabebytes, Rotation oder Spiegelung machen den Auftrag ungültig. Auswahlwechsel
verwerfen die alte Vorschau; abgebrochene Hintergrundarbeit wird nicht übernommen.
PNG-Veröffentlichung und Originalschutz verwenden den bestehenden gesperrten
Bearbeitungsablauf. Ein fehlendes Modell betrifft die Retuschefunktion.

Eine umfassende Umstrukturierung der bestehenden Anwendung ist ausdrücklich
für 1.3.1 vorgesehen und gehört nicht zu diesem Funktionsrelease.

### Nachbesserung 1.3.0, Build 3

`SmudgeEngine.swift` enthält den deterministischen lokalen Wischpinsel;
`SmudgeWindow.swift` hält Strichhistorie, Arbeitsvorschau und bestätigte volle
Ausgabe getrennt. Normalisierte Striche werden auf die volle Auflösung angewandt.
Speicherung verwendet denselben geprüften `RetouchRequest` und Originalschutz.
Randretusche spiegelt ausschließlich Foto und Maske gemeinsam in einen virtuellen
Modellausschnitt. Darstellungswechsel passen das Hauptfenster an den freien
Bildschirmbereich an, ohne den Bildzoom zu ändern. Kein breites Refactoring.

Build 4: Beide Wischfinger-Ansichten liefern normalisierte Striche an denselben
Editor; nur das Ergebnisbild ändert sich. Die native Vollbildgeometrie gehört
AppKit. Separat dargestellte Zusatzfenster reservieren im Vollbild Randflächen
im Inhaltslayout, anstatt das Vollbildfenster zu verkleinern. Übergangszustand
und Abschluss-/Fehlerereignisse verhindern Eingriffe in die Systemanimation;
nach dem Rückwechsel wird die aktuelle Normalgeometrie erneut berechnet.

Build 5: Der Spiegelkachelfilter erhält ausdrücklich die Identitätstransformation.
Sein Core-Image-Standardmaßstab 0,4 würde sonst fremde Bildregionen als lokalen
Retuschekontext abbilden. An Ecken wird die Kontextbreite verdoppelt, weil die
Objektmaske dort in beiden Achsen gespiegelt wird. Innenausschnitte und Exportpfad bleiben bestehen.

### Releaseabgrenzung 1.3.0

Build 7 verändert gegenüber dem abgenommenen Build 6 die Hilfe und Paketressourcen,
nicht den Anwendungscode. Die Dokumentationsaufnahmen verwenden die echten
Korrekturfenster mit synthetischen Motiven und dokumentierten Reglerwerten.
Beim veröffentlichten Build 7 scrollten breite Bilder im HTML. In der
Nachbesserung werden sie vollständig und proportional eingepasst. Breite Programmrefaktorierung bleibt für 1.3.1 reserviert.

## 1.3.1 · Sichtung und App-Wartung

Ordnersperren gehören zur Viewer-Navigation und werden je Fotojahr in den Viewer-Einstellungen gespeichert. Das Steuerprogramm besitzt den Sparkle-Updater und die Übergabe an den bestehenden Deinstaller. Der Viewer fordert die Update-Suche beim Steuerprogramm an. Beide App-Bundles benutzen dieselben relativen Hilfebildquellen. `AppMaintenance.swift` und `Viewer/FolderLocks.swift` kapseln die neuen Verantwortlichkeiten.

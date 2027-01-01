# Spezifikation FotoSort

## 1.5.5, Build 69

Beim Upgrade aus einer Version ohne Projektliste übernimmt FotoSort für ein vorhandenes Projekt den gespeicherten, getrennten Quellordner. Nach Ende eines Erstimports wird ein bereits gekennzeichnetes Projekt gespeichert, auch wenn der Import abgebrochen wurde.

## 1.5.5, Build 68

Die Übersicht registriert angelegte Projekte und speichert getrennte Quellen erst nach erfolgreicher Prüfung oder Import. Der lokale Cache speichert bestätigte Prüfsummen während der Prüfung. Bei SMB bindet er den Eintrag an die Freigabe, die Datei-Identität und die vorhandenen Dateimerkmale.

## Fotojahre und Nachimport in 1.5.5, Build 67

Projektkarten zeigen die verfügbaren Aktionen sofort. Vorschau, Anzahl, Sichtungsstatus und Quellverfügbarkeit werden im Hintergrund ermittelt. Ein getrenntes Quelllaufwerk verhindert die Sichtung des lokal erreichbaren Projekts nicht.

„Neue Fotos holen …“ analysiert die gewählte Quelle für das bestehende Projekt. Vor dem Kopieren zeigt FotoSort neue und bekannte Medien an. Die Suche und das Kopieren sind abbrechbar. Nach 30 Sekunden ohne Fortschrittsmeldung bietet FotoSort einen erneuten Versuch oder Abbruch an. Bei einer harten Unterbrechung bereinigt der nächste Lauf verbliebene Teildateien anhand des Importjournals.

Der lokale Cache verwendet bereits ermittelte SHA-256-Prüfsummen für denselben Pfad mit identischer Datei-Identität, Größe und Dateizeiten. Ohne bestätigten Cache-Eintrag liest FotoSort den Dateiinhalt. Das Importjournal verhindert die Wiederherstellung gelöschter Arbeitsmedien durch einen Nachimport. Jede neue Kopie wird weiterhin anhand ihrer Prüfsumme geprüft.

## Standbilder drehen und spiegeln in 1.3.8, Build 38

R dreht das Standbild um 90° im Uhrzeigersinn, X spiegelt waagerecht und Y senkrecht. Tastenkürzel, Werkzeugleiste und Menü aktualisieren die Vorschau ohne Speicherdialog. Die Einzeldatei-Regel gilt auch im Dateibaum.

Bei JPEG, PNG, TIFF und HEIC mit einem Bild wird die Ausrichtung verlustfrei in der Arbeitsdatei gespeichert. Frühere FotoSort-Ausrichtungsattribute werden dabei übernommen. Bei RAW, GIF, BMP und weiteren Formaten ohne geeignete Ausrichtungsmetadaten zeigt FotoSort die Änderung in der Vorschau an. „Format umwandeln“ übernimmt sie in die umgewandelte Kopie. Rückgängig und Wiederholen gelten für beide Wege. Das Quellarchiv bleibt geschützt.

## Fokusregeln in 1.3.6, Build 36

Bildfokus bearbeitet das angezeigte Medium. Dateibaumfokus bearbeitet ausschließlich eine einzelne markierte Datei, die vor der Aktion angezeigt wird. Mehrere Dateien und Ordner sperren Einzeldateibearbeitungen. Formatgrenzen bleiben wirksam. Texteingaben erhalten alle Buchstaben. Werkzeugleiste und Menüs übernehmen dieselbe Zielauswahl. Z öffnet den Videoschnitt. Q bleibt Druckqualität. Die Leertaste bleibt Aussortieren/Zurücklegen.

Beim Videoschnitt dürfen nachgeladene Bilder die Fenstergröße nicht verändern und keine Bedienelemente verdecken. Videoansicht, Standbild und Zeitleiste werden innerhalb ihrer vorgesehenen Bereiche skaliert.


## Bearbeitungen in 1.3.6, Build 35

Gerenderte Bildbearbeitungen besitzen die Abschlüsse Abbrechen, Kopie erstellen und Arbeitsdatei ersetzen. Die Kopie erhält einen wählbaren PNG-Namen im geprüften Arbeitsordner. Namenskonflikte benötigen eine gesonderte Entscheidung. PNG, JPEG, TIFF und HEIC können formatgetreu ersetzt werden. RAW und andere nicht kodierbare Formate erlauben ausschließlich Kopien. Ersetzen ist ausdrücklich bestätigt und nicht über die Viewer-Historie rückgängig zu machen. Originalarchive dürfen nicht verändert werden.

Videos erhalten ein separates Fenster für Zeitbereich und Bildbeschnitt. Vorschau, Zeitleiste, Seitenverhältnisse, genaue Zeiten und Einzelbildschritte unterstützen die Auswahl. Abbruch verändert die Quelle nicht. Der Export erhält Tonspuren und Orientierung und wird vor dem abschließenden Umbenennen geprüft. HDR-Videos (HLG und PQ) werden als HEVC mit 10 Bit und BT.2020 exportiert. Übertragungsfunktion, Bittiefe und Tonspuren werden vor dem Speichern geprüft.


## Sichtung in 1.3.5

Die Reihenfolge der Medien entspricht dem vollständig aufgeklappten Dateibaum mit aktiven Filtern und ohne verriegelte Medien. Die Auswahl folgt dem Bild, auch beim automatischen Aufklappen. ↑ und ↓ sowie die entsprechenden Schaltflächen markieren beim Wechsel das verlassene ungesichtete Medium grün. Wiederholungen und erfolglose Schritte am Rand belassen den Status. Die Fotobuch-Auswahl berücksichtigt geeignete Dateien außerhalb von `aussortiert`.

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

Historischer Anforderungsstand: 2026-12-08. Funktionale Anforderungen einschließlich der fünf abschließend akzeptierten Ergänzungen. Technische Detailentscheidungen siehe DECISIONS.md.

## Import
- Ein frei wählbares Quellverzeichnis rekursiv durchsuchen; ein frei wählbares Jahresziel YYYY an beliebiger Stelle, insbesondere auf Thunderbolt, und Kalenderjahr auswählen. Pfad eindeutig anzeigen.
- Nur benötigte MM-DD-Verzeichnisse einschließlich Schalttag und jeweils aussortiert anlegen. Bestehende Jahres- und Tagesordner auch ohne Import öffnen und übernehmen.
- Vor Import Analyse mit Anzahl, Speicherbedarf, Konflikten, Datumsproblemen; Fortschritt, Pause, Abbruch und Wiederaufnahme.
- Quellen ausschließlich lesen und kopieren; niemals dort umbenennen, verschieben, löschen oder Metadaten ändern. Im Ziel nur kontrollierte Verschiebungen; keine endgültige Löschung.
- Datum: EXIF-Aufnahmezeit, bei Videos QuickTime-/Videometadaten; danach plausibler Dateiname, gekennzeichnetes Dateisystem-Erstellungsdatum, manuelle Zuordnung. Herkunft und Unsicherheit anzeigen. Lokales Aufnahmedatum und Zeitzonen beachten; keine stillschweigende UTC-Tagesverschiebung. Unzuverlässige Daten in Datum_unbekannt; außerhalb des Jahres separat melden, nicht automatisch importieren. Manuelle Korrektur nur der Zielzuordnung.
- SHA-256 für Inhaltsidentität, auch über unterschiedliche Namen und aussortierte Dateien hinweg. Identische Dateien nicht erneut importieren; verschiedene Inhalte mit gleichem Namen kollisionsfrei umbenennen, Originalnamen möglichst erhalten. Keine Überschreibung. Ähnliche Bilder nicht automatisch entfernen.
- Freien Speicher, Zielidentität und Quell-/Zielüberschneidung prüfen. Systemdateien (.DS_Store, ._*, @eaDir) ignorieren, Symlinks nicht verfolgen. Kopien durch Größe und Prüfsumme verifizieren; unvollständige Kopien nicht als fertige Medien anzeigen. Unterbrechungen sicher behandeln.

## Medien
Priorität: HEIC/HEIF, JPG/JPEG, Sony ARW, MOV, MP4, PNG. Weiter: TIFF, DNG, WebP, GIF, BMP, AVI, MTS, M4V und weitere RAW-Formate soweit unterstützt. AAE/XMP als Begleitdateien. Live-Videos anhand ihrer QuickTime-Inhaltskennung erkennen und filtern. Die Foto- und Videodateien eines Live Photo bleiben bei Dateioperationen eigenständig. RAW-JPEG-Gruppierung optional; Zuordnung nur bei verlässlicher Evidenz, nicht allein anhand gleicher Namen aus verschiedenen Quellen. Gruppen gemeinsam verschieben und wiederherstellen. Nicht unterstützte Dateien melden. EXIF-Orientierung, Farbprofile, HDR soweit nativ unterstützt; Originale unverändert.

## Oberfläche
Deutsch, eigenständige macOS-App für Apple Silicon, ohne Konto, Cloud, KI, API oder Internetpflicht. Bereiche Import, Sichtung, Vergleich, Übersicht. Sichtung: Tagesbaum, chronologische Dateiliste, große Vorschau, Metadaten, Fortschritt; verstellbare gespeicherte Spaltenbreiten. Mehrfachauswahl. Finder-Anzeige und Öffnen in externen Programmen.
- Zustände: ungesichtet, behalten, aussortiert; zusätzliche unabhängige Fotobuch-Vormerkung ohne Verschiebung. Filter nach Zuständen und Vormerkung. Beim Verlassen eines ungesichteten Mediums mit ↑ oder ↓ wird es außerhalb von „aussortiert“ als behalten markiert.
- ↑/↓: vorherige oder nächste Aufnahme. K: behalten und weiter. Leertaste: aussortieren oder zurücklegen und weiter. Beim Aussortieren überspringt die Auswahl bereits aussortierte Dateien. Bleibt die Auswahl im selben Ordner, öffnet sich „aussortiert“, sofern der Filter ihn zeigt. Automatisch zum nächsten Tag wechseln. Aussortierte anzeigen und wiederherstellen. Rückgängig und Wiederholen prüfen Dateikonflikte vor dem Schreiben.
- Vorschlag weitere Tasten: Leertaste Video Play/Pause bzw. Bildvollansicht, 1/2/3 Qualitätsstufen, +/- Zoom, 0 einpassen, C Vergleich, Cmd-Z Undo, Shift-Cmd-Z Redo, Cmd-F Vollbild, ? Hilfe ein/aus, Esc Sondermodus verlassen. Sichtbare ein-/ausblendbare Tastaturhilfe. Tastaturkonflikte mit Texteingaben vermeiden.
- Vergleich zweier im Dateibaum markierter Fotos mit synchronem Zoom und normalisiertem Bildausschnitt. Die Medienreihenfolge in der Standardansicht verwendet die Aufnahmezeit nur innerhalb des jeweiligen Ordners. Die Anordnung der Ordner bleibt davon unabhängig. Weitere Vergleichsansichten und Aktionen im Vergleich siehe Entwicklungsplan.
- Fortschritt, Auswahl, Fenster und Qualität speichern; Wiederaufnahme auch an anderem Mac mit derselben Platte sinnvoll. Externe Änderungen erkennen; Behalten und Fotobuch-Vormerkungen im Arbeitsjahr sichern und bei fehlendem Dateiattribut anhand von relativem Pfad und Dateisignatur wiederherstellen. Die Dateiattribute werden sofort geschrieben. Die Projektdatei bündelt Änderungen und die letzte Position nach 0,5 Sekunden Ruhe. Bei fortlaufenden Eingaben startet spätestens nach fünf Sekunden ein Sicherungsversuch. Nach einem Schreibfehler beginnt die Wartezeit für weitere Versuche bei zwei Sekunden, verdoppelt sich bei jedem weiteren Fehler und bleibt auf 60 Sekunden begrenzt. FotoSort protokolliert nur den ersten Fehler der jeweiligen Störung. Beim Schließen sichert der Viewer offene Änderungen sofort. Bei einem Schreibfehler kann der Nutzer ausstehende Änderungen der portablen Sicherung und der letzten Position ausdrücklich verwerfen. Für einen Jahreswechsel im Viewer und vor dem Export muss der bisherige Viewer geschlossen sein. Gleichzeitige Schreibinstanzen verhindern.

## Vorschau
Miniatur ca. 160 px, schnell ca. 1024 px, bildschirmangepasst, Originalauflösung auf Anforderung. Sofortige schnelle Anzeige, bei Bedarf höhere Qualität. Video-Vorschaubild und Wiedergabe. Asynchrones Prefetching, richtungsabhängig, begrenzter RAM und SSD-Cache, Abbruch veralteter Arbeit. Eingebettete RAW-Vorschau nutzen, wenn geeignet. Leistungsziele siehe PERFORMANCE.md.

## Nichtziele
Keine vollständige Fotoverwaltung, keine automatische KI-Qualitätsbewertung, keine automatische Löschung, keine CEWE-spezifische Integration in 1.0. Normale Ordner bleiben ohne App nutzbar.

## Verbindliche Abnahmekriterien
Die Nullwerte gelten für alle geprüften Szenarien; Tests sind kein Beweis universeller Fehlerfreiheit.
- AK-01: Keine Änderung an Quellen (Inhalt, Namen, Struktur und schreibbare Metadaten; systembedingte Lesezugriffszeiten ausgenommen).
- AK-02: Keine Überschreibung vorhandener Medien.
- AK-03: Keine unverifiziert als erfolgreich gemeldete Kopie; Größe und SHA-256 stimmen überein.
- AK-04: Keine erneute Kopie identischer bereits vorhandener Inhalte, einschließlich aussortierter Dateien.
- AK-05: Keine stille Zuordnung bei erkennbar unsicherem Datum; Herkunft und Unsicherheit sichtbar.
- AK-06: Kein Verlust vorhandener Medien bei Abbruch oder Wiederaufnahme.
- AK-07: Nach Prozessabbruch konsistenter Wiederanlauf ohne doppelte Veröffentlichung.
- AK-08: Undo/Redo stellt Dateiposition, Gruppen und Sichtungszustand vollständig wieder her oder meldet Konflikt ohne Überschreibung.
- AK-09: Vorgeladene Vorschau p95 < 50 ms.
- AK-10: SSD-gecachte Vorschau p95 < 100 ms.
- AK-11: Kalte Standardvorschau p95 < 300 ms.
- AK-12: Sichtungsfortschritt und Auswahl nach Neustart vollständig wiederhergestellt, soweit Medien unverändert vorhanden sind.
Leistungsziele gelten unter dokumentierten Testbedingungen; Änderungen bedürfen einer begründeten Entscheidung nach Messung. Nie eine Aktion auf ein anderes Medium als das eindeutig angezeigte/ausgewählte anwenden; bei noch nicht passender Vorschau Aktion sperren.

## Bedienabläufe
1. Import: Quelle, Jahresziel und Jahr wählen; Analyse mit Konflikten, Speicherbedarf und Datumsunsicherheiten prüfen; bestätigen; kopieren/verifizieren; Bericht; Sichtung öffnen.
2. Sichtung: letzten Stand öffnen; navigieren; behalten, vormerken oder aussortieren; Entscheidung speichern; bei Behalten/Aussortieren automatisch weiter, am Tagesende zum nächsten Tag. Vormerkung bleibt unabhängig vom Sichtungszustand.
3. Vergleich: Zwei Fotos im Dateibaum auswählen, synchron zoomen und den Ausschnitt verschieben, mit ← und → oder den Schaltflächen zwischen benachbarten, nicht aussortierten Fotos blättern. Die Markierung im Dateibaum folgt dem linken Foto. „Am Ordnerende stoppen“ ist standardmäßig aktiv. Ohne Haken kann das Paar die Ordnergrenze überschreiten. Beim Aussortieren des linken Fotos im Dateibaum rückt das rechte Foto nach links und das nächste zulässige Foto erscheint rechts. Wenn kein vollständiges Paar mehr möglich ist, schließt sich der Vergleich.
4. Wiederaufnahme: Jahresziel öffnen, Journal abgleichen, offene Konflikte melden, letzte gültige Auswahl wiederherstellen.
5. Datumskorrektur: Zieltag wählen, Konflikte prüfen, zusammengehörige Medien im Ziel verschieben, Zuordnung protokollieren; keine Metadatenänderung.
6. Bestehende Ordner: Jahresziel oder Tagesordner öffnen, Medien erfassen, vorhandene aussortiert-Struktur respektieren, fehlende benötigte Ordner anlegen; keine automatische Umorganisation von Medien ohne Bestätigung. Beim Öffnen und nach erfolgreichen Dateiaktionen räumt FotoSort im Arbeitsjahr leere ungesperrte Tagesordner und gegebenenfalls ihren leeren Unterordner für aussortierte Medien auf. Einziger zulässiger Dateiinhalt sind verifizierte Finder-Metadaten `.DS_Store`. Gesperrte Ordner sowie Ordner mit anderen Dateien bleiben erhalten. Leere Zeitraumverzeichnisse bleiben verfügbar.

## Historischer Plan 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale zweisprachige HTML-Hilfe im Standardbrowser aus dem Hauptprogramm; Deutsch initial, Englisch per Link. Dynamische Tastaturhilfe im Viewer bleibt eigenständig.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.

- Ergänzung 1.1.0: vollständige deutsche und englische Benutzeroberfläche einschließlich Steuerprogramm, Viewer, Dialogen, Statusmeldungen und dynamischer Tastaturhilfe; gemeinsame Sprachwahl und passende Offline-Hilfe. Interne Dateipfade, Statuscodes und gespeicherte Themenbezeichnungen bleiben sprachunabhängig unverändert. Umsetzung und Abnahme stehen aus.

## Erweiterungen ab 1.1.1
Persistente Bildvergrößerung in Hilfe und Website; expliziter GPS-Link im Standardbrowser (Google Maps erhält Koordinaten erst beim Öffnen); vollständige Metadaten strukturiert darstellen. PDF und weitere Formate, Medienvorbereitung und Deinstallation gemäß DEVELOPMENT_PLAN.md. Originalschutz gilt auch bei Konvertierung und Deinstallation.


## Objektretusche 1.3.0

- Mehrere Objekte per Klick oder Pinsel markieren; mit Radierer, Rückgängig und Wiederholen korrigieren. Zugehörige Schatten mit auswählen.
- Original/Auswahl und Ergebnis nebeneinander, synchroner Zoom und Verschiebung mit Option-Ziehen; separate Vorschau vor Übernahme.
- Lokale LaMa-Inferenz über Core ML, zusätzliche präzise Auswahl über die öffentliche macOS-27-Vision-Schnittstelle. Keine Foto-Übertragung und keine Cloudpflicht.
- Nur das bereits geprüfte Ergebnis in voller Ausgabeauflösung als neue `-retouch.png`-Kopie speichern; bestätigtes Ersetzen einer vorhandenen Bearbeitungskopie bleibt möglich.
- Quelle und Orientierung bei Übernahme und Export prüfen; leere/vollflächige Auswahl, fehlendes Modell und Abbruch sicher behandeln.
- Ergänzungen sind Schätzungen: insbesondere regelmäßige Fugen, Schrift, feine Strukturen und große verdeckte Bereiche können abweichen. Die Vergleichsvorschau ist Teil der Abnahme.

### Präzisierungen 1.3.0, Build 3

O startet die Objektentfernung. Kanten und Ecken dürfen keine schwarze
Fensterumgebung als Retuschekontext übernehmen. Der manuelle Wischfinger
verschiebt vorhandene Farben lokal entlang des Strichs, bietet Größe/Stärke,
Undo/Redo/Reset und eine vollständige Vorschau vor sicherer separater PNG-Ausgabe.
D/M/I/? nutzen freiwerdenden Bildschirmplatz; der Bildzoom bleibt erhalten.

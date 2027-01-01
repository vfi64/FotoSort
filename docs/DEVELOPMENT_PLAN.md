# Entwicklungsplan

## 1.5.5, Build 69

Die gespeicherte Quelle beim Upgrade von 1.5.4 übernehmen. Angelegte Jahres- und Zeitraumprojekte nach einem abgebrochenen Erstimport in der Übersicht behalten.

## 1.5.5, Build 68

Projektliste und Import-Einstellungen getrennt speichern. Cache-Zwischenstände und die Erkennung derselben SMB-Freigabe nach erneutem Einhängen prüfen.

## 1.5.5, Build 67

- Projektübersicht und Importfenster teilen die Gestaltung. Nachimport mit Vorschau, Fortschritt, Abbruch und Wiederholungsoption bei ausbleibendem Fortschritt.
- Lokale Prüfsummen zwischenspeichern und bei unveränderter Datei-Identität wiederverwenden. Kopien und Importjournal weiterhin verifizieren.

## 1.5.5, Build 66

- Fotojahre und Zeitraumprojekte als Einstieg. Vorhandene Einstellungen werden lokal übernommen. Projektliste und Quellpfade bleiben in den Mac-Einstellungen.
- Die Prüfung des Jahresimports verwendet den tatsächlichen Jahresordner. Abgeschlossene Journaleinträge dienen nach einem Umzug weiterhin der Duplikaterkennung. Offene Einträge mit alten Pfaden erfordern eine gesonderte Prüfung.

## 1.5.4, Build 65

- Die Viewer-Korrekturen aus PR #58 paketieren. Aufnahmedaten bleiben bei Umbenennungen und Änderungen an Themenordnern erhalten. Beim Verschieben in den Papierkorb bleiben die Aufnahmedaten der übrigen Dateien verfügbar.
- Nach einem leeren Live-Video-Filter zur vorherigen verfügbaren Arbeitsposition zurückkehren. Im Modus „Manuell“ den Aufklappzustand der vorübergehend ausgeblendeten Ordner wiederherstellen.

## 1.5.3, Build 64

- „Nur Live-Videos (iPhone)“ lässt sich mit dem Sichtungsstatus kombinieren. Die bestehende Ermittlung der Aufnahmezeiten liest bei MOV-Dateien auch die QuickTime-Inhaltskennung.
- Den Ablauf vom Filtern bis zum gemeinsamen Rückgängigmachen mit synthetischen Testdateien prüfen. Die Praxisabnahme erfolgt im Fotojahr 2026.

## 1.5.2, Build 63

- Den in Build 62 praktisch bestätigten MP4-Tonspur-Fix für 1.5.2 paketieren.

## 1.5.1, Build 61

- Release-Stand der Version 1.5.1. Die Videodrehung ist in direkt geöffneten Ordnern und im Zielprojekt für dieselben Formate verfügbar.

## 1.5.1, Build 60

- Dieselben Regeln für Drehen, Spiegeln und Ersetzen der ausgewählten Bilddatei im Zielprojekt und im direkt geöffneten Ordner anwenden.

## 1.5.1, Build 59

- HEIC-Ausrichtung für den Viewer speichern, wenn ImageIO das verlustfreie Einbetten ablehnt.

## 1.5.1, Build 58

- Ziehbare Trennlinie für Licht und Farbe, Bildfilter und Schärfen. Hochskalieren eines Standbilds mit Lanczos oder bikubischer Interpolation.

## FotoSort 1.3.11 – Builds 47 und 48

- **Build 47:** Standbilder am Videoende, Tagesverzeichnisse anlegen und duplizieren, Pfeilnavigation nach einer Mehrfachauswahl.
- **Build 48:** Zweisprachige Befehlsübersicht für App, Website und Druck.
- Farbeimer und Freistellen bleiben ein eigener Auftrag mit gesonderter Freigabe.

## FotoSort 1.3.10 – Builds 44 bis 46

Ausgangspunkt ist Build 43 mit der Korrektur für neue Sonderverzeichnisse. Build 46 ist der Stand für die Veröffentlichung. Die Paketprüfungen liefen mit synthetischen Testmedien. Die Freigabe für Merge und Veröffentlichung ist erteilt.

- **Build 44:** Cursor nach dem Löschen, Vorschau am beweglichen Ende der Umschalt-Auswahl, Rück- und Vorwärtssprung. Sonderverzeichnisse erhalten physische `SD-`-Namen mit optionaler Umstellung pro Arbeitsjahr. Viewer, Import und Export berücksichtigen alte und neue Pfade. Zeitraumnamen erhalten im Export einen Datumspräfix.
- **Abnahme Build 44, Volker, 19.12.2026:** bestanden. Cursor unter „Aktuell“, Umschalt-Auswahl, Rücksprung mit ⌘⌥5 und ⌘⌥6 auf deutscher Tastatur, gleichnamige Ordner, SD-Umstellung und Reihenfolge im CEWE-Export geprüft. Die Leerzeichen stammten aus dem selbst angelegten Zielordner.
- **Offen aus Build 44:** Volkers ursprünglich beobachteter Cursorfall beim Löschen konnte bisher nicht reproduziert werden. Der Löschcursor bleibt außerhalb des Umfangs von Build 45.
- **Build 45:** Rechteckauswahl für Einzelbilder, Kopieren in Originalauflösung und Beschneiden mit dem bestehenden Speicherdialog. Ersetzen nur für geprüfte Formate. Dateibaum, Videos und PDF behalten ihre Bedienung.
- **Build 46:** Ein Bild aus der Zwischenablage im gleichen oder einem anderen Einzelbild platzieren, verschieben, frei oder proportional skalieren und drehen. Schwarz-weiß gestrichelte Auswahl mit Rücksicht auf „Bewegung reduzieren“. Bei JPEG oder HEIC ein Ausgabeformat je Kopie wählen, bei anderen Zielbildern PNG. Der ursprüngliche Cursorfall beim Löschen bleibt offen.


## FotoSort 1.3.9 – Builds 39 bis 42

Ausgangspunkt ist 1.3.8, Build 38. Das [Bedienkonzept](BEDIENKONZEPT.md) enthält die fachlichen Entscheidungen. Alle Builds entstehen auf einem Entwicklungszweig. Zu jedem Build gehören reproduzierende Tests auf dem vorherigen Stand, ein grüner Kit-Check, ein vollständiger Paketlauf mit synthetischen Testmedien und ein DMG zur Abnahme. Merge und Veröffentlichung folgen nach der Freigabe des letzten abgenommenen Builds.

| Build | Umfang | Abnahme |
| --- | --- | --- |
| 39 | Ordner-Undo nach R, X und Y, Hinweis für Ausrichtung nur in FotoSort, einheitlicher Papierkorb mit Undo und Redo, endgültiges Löschen mit Bestätigung, Umbenennen in der Zeile, bildschirmfüllende Bearbeitungsfenster mit gespeicherter Größe | Codeprüfung und praktische Abnahme |
| 40 | HDR-Videoschnitt mit Ausgabeprüfung, einheitliche Zoom- und Verschiebegesten und Tastenkürzel | Praktische Abnahme |
| 41 | Reproduzierende Matrix für Auswahl und Arbeitsposition, gemeinsame Zielauflösung und Ausführung der Datei-, Ordner- und Sichtungsbefehle einschließlich Ziehen | Codeprüfung und praktische Abnahme |
| 42 | Auswahlregeln, sichtbare Arbeitsposition, einheitliche Menüs, Rückfragen und Statusmeldungen, neues Viewer-Gesamtbild mit einzeiliger Iconleiste | Codeprüfung und praktische Abnahme |

Build 39 behält die Cursorregel aus Build 37 für Papierkorb-Aktionen. Ab Build 41 orientiert sich der gemeinsame Befehlsweg an der Arbeitsposition. Build 40 belässt U und V für HDR-Video auf dem abgenommenen Stand. Kann beim reinen Kürzen die Schnittgenauigkeit ohne Neukodierung nicht belegt werden, verwendet der Export den geprüften HDR-Weg mit Neukodierung.

### Build 42

- Die Arbeitsposition bleibt bei Mehrfachauswahl und beim Wechsel der Vorschau erhalten. Der Dateibaum zeigt sie mit einem Strich am linken Rand.
- Filterwechsel nutzen die Position in der vollständigen Baumreihenfolge. Aussortieren und Zurücklegen verwenden auch im Kontextmenü den gemeinsamen Befehlsweg.
- Für das endgültige Löschen und Entfernen leerer Ordner ist „Abbrechen“ der Standard. Ordnertransfers ohne Konflikt laufen direkt.
- Die praktische Abnahme umfasst die Auswahlregeln im echten Arbeitsjahr sowie die ausstehende Medienprüfung aus Build 40.

### Build 41

- Der gemeinsame Befehlsweg bestimmt das Ziel aus Dateibaum, Bildfokus oder ausdrücklichem Kontext- und Ablageziel. Vorhandene Prüfungen für verriegelte und unsichere Pfade gelten weiter.
- Die Arbeitsposition orientiert sich an der sichtbaren Reihenfolge vor dem Vorgang. Dateibefehle behalten eine unbetroffene sichtbare Position. Muss die Auswahl weiterwandern, sucht FotoSort von dort nach unten und dann nach oben. Der Filter bleibt aktiv. Bei verschobenen Tagesordnern werden die Ziele markiert und die Vorschau folgt der weiterhin vorhandenen Arbeitsdatei.
- Offene Abnahme aus Build 40: echte iPhone-HEIC beim Drehen und im Fotobuch-Export, iPhone-HDR-Video bei Ausschnitt und Drehung sowie die Ansicht in QuickTime. Der Bericht vom CoreMedia-Absturz in Build 39 zeigt einen Fehler in Apples Wiedergabe-Routing. Ein Wiederauftreten mit dem Arbeitsjahr ist weiterhin praktisch zu prüfen.

### Build 40

- Der Papierkorb verarbeitet bei gemischter Auswahl die ausdrücklich markierten Dateien. Ordnerzeilen beziehen ihre Inhalte dabei nicht in die Auswahl ein. Das endgültige Löschen setzt eine reine Dateiauswahl voraus.
- HDR-Schnitte nutzen auch beim reinen Kürzen die geprüfte HEVC-Neukodierung mit 10 Bit. Die bildgenaue Wiedergabe in QuickTime für beliebige Schnittpunkte innerhalb einer Bildgruppe ist für Passthrough noch nicht belegt. HLG bzw. PQ und die BT.2020-Farbangaben bleiben erhalten. Die ursprünglichen Tonspuren werden ohne Neukodierung eingesetzt.
- Beim Kürzen eines echten iPhone-HDR-Videos am 30.12.2026 lag die mittlere Farbabweichung bei 0,18 von 1023 Stufen. Der Schnitt war bildgenau. Ausschnitt, Drehung und Ansicht in QuickTime bleiben offen. Außerdem eine gemischte Papierkorbauswahl und die Zoomgesten im Viewer und in den Bearbeitungsfenstern prüfen.

## Build 38 – FotoSort 1.3.8

- R dreht ein Standbild um 90° im Uhrzeigersinn. X spiegelt horizontal, Y vertikal. Die Vorschau zeigt die Änderung sofort. Taste, Werkzeugleiste und Menü verwenden dieselbe Einzeldatei-Regel.
- JPEG, PNG, TIFF und HEIC mit einem Bild erhalten die Ausrichtung direkt in der Arbeitsdatei. FotoSort prüft die Dateisicherheit, sichert Metadaten und ersetzt die Arbeitsdatei atomar. Alte FotoSort-Markierungen gehen einmalig in die gespeicherte Ausrichtung ein. Das Quellarchiv bleibt geschützt.
- RAW, GIF, BMP und andere Container ohne geeignete Ausrichtungsmetadaten behalten die sofortige Ausrichtung in der FotoSort-Vorschau. „Format umwandeln“ übernimmt sie in die konvertierte Kopie.
- Rückgängig und Wiederholen stellen die jeweilige Ausrichtung wieder her. Frühere Einträge zur selben Arbeitsdatei bleiben über den atomaren Wechsel gültig.
- Die Speicherauswahl für die übrige Bildbearbeitung sowie die Drehung von Video und PDF behalten ihre bisherigen Abläufe.
- Automatisiert prüfen: Tastendrücke, Vorschaubild, komprimierte JPEG-Bilddaten, ältere FotoSort-Ausrichtung, Undo/Redo, Metadaten, FotoSort-Export und Wiederimport. Gedrehtes und gespiegeltes JPEG abschließend in CEWE prüfen.

## Build 36 – Release 1.3.6

Die Einzelbuchstaben für Bild- und Videobearbeitungen gelten auch bei Dateibaumfokus, wenn genau eine passende Datei ausgewählt ist. Diese Datei wird vor dem Bearbeiten angezeigt. Mehrfach- und Ordnerauswahl deaktivieren Einzeldateibearbeitungen. Texteingaben bleiben geschützt. Tastatur, Werkzeugleiste und Menüs verwenden dieselbe Zielauswahl. Z öffnet den Videoschnitt, Q bleibt Druckqualität.

Videobild und nachgeladene Zeitleistenbilder dürfen keine Mindestgröße für das Fenster vorgeben. Die Vorschau bleibt innerhalb ihres Bereichs. Tests vergleichen das Fenster vor dem Laden und nach Bedienaktionen sowie die Lage der Bedienelemente bei großen Quer- und Hochformatclips. Die neue Mehrfachauswahl mit Leertaste oder Umschalt-Pfeilen ist noch nicht entschieden und gehört nicht zu diesem Build.


## Build 35 – Bildspeicherung und Videoschnitt

Vom Nutzer freigegeben sind drei Abschlussmöglichkeiten für Bildbearbeitungen und ein separates Videofenster für Zeitkürzung und Bildbeschnitt. Die Speicherauswahl gilt für H/B/S/C/O/P, W, A, E, Drehen und Spiegeln. RAW bleibt eine Kopie. Bestehende Kopien dürfen nur nach Bestätigung überschrieben werden. Quelldatei und Ziel werden vor Veröffentlichung auf unveränderte Identität geprüft. Die HDR-Zusammenführung besitzt weiterhin eine eigene Mehrfachausgabe.

Der Videoeditor bietet Zeitleiste mit Vorschaubildern, Zeitregler und Sekundenfelder, Einzelbildschritte, Ausschnittziehen mit Ecken, Seitenverhältnisse und Ergebnisvorschau. Export als MP4/MOV mit Ton, Fortschritt und Abbruch. HDR-Video wird vor einem Export ausdrücklich abgewiesen. Ein farbtreuer HDR-Videoexport bleibt offen. Build 35 war der erste Testbuild für 1.3.6. Build 36 enthält die Korrekturen für die Veröffentlichung.


## Build 34 – Freigegebener Umfang für 1.3.5

Die Navigation folgt dem Dateibaum in beiden Richtungen. Hinzu kommen die Feldgröße aus Build 33, Tastatur- und Maustests der Umbenennung, ein eigenes Filtersymbol, ein Hinweis beim Abschalten des Filters und lokalisierte Fensterbefehle. Die Regeln ersetzen die einseitige Markierung aus Build 30.

## Build 32 – Korrekturen zur Dateibaumbedienung

- Die Umbenennung startet bei Tages-, Zeitraum- und Sonderordnern in der Zeile. Das Aufnahmedatum bleibt stehen. Escape bricht ab.
- Die Tastatur und das Menü verwenden im Dateibaum dieselbe Auswahl sichtbarer Medien. Die Wahltaste bleibt für das Kopieren beim Ziehen verfügbar.
- Menüreihenfolge, Sichtungsbegriffe, Hinweise zum Fotobuch-Export und Änderungsverzeichnis sind auf den Teststand abgestimmt.
- Später prüfen: Projekteintrag eines manuell angelegten Tages beim Umbenennen mitführen, den Fotobuch-Filter auf Pfade relativ zum Arbeitsjahr begrenzen und bei gemischter Auswahl einen Hinweis geben.

## Build 31 – Ordnen im Dateibaum

- Tagesordner über das Kontextmenü einem Zeitraum zuordnen oder mit ⌃⌘N einen Zeitraum aus der Auswahl anlegen.
- Tages-, Zeitraum- und Sonderordner in der Zeile umbenennen. Bei Tagesordnern bleibt das Datum fest.
- Medien über das Kontextmenü einem Sonderverzeichnis zuordnen.
- Den aktiven Arbeitsbereich markieren. Im Dateibaum mit ⌘A sichtbare Medien auswählen. Das Menü „Fenster“ bietet ⌘W und ⌘M, das App-Menü ⌘H.
- Die separaten Fenster beim Fotojahr 2026 praktisch erproben.

## Build 30 – Bedienplan für den Viewer

- **F und ⌃⌘F** schalten Vollbild. **⌘F** öffnet die Datumssuche. **⌘1–⌘4** und F1–F4 wählen die Sichtungsfilter. 0–3 bedienen die Vorschau. K, G, F5, L, ⇧W, ⌃X, ⌃K und ⌃V entfallen als Viewer-Kürzel.
- Die Leertaste trifft im Dateibaum genau die markierten Dateien. Die separate Werkzeugleiste und die Menüleiste verwenden den zuletzt aktiven Arbeitsbereich im Viewer und dieselbe Zielauflösung. R, X und Y wirken nur auf das Bild bei Bildfokus. Einzeldruck ↓ und „Weiter“ markieren das verlassene Medium als gesichtet. Wiederholungsereignisse und ↑ blättern weiter. Die automatische Markierung erhält keinen Rückgängig-Eintrag.
- „Zeitraum aus Auswahl anlegen …“ erstellt denselben Ordnertyp wie „Neues Zeitraumverzeichnis …“. Auf der Festplatte bleibt die Beschreibung. Die Spanne erscheint im Dateibaum und beim Export. Vorhandene virtuelle Gruppen bleiben lesbar.
- Der Papierkorb erhält gültige Rückgängig-Einträge. Dateibezogene Einträge werden anhand der Dateiidentität aufgelöst. Fehlende oder ersetzte Dateien werden übersprungen.
- Manuell angelegte Tagesordner werden im Arbeitsjahr gekennzeichnet und bleiben beim Öffnen und Leeren bestehen. Bei Ablage an der Jahreszeile eines Zeitraumprojekts werden Projektzeitraum und Zieljahr geprüft. Ziehen in Sonderverzeichnisse speichert die Herkunft wie der Wahltastenbefehl.
- Die Fotobuch-Auswahl umfasst geeignete Dateien außerhalb von `aussortiert`, einschließlich ungesichteter Dateien. Vorschau und Export verwenden dieselbe Auswahlregel. Die Vorschau nennt die Anzahl ungesichteter Dateien. Vorhandene Sternvormerkungen bleiben als Altdaten erhalten.
- Diagnose für einen manuellen Test läuft nur auf Wunsch. Im lokal exportierbaren Bericht stehen Build, Arbeitsbereich, Aktion, Anzahl und Ergebnis.
- Abnahme mit getrenntem Dateibaum und Werkzeugleiste: Drei Dateien markieren, dann „Aussortieren“ in der separaten Leiste klicken. Dieselben drei Dateien müssen betroffen sein wie bei der Leertaste. Zusätzlich Bild A anzeigen, nur Datei B markieren und die Leertaste drücken. Einen Eintrag vor mehreren bearbeiteten Dateien in den Papierkorb legen und das richtige Rückgängig-Ziel prüfen. Einen manuell angelegten Tag füllen, leeren und erneut öffnen.


## FotoSort 1.3.3 – freigegebener Umfang

Basis ist das veröffentlichte FotoSort 1.3.2, Build 21. Der Schutz der Quelle,
die normalen Arbeitsordner, der rückgängig machbare Sichtungsvorgang und die
datierte Ordnerstruktur im Export bleiben maßgeblich.

1. **README.** Englische Einstiegsseite mit verlinkter deutscher Fassung. Beide
   zeigen Steuerprogramm und Viewer anhand der vorhandenen synthetischen
   Aufnahmen der jeweiligen Sprache. Der Installationslink verweist auf den
   zuletzt veröffentlichten Release.
2. **Sichtung und Fotobuch-Auswahl.** Ungesichtet, behalten und aussortiert sind
   unterscheidbar. Die Fotobuch-Vormerkung ist unabhängig und direkt exportierbar.
   Beim Weiterblättern mit ↑ oder ↓ wird das verlassene ungesichtete Medium
   außerhalb von „aussortiert“ als behalten markiert. Bestehende Aussortierungen
   werden übernommen.
3. **Mitnehmbarer Projektstand.** Sonderverzeichnistypen, Sperren, Gruppen und
   letzte Medienposition sollen im Arbeitsjahr mitgeführt werden. Frühere
   Einstellungen können beim ersten Öffnen am bisherigen Ort übernommen werden.
   Behalten und Fotobuch-Vormerkungen werden zusätzlich in der Projektdatei
   gesichert. Die Prüfung reservierter Sonderordnernamen verwendet das
   geöffnete Arbeitsjahr. Fensterlayout und Zoom gehören zum jeweiligen Mac.
4. **Verzeichnisregeln.** Die Arbeitsnamen von Zeitraumverzeichnissen bleiben
   bestehen. Die Dateibaumanzeige und der Export erhalten ihre Datumspräfixe
   wie bisher. Die genehmigte Bereinigung leerer offener Tagesverzeichnisse ist
   ausdrücklich in der Spezifikation beschrieben.
5. **Viewer.** Die Standardreihenfolge berücksichtigt die Aufnahmezeit nur
   innerhalb desselben Ordners. Ordner behalten ihre bisherige Einordnung.
   Gleichzeitige und undatierte Aufnahmen verwenden eine stabile Namensreihenfolge.
   Zwei im Dateibaum ausgewählte Fotos lassen sich mit synchronem Zoom und
   Ausschnitt vergleichen. ← und → verschieben das Paar um ein Foto. Der
   Dateibaum hebt das linke Foto hervor. „Am Ordnerende stoppen“ ist beim
   Öffnen eingeschaltet. Die Viereransicht und Änderungen direkt im Vergleich
   bleiben Optionen.

### Build 24 und Freigabe von 1.3.3

- Aussortieren überspringt bereits aussortierte Medien. Im selben Tages- oder
  Sonderverzeichnis öffnet sich der Unterordner „aussortiert“, sofern der Filter
  ihn zeigt. Beim Ordnerwechsel folgt die Ansicht „Aktuell“ dem nächsten Medium.
- Pfeiltasten und Schaltflächen im Vergleich verwenden dieselbe Auswahlregel.
  Nach dem Aussortieren des linken Fotos rückt das rechte nach links und das
  nächste zulässige Foto erscheint rechts. Bei weniger als zwei passenden Fotos
  endet der Vergleich.
- Build 25 schreibt die Dateiattribute sofort und fasst Änderungen der portablen
  Sicherung und der letzten Position nach 0,5 Sekunden Ruhe zusammen. Der Viewer
  sichert beim Schließen sofort. Für einen Jahreswechsel im Viewer und vor dem
  Export muss der bisherige Viewer geschlossen sein. Bei einem Schreibfehler
  bleiben die Änderungen zur Wiederholung vorgemerkt.
- Build 26 begrenzt das Aufschieben der Sicherung auf fünf Sekunden. Build 27 erhöht den Abstand bei wiederholten Fehlern ab zwei Sekunden bis auf höchstens 60 Sekunden und protokolliert den ersten Fehler je Störung. Beim Schließen
  oder Beenden kann der Nutzer ausstehende Änderungen der portablen Sicherung
  und der letzten Position ausdrücklich verwerfen. Am Medium gespeicherte
  Entscheidungen bleiben erhalten. Die Release-Vorprüfung prüft beide
  Schließfälle, die Bündelung und die Zeitgrenze am Paket.
- Vor der Veröffentlichung von 1.3.3 Schreibzeiten auf einem externen Datenträger messen.
- Die Wirkung der Tastenwiederholung und die Gruppierung automatischer
  Sichtungsentscheidungen für „Rückgängig“ erfordern eine Entscheidung des
  Projektinhabers. Aktionen für das rechte Vergleichsfoto folgen als eigener
  Arbeitsschritt.

### Spätere Optionen aus der Releasebesprechung

- Vier Fotos vergleichen oder Aktionen direkt im Vergleich ausführen.
  Diese Erweiterungen anhand eines realen Serien-Workflows priorisieren.
- Sichtungsfortschritt und vorgemerkte Buchauswahl je Tag und Projekt anzeigen.
- Die gemeinsame Behandlung von Live-Photo-Paaren ist zurückgestellt. Bei der Zählung am 30.12.2026 waren 34 von 63 MOV-Dateien Live-Videos bei 2586 Fotos. Der Filter deckt den Hauptbedarf ab, einzelne Live-Videos gesammelt auszusortieren. Begleitdateien und RAW/JPEG getrennt bewerten.
- Virtuelle Tagesgruppen und echte Zeitraumverzeichnisse verständlicher erklären.
  Mehrjahresansicht sowie übersetzte Anzeigenamen für Systemordner ohne
  physische Umbenennung anhand realer Nutzung bewerten.
- Physisch datierte Zeitraumordner gesondert bewerten, falls die Sortierung der
  Arbeitsordner im Finder oder in einer anderen Anwendung gebraucht wird.
- Finder-Tags als optional sichtbare Ergänzung für die Fotobuch-Vormerkung
  prüfen. Die Portabilität und die vorhandenen Tags berücksichtigen.

### Tutorialvideos – zurückgestellt

Nach Freigabe und anhand des dann veröffentlichten Stands sind je ein Kurzvideo
zu Schnellstart, Dateibrowser und Bildbearbeitung auf Deutsch und Englisch
vorgesehen. Sprechertext und Untertitel gehören zu jeder Fassung. Der Schnellstart
führt von Installation und Import über Sichtung, Formatwahl, Konvertierung, Drehen
und Videostandbild bis zum Export. Der Dateibrowser erklärt Symbole, Ordnerarten und
Einordnung sowie Maus und Tastatur. Das Bildbearbeitungsvideo zeigt die verfügbaren
Werkzeuge an einem Beispiel. Aufnahmen mit synthetischen Medien und kurzen
vertikalen Ausschnitten verwenden. Private Pfade und leere Icons vermeiden.

## Ist-Stand 1.3.0, Build 7 (13.12.2026)

Die implementierte Oberfläche verwendet Swift/AppKit. Das Repository ist öffentlich.
Ohne gespeicherte Sprachwahl startet die App auf Englisch; Deutsch und Systemmodus
sind auswählbar, persistent und werden beim nächsten Programmstart wirksam.
Die gemeinsame Quelle `docs/help-content.json` erzeugt Offline-HTML-Hilfe und
Webseiten DE/EN; die App öffnet die Hilfe im Standardbrowser, nicht in WKWebView.
Frühere Abschnitte zur geplanten Version 1.1.0 sind historische Planstände.
Sie belegen weder Implementierung noch Abnahme. Originalschutz und anwendbare
Abnahmekriterien gelten weiter. Reales Fotojahr, CEWE und weitere Macs bleiben offen.

1. Repository und Werkzeuge eingerichtet (Auftrag 0001).
2. Anforderungen akzeptiert; Dokumentation erstellen und prüfen (0002).
3. Dokumentation committen und ins private Remote übertragen.
4. Qualitätsreview der Spezifikation: Akzeptanzkriterien, Risiken, Bedienabläufe, Testfreigaben und Messverfahren (0004).
5. Swift-Prototyp: Metadaten, HEIC/JPEG/ARW/MOV/MP4/PNG, Vorschau und Messung mit lokalen Testmedien.
6. Sicherer Import, Zielstruktur, Duplikate, Journal und Wiederaufnahme.
7. Dateibrowser, Bild-/Videovorschau, Tastaturhilfe, Zustände, Undo/Redo.
8. Begleitdateien, RAW-JPEG, vorhandene Ordner und manuelle Zuordnung. Gemeinsame Behandlung von Live-Photo-Paaren zurückgestellt.
9. Vergleich, Fotobuch-Vormerkung, Optimierung und Wiederherstellung.
10. Abnahmetests, App-Paket, Installation und Bedienungsanleitung.

Jede Phase mit konkretem Ergebnis und notwendiger Prüfung abschließen. Keine privaten Medien in Git. Direkte lokale Codex-Bearbeitung ist für diesen Abschnitt freigegeben; next nur bei technischer Notwendigkeit. Lokale Aufträge und Rohberichte bleiben in Download/. Keine Kit-/Cockpit-Laufzeitabhängigkeit der App; Entwicklungssteuerung durch Kit 1.4.1, Cockpit-Anbindung separat offen.

Nach dem Prototyp Messwerte und offene technische Entscheidungen dokumentieren, bevor der sichere Import implementiert wird. Phasenfreigaben gemäß TEST_PLAN.md.

## Historischer Plan 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale verlinkte HTML-Hilfe im Standardbrowser mit Kapitel- und Zurück/Vorwärts-Navigation; Steuerfenster und Viewer, Schnellstart, Sicherheit und Fehlerbehebung. Deutsch/Englisch vollständig, initial Englisch, persistente Sprachwahl; keine Umbenennung bestehender Ordner.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.


Release: versioniertes Buildskript und scripts/release.py; Vorpruefung vor --publish, Wiederaufnahme mit identischem Commit und DMG. Kit-Integration abgeschlossen; nativer Build lokal, generische CI prüft Governance.

## FotoSort 1.1.0 — agreed development scope

Baseline: released 1.0.1. Preserve existing viewer behavior, original-media
protection, verified copying, deduplication and reversible target operations.
Use the existing native build and Kit workflow; do not extend the Kit.

### 1. Import and control window

- Select a recursive source directory and allow incremental imports of new files.
- Keep free target selection and photo-year selection. Place media dated outside
  the selected year in a dedicated `Andere-Jahre` directory inside that year,
  alongside day and theme directories. Preserve actual dates, distinguish unknown
  dates, and include this directory in deduplication and viewer navigation.
- Analyze automatically before import; retain analysis results after import and
  display import results below them. Preserve safety checks and cancellation.
- Use one viewer launch button (`Viewer starten`); move log access to a menu.
- Propose logo alternatives and placement for owner review before adoption.

### 2. Help, localization and lifecycle

- Help button and menu open a separate, concise instructional help window for
  control and viewer, with chapter links and compact browser navigation.
- Provide professional startup and About views with author, version, actual
  license and repository reference; no email addresses or artificial delay.
- English by default; selectable, persistent German and English localization of UI, help
  and operation. Never rename existing folders merely on language change.
- Closing the control window requests confirmation and closes the viewer safely;
  protect active imports and conversions.
- Repair Ctrl+Cmd+F fullscreen and move the help entry to the Zoom section.

### 3. Website

English-first bilingual illustrated static website explaining motivation, purpose,
architecture and use. Include clear screenshots of both windows using synthetic
media and paths. No personal data, tracking or external runtime dependencies.
Keep private/local until the owner explicitly approves public publication.

### 4. Delivery and verification

Implement import/control first, then help/localization/lifecycle, then website.
Verify incremental imports, other-year and unknown-date accounting, deduplication,
source immutability, cancellation and existing viewer regressions. Verify both
languages and window behavior on macOS. Run the existing native build gate before
integration of native changes. Keep version 1.0.1 until release preparation;
exercise the configured Kit version anchor when preparing 1.1.0. Cockpit
registration is separate from the application and from the next protocol.

## Ergänzungen zur Qualität und Praxisbewährung 1.1.0
- Vor jeder Integration betroffene Dokumente mit Quellcode, Tests und Release-Stand abgleichen; geplante, implementierte, getestete und freigegebene Funktionen unterscheiden. Bestehende Dokumente als kanonische Quellen verwenden; redundante Planabschnitte bei nächster inhaltlicher Änderung konsolidieren.
- Architektur gezielt vor Erweiterungen prüfen; nur bei konkretem Nutzen modularisieren. Kit unverändert lassen.
- Vor Release CEWE-Import repräsentativer konvertierter Medien, Datenträgerwechsel/Wiederaufnahme und Installation auf weiteren verfügbaren Macs prüfen; fehlende praktische Nachweise offen ausweisen.
- Ein vollständiges reales Fotojahr bearbeiten und aktive Vorbereitungszeit einschließlich CEWE-Nacharbeit erfassen. 2–3 Stunden sind eine Hypothese, kein zugesicherter Wert. Keine zusätzliche Messinfrastruktur ohne Bedarf.

### Stand Andere-Jahre (10.12.2026)
Implementiert in 0108, nativer Build und Kit-Codeprüfung in 0109 bestanden. GUI laut Anwender augenscheinlich korrekt; keine vollständige Praxisabnahme aller Bedienfälle. Version bleibt bis Releasevorbereitung 1.0.1.

### Stand Funktionssicherheit (10.12.2026)
Vollbildkorrektur, bereinigte Tastaturhilfe und gemeinsamer sicherer Programmabschluss implementiert (0114–0117). Nativer Build und Kit-Codeprüfung bestanden; Anwender meldet GUI in 0116 und Abschlussprüfung in 0117 positiv. Nächster Abschnitt: Logoentwürfe zur Auswahl, Icon, Splash und About.

### Stand Steuerfenster (10.12.2026)
Neues Logo und App-Icon, Steuerfenster und Hover-Hinweise in 0119–0132 umgesetzt. Anwender hat 0132 abgenommen und Remote-Sicherung freigegeben. Nächster Abschnitt: Splashscreen und About-Fenster, danach Hilfe, Internationalisierung, Projektwebsite und Releasevorbereitung.

### Stand About (0136)
Natives About-Fenster abgenommen. Vor HTML-Hilfe: Kit/DPA und deterministische Dokumentationsgenerierung untersuchen. Splashscreen nicht vorgesehen.

### Dokumentationsautomatisierung (0138)
Erste deterministische Projektion und CI-Prüfung; DPA-Hook, gemeinsame Hilfe-/Website-Inhalte und Diagramme bleiben offen.

Gemeinsame zweisprachige Inhaltsbasis und erste HTML-Projektionen; vollständige Hilfe, App-Einbindung und Website folgen.

## Stand nach 0162 / Menükorrektur 0163

- Hilfe und zweisprachige GUI vom Owner grundsätzlich abgenommen; Menü Hilfe zuletzt (rechts) noch visuell prüfen.
- Englisch initial; Systemmodus Deutsch bei deutscher Systemsprache, sonst Englisch. Splashscreen bewusst entfallen.
- Offen: Integration, Datenschutzprüfung einschließlich Historie und Bildquellen, zweisprachige GitHub Pages aus gemeinsamer Quelle, Release 1.1.0 mit DMG und SHA-256, externe Installation, CEWE-Praxistest, Datenträgerwechsel/Wiederaufnahme und Zeitmessung am realen Fotojahr. Cockpit separat.

Owner accepted the residual privacy risk of historical local paths after review 0175. Keep original history and existing repository; no rewrite or deletion. Website projection implemented for local review; Pages and release remain pending.

## Verbindlicher Releaseplan ab 11.12.2026 (ersetzt ältere offene Statusangaben)

- 1.1.0: veröffentlicht; zweisprachige Website und Hilfe verfügbar. Historische lokale Pfade: Restrisiko vom Owner akzeptiert, keine Historienumschreibung.
- 1.1.1: klickbare persistente Lightbox mit Schließkreuz, GPS-Kartenlink auf ausdrücklichen Klick, strukturierte vollständige Metadaten.
- 1.1.2: PDF-Import, Vorschau, Rotation und Konvertierung mit expliziter Mehrseitenbehandlung; zusätzliche Bild-/Videoformate anhand nativer Unterstützung und CEWE-Kompatibilität prüfen.
- 1.1.3: Video-Standbilder, Spiegeln, Aufnahmedatum der Arbeitskopie korrigieren, Druckqualitätsbewertung; keine allgemeine Bildbearbeitung duplizieren.
- 1.2.0: sichere Deinstallation mit optionalem Einstellungserhalt, vollständige Praxisvalidierung (CEWE, weiterer Mac, Datenträgerwechsel, reales Fotojahr und Zeitmessung).
- Je Release: zweisprachige Dokumentation, notwendige Tests, Kit-Gates, lokale Abnahme vor Veröffentlichung. Weitere Funktionen nur bei belegtem Nutzen.
- Deinstallation: ausschließlich eindeutig app-eigene Pfade nach Inventur, Vorschau und Bestätigung; bevorzugt Papierkorb, keine Nutzermedien, keine Hintergrunddienste, laufende Arbeiten schützen.
- Status 1.1.1: Implementierung und lokale GUI-Abnahme bestätigt; Release und mobile Online-Prüfung offen. Cockpit separat.

## Stand Auftrag 0190
1.1.1 veröffentlicht und verifiziert (0189). 1.1.2: Import/Sichtung PDF, TIFF, BMP und weitere Videocontainer; PDF-Gesamtdrehung und PNG-Export im ersten Teil. Einzelseiten, Exportoptionen und Codec-Abnahme noch offen.

## Architekturmodernisierung bis 1.2.0

Verbindliches Entwicklungsziel: produktiven Swift-Code professionell modularisieren,
inkrementell und ohne funktionale Regressionen. Architektur vor 1.2.0 abnehmen;
keine vollständige Neuentwicklung und keine unnötigen Frameworks.

- Istarchitektur, Abhängigkeiten, Dateigrößen und Buildgrenzen erfassen.
- Verantwortlichkeiten trennen: Domänenmodelle, Import, Dateisicherheit,
  Metadaten, Medienformate, PDF/Bild/Video-Verarbeitung, Persistenz,
  Lokalisierung, AppKit-Oberfläche und Anwendungskoordination.
- Kleine kohäsive Komponenten mit expliziten Schnittstellen, gerichteten
  Abhängigkeiten, Werttypen und typisierten Fehlern bevorzugen.
- Protokolle und Dependency Injection nur an sinnvollen Austausch- und Testgrenzen.
- UI-Zustand auf dem MainActor; Hintergrundarbeit mit klarer Isolation,
  strukturierten Swift-Concurrency-Mechanismen und kontrollierter Abbruchlogik.
  Swift-6-Concurrency-Diagnostik schrittweise prüfen; keine pauschalen unchecked-Sendable-Ausnahmen.
- Gemeinsame Formatdefinitionen und Sicherheitsregeln als eindeutige Quellen;
  Duplikate zwischen Importer, Viewer und Tests abbauen.
- Swift Package Manager und Modulgrenzen auf Nutzen und Build-Kompatibilität prüfen;
  keine erzwungene SwiftUI-Migration. Bestehende AppKit-Bedienung erhalten.
- In kleinen überprüfbaren Schritten extrahieren, vorhandene Regressionstests nutzen,
  nur notwendige neue Tests ergänzen. Originalschutz, Sperren, atomare Publikation,
  Zweisprachigkeit, Offlinebetrieb und Releaseprozess unverändert gewährleisten.
- Architekturübersicht und Abhängigkeitsdiagramm aus gepflegter Quelle ableiten.
- Abnahme: dokumentierte Modulgrenzen, keine zyklischen Modulabhängigkeiten,
  reproduzierbarer Build, erfolgreiche relevante Tests und GUI-Abnahme.

Releasefolge bleibt 1.1.2 (Medienformate), 1.1.3 (Medienvorbereitung),
1.2.0 (Architekturabnahme, Deinstallation und Produktvalidierung).
Architekturarbeiten können bereits in 1.1.2/1.1.3 beginnen.


- Formatstatus: neutrales Haken-/Kreuzsymbol direkt nach Sichtungsbullet, auch bei aussortierten Dateien. Zielformate JPEG, PNG, HEIC, MP4; keine Codec-Garantie.

- 1.1.2: RAW-Formatabdeckung Canon CR2/CR3/CRW, Fujifilm RAF, Panasonic RW2, OM System ORF, Nikon NRW und Sony SR2/SRF zusätzlich zu NEF/ARW/DNG; Unterstützung erst nach Referenztests bestätigen. Pentax PEF und weitere Modelle separat prüfen.

## 1.1.3 – Export des vorbereiteten Arbeitsbaums (geplant)
- Steuerfenster: Export in frei wählbares Zielverzeichnis, Standard nur behaltene Medien im gewünschten Zielformat. Zwei unabhängige Filter: alle, kompatible oder nicht kompatible Dateiformate; alle, ausgewählte oder aussortierte Dateien. Neun Kombinationen mit dynamischer Vorschau. Relative Ordnerstruktur erhalten, leere Ordner weglassen; keine internen Statusdateien oder Cache-Dateien exportieren.
- Vorab Anzahl, Größe, Ziel, ausgelassene Dateien und Konflikte anzeigen; keine automatische Konvertierung, kein stilles Überschreiben. Quelle und Ziel dürfen sich nicht überlappen; Symlinks nicht verfolgen. Kopieren statt Verschieben, Fortschritt, Abbruch, Fehlerbericht und überprüfbare Kopierintegrität. Keine Änderungen am Arbeitsbaum. Zielformat ist keine Codec-Kompatibilitätsgarantie.
- Exportlogik als eigenständige Fachkomponente der modularisierten Swift-Architektur; zweisprachige Oberfläche und Hilfe.

Status 1.1.2: Owner accepted tested media formats and individual PDF page rotation (0207); release candidate pending. Persistent fixture management and long-term tests remain open.

## 1.1.3 – Viewer architecture, first extraction
- Separate compilation units for localization, orientation, themes, file safety, navigation, media conversion and entry point. Existing AppKit controller remains in viewer.swift. No runtime behavior change intended; native build, reference regression and GUI acceptance required. These are source boundaries, not independent Swift modules.

## Asynchronous playback preparation
Native playability is loaded asynchronously; existing generation token rejects stale results. Proxy conversion remains on the background queue. Rotated composition and metadata loading remain follow-up work.

## Asynchronous rotated playback
Playback loads track geometry, duration and frame timing asynchronously and checks the generation token again before installing the composition. The synchronous rotation eligibility check and metadata remain unchanged.

## Asynchronous video metadata
Video metadata is loaded asynchronously; a generation guard prevents stale results after navigation or mode changes. Image metadata remains synchronous.

## Media editing

- 1.1.3: preview and save separate PNG copies for horizontal/vertical flip and video frame capture.
- 1.1.3: red-eye correction and perspective correction with grid, preview and original protection; evaluate native Core Image first.

- Correction prototype: shared Edit entry, manual pupil selection and four-corner perspective correction, explicit preview and protected PNG copy. Native tests and GUI acceptance required.

### Bildkorrekturen – Überarbeitung
Native automatische Rote-Augen-Korrektur statt flächiger Farbmatrix; Rechteckerkennung und interaktive Vergleichsvorschau. Qualitative Abnahme offen. Regler für Architektur, Zoom und gemeinsamer Editor bleiben offen.

## Verbindliche funktionale Zielgrenze (2026-12-12)

1.1.3: Stabilisierung, Rote Augen, Perspektive und Korrekturfenster.
1.2.0: zusätzlich Horizontkorrektur (62–65), geführte Perspektive (66), Referenzvalidierung (67); bisherige Architektur- und Produktvalidierung bleibt bestehen.
1.3.0: lokale Retusche: 68 Modell- und Lizenzprüfung, 69 Modellverwaltung, 70 Erkennung, 71 Segmentierung, 72 Maskierung, 73 klassische Retusche, 74 KI-Entfernung, 75 Hintergrundrekonstruktion, 76 Masken/Schatten, 77 Qualitätsstufen, 78 Performance, 79 Referenztests, 80 Hilfe und Abnahme, 81 Release. Keine Cloudpflicht oder API-Kosten; optionale Modelle; Originalschutz.
1.3.0 ist der funktionale Endpunkt. Danach Wartung, Qualität, Kompatibilität; neue Funktionen nur bei nachgewiesenem Bedarf. Fotobuchgestaltung bleibt CEWE überlassen.

### Praktische Abnahme 0243
Owner bestätigt Horizontkorrektur und erfolgreiche Nutzung des Gesamtprogramms auf einem zweiten Mac (Modell und Betriebssystem nicht erfasst). 0244: direkte Winkeleingabe, 0,1°-Tasten und optionales Raster; Abnahme ausstehend.

### 0244/0245
Owner akzeptiert die Horizont-Feinsteuerung. Bestehende Bearbeitungskopien dürfen nach ausdrücklicher Bestätigung ersetzt werden; Originalschutz und Abbruch bleiben erhalten. Optionales Vergleichsraster auch für Perspektive. Native und praktische Abnahme 0245 ausstehend.

### Erweiterung des Funktionsumfangs (0249)
Owner akzeptiert das Hilfelayout 0248. Werkzeuggruppen sollen per Ziehen einsortiert werden; Hilfe und Website aktualisieren, Screenshots nach GUI-Abnahme erneuern.
Neu angefordert: Schärfen mit Vergleichsvorschau, vollständige Farb- und Tonwertkorrektur mit Histogrammen sowie umfangreiche Filterauswahl. Vorschlag zur Releasezuordnung: 1.2.0, native Core Image Verfahren, gemeinsame Vorschau, volle Ausgabeauflösung und Originalschutz. Umfang und Filterkatalog vor Implementierung konkretisieren. 1.3.0 bleibt lokale intelligente Retusche und funktionaler Endpunkt.

## Stand 12.12.2026 – Release 1.2.0
Native Deinstallation im DMG: automatisierte Prüfungen für Einstellungserhalt und Reset, laufenden Prozess, fremde Identität und unveränderte synthetische Medien erfolgreich (0288). Installation und Signaturprüfung erfolgreich (0289). 48 Dokumentationsscreenshots erzeugt (0285); zusätzliche Videoplayer-Aufnahmen bewusst entfallen. Zweisprachiger Deinstallationsdialog in 0291 vorgesehen; GUI-Abnahme sowie CEWE, weiterer Mac mit aktuellem Build, Datenträgerwechsel, reales Fotojahr und Zeitmessung bleiben offen. Keine Releasefreigabe aus diesen Nachweisen ableiten.


## Abschlussstand 1.2.0 – 2026-12-12

Der native Releasekandidat 0296 wurde erfolgreich gebaut, geprüft und installiert. Der Owner bestätigte anschließend die angefragte praktische Abnahme (Alles ok). Der synthetische Selbsttest der Deinstallationsanwendung des Kandidaten wurde in 0297 erfolgreich ausgeführt. Eine produktive Deinstallation wurde nicht durchgeführt. Frühere offene GUI-Abnahmeeinträge sind für die bestätigten Funktionen durch diesen Stand überholt. Vollständiges Fotojahr, CEWE-Kompatibilität, Datenträgerwechsel und breitere Hardwarevalidierung bleiben offen. Veröffentlichung und CI-Integration stehen noch aus.


## Abschnitt 1.3.0 / 1.3.1 – 13.12.2026

1.3.0 ergänzt zuerst die funktionierende Objektretusche und den ausdrücklich
priorisierten Rote-Augen-Fix. Der Owner bestätigte den separat gezeigten nativen
Retusche-Dialog mit „So funktionierte es perfekt“. Das ersetzt nicht Paketbau und
integrierte Abnahme. 20 native Retuscheprüfungen bestehen; Modellpaket, aktuelle
Dokumentationsbilder, vollständiger Build, GUI-Prüfung und Releaseabschluss werden
am endgültigen Kandidaten geprüft.

Die zusätzlich freigegebene SDXL-Evaluation wurde nach drei dokumentierten Läufen
beendet: Ersatzgegenstände beziehungsweise sichtbare Maskenkontur, kein belastbarer
Qualitätsvorteil für dieses Release. Kein SDXL und keine Python-Laufzeit im Produkt.
Die verbleibenden Qualitätsgrenzen des schnellen Modells werden offengelegt.

1.3.1: danach eine gesondert abgegrenzte Verbesserung der bestehenden Struktur und
Architektur; kein vorgezogener Umbau funktionierender Programmteile in 1.3.0.

### Owner-Nachprüfung und freigegebene Nachbesserung

1.3.0 ist noch nicht veröffentlicht. Der Owner bestätigte den ersten Teststand
grundsätzlich und verlangte O, bessere Randretusche, einen manuellen Wischfinger
und die Fensteranpassung bei D/M/I/?. Diese vier Punkte bleiben ausdrücklich
in 1.3.0 und werden als Build 3 gebaut; bisheriges DMG bleibt erhalten.
Das breite Architekturvorhaben bleibt für 1.3.1 getrennt.

### Nachprüfung Build 3

Owner meldete verschiebende statt retuschierende Mausbedienung sowie weitere
Vollbild-/Rückwechselprobleme. Beides wird weiterhin in 1.3.0 korrigiert (Build 4);
keine Architekturmodernisierung oder Änderung der Medienoperationen.

### Nachprüfung Randhintergrund

Owner meldete Himmel statt Wiese nach einer Randretusche. Build 5 korrigiert
den impliziten Kachelmaßstab und die Kontextbreite an Ecken; zehn zusätzliche
Hintergrundfälle ergänzen die bisherigen Prüfungen. Version bleibt 1.3.0,
Objektauswahl und Export bleiben unverändert. Abnahme am Originalfoto ist offen.

### Nachprüfung B-Menü

Build 6 ergänzt den fehlenden Filtermodus im bestehenden Exportpfad.
Alle 13 B-Menü-Filter werden mit zwei Intensitäten auf PNG, JPEG und einer
retuschierten PNG geprüft, zusätzlich Schwarz-Weiß → Sepia und Originalschutz.
Version bleibt 1.3.0; keine Architekturänderung und keine neue Abhängigkeit.

## Releaseabschluss 1.3.0

Der Owner hat den Funktionsstand von Build 6 zur Veröffentlichung freigegeben.
Build 7 ergänzt den abschließend geprüften Hilfestand: richtige Beispiele für
rote Augen, Perspektive und schiefen Meereshorizont, einheitliche native
Screenshot-Schriftgröße, DE/EN-Webseiten sowie konsistente Repository-Dokumente.
Programmcode und übrige Bundle-Dateien sind beim aktualisierten Hilfepaket
unverändert nachgewiesen; vollständige native Suites, Paket- und Browserprüfungen
sind im Testplan belegt. Veröffentlichung und heruntergeladene Assets werden
über den bestehenden nativen Releaseprozess verifiziert. Der Release-Tag ist
der maßgebliche Veröffentlichungsnachweis.

Nächster gesonderter Entwicklungsschritt: 1.3.1, professionelle Strukturierung
und inkrementelle Refaktorierung der bestehenden Anwendung. Kein vorgezogener
Umbau in 1.3.0; reales Fotojahr, CEWE und weitere Macs bleiben separat offen.

# FotoSort – ermöglicht schnelle Ordnung, Auswahl und Bildbearbeitung Ihrer Fotosammlung

[English](README.md) · **Deutsch**

Fotobücher sind eine tolle Sache. Wären da nur das lästige Sortieren und die Auswahl der Fotos vorab. Mit möglichst wenigen Handgriffen bringen Sie mit FotoSort Ordnung in Ihre Fotoflut.

Native deutsch- und englischsprachige macOS-App zur jährlichen Fotosichtung für Fotobücher wie das CEWE-Fotobuch. Swift, Apple Silicon, offline. Das Originalarchiv soll unverändert bleiben.

Englisch ist die initiale Sprache. Deutsch und Systemmodus sind in den Einstellungen wählbar und werden nach Neustart wirksam. Die Offline-Hilfe öffnet im Standardbrowser. Details finden Sie im [Änderungsverzeichnis](CHANGELOG.md).

## Installation und Build

[Letzte veröffentlichte Version und DMG](https://github.com/vfi64/FotoSort/releases/latest) · [Deutsche Hilfe und Webseite](https://vfi64.github.io/FotoSort/de.html) · [English](https://vfi64.github.io/FotoSort/)

Apple Silicon, macOS 27.0+, ad-hoc-signiert, nicht notarisiert. Build mit Python 3.12+ und Xcode: `python3 scripts/build.py Download/<neues-build-verzeichnis>`. DMG öffnen und App nach Applications ziehen. Keine globale Sicherheitsabschaltung. Der Entwickler nutzt FotoSort erfolgreich auf zwei Macs und mit CEWE.

## Steuerprogramm und Viewer

Im Steuerprogramm wählen Sie Quelle, Arbeitsziel und Fotojahr. Es zeigt vor dem Import die Analyse an.

![FotoSort-Steuerprogramm mit Quelle, Ziel und Importanalyse](docs/readme-assets/controller-de.jpg)

Im Viewer sichten Sie die Arbeitsdateien mit Dateibaum, Vorschau, Metadaten und Werkzeugleiste.

![FotoSort-Viewer mit Dateibaum, Vorschau, Metadaten und Werkzeugleiste](docs/help-assets/viewer-de.jpg)

## Projektarten

Für ein Jahrbuch wählen Sie **Kalenderjahr**. Für ein Projekt über mehrere Kalenderjahre oder einen kürzeren Zeitraum wie den Sommerurlaub wählen Sie **Zeitraum**. Sie können einen Projektordner mit eigenem Namen anlegen oder einen bestehenden öffnen. Darin liegen die Jahresordner gleichrangig, jeweils mit ihren Tagesordnern. Die [deutsche Hilfe](docs/HELP_de.html#import) und die [englische Hilfe](docs/HELP_en.html#import) zeigen alle drei Fälle.

## Lokale Objektretusche
Mit O oder unter „Bildbearbeitung“/im Kontextmenü „Objekte entfernen“ wählen. Objekte
anklicken oder mit dem Pinsel markieren, Schatten ergänzen und rechts die Vorschau
prüfen. Gespeichert wird eine neue PNG-Kopie in voller Auflösung. Das geprüfte
Ergebnis wird übernommen; die Quelldatei bleibt unverändert. Feine Muster und
große verdeckte Flächen können sichtbar abweichen und müssen geprüft werden.

Das App-Paket enthält das verifizierte LaMa-Core-ML-Modell (rund 217 MB Quelldaten,
Apache-2.0). Bilder werden lokal verarbeitet. Für die zusätzliche präzise
Objektauswahl kann macOS einmalig Apple-Modellassets laden; Pinsel und Radierer
bleiben verfügbar. Der Build lädt die gepinnten Modell- und Lizenzdateien und
kompiliert sie nativ. Optional verwendet `FOTOSORT_MODEL_CACHE` einen bestehenden,
ebenfalls vollständig geprüften Buildcache. Es gibt keine Python-Laufzeit in der App.

Nacharbeiten: die erzeugte PNG-Kopie auswählen und mit W „Manuelle Retusche – Wischfinger“
öffnen. Größe und Stärke einstellen, in einem der beiden Bilder mit linker Maustaste retuschieren,
dann die volle Vorschau prüfen und eine weitere PNG-Kopie speichern.
D/M/I/? passen nach dem Umschalten das Bildfenster erneut an den freien Platz an.

Die B-Menü-Filter speichern neue PNG-Kopien, auch aus bereits bearbeiteten Bildern.
Die Hilfe zeigt synthetische Vorher-/Nachher-Beispiele für rote Augen, Perspektive
und Horizont. Breite Screenshots werden vollständig und proportional eingepasst.
Ein Klick auf das Bild zeigt die vergrößerte Ansicht. Esc schließt sie. Unter „Sichtung“ zeigt die Viewer-Gesamtansicht Bild, Dateibaum, Metadaten, Tastaturhilfe und Symbolleiste zugleich.

## Dokumentation
- [Generierte Projektinformationen](docs/GENERATED_PROJECT_FACTS.md)
- [Dokumentationsautomatisierung](docs/DOCUMENTATION_AUTOMATION.md)
- [Spezifikation](docs/SPECIFICATION.md)
- [Architektur](docs/ARCHITECTURE.md)
- [Entwicklungsplan](docs/DEVELOPMENT_PLAN.md)
- [Testplan](docs/TEST_PLAN.md)
- [Leistung](docs/PERFORMANCE.md)
- [Entscheidungen](docs/DECISIONS.md)
- [Änderungen](CHANGELOG.md)
- [Entwicklungsregeln](AGENTS.md)
- [Sicherheit](SECURITY.md)

## Neu in 1.5.5 (Build 69)

- Die Projektübersicht übernimmt angelegte Fotojahre und merkt eine Quelle nach erfolgreicher Prüfung oder nach dem Import.
- Fotojahre erscheinen mit Vorschau, Medienzahlen und Quellstatus in einer Projektübersicht.
- „Neue Fotos holen …“ zeigt an, wie viele Dateien geprüft wurden und wie viele neu sind. Du kannst beim Prüfen und Kopieren abbrechen. Wiederholte Prüfungen verwenden gespeicherte Prüfsummen unveränderter Dateien.
- Im Dateibaum zeigt ein Kurzhinweis, welche Ordner beim Blättern offen bleiben.

- Das Startfenster zeigt deine Fotojahre und Zeiträume mit Sichten, Nachimport und Export. Bei einem neuen Fotojahr wählst du zuerst den Fotoordner. FotoSort schlägt das Jahr und die Ablage vor.
- Vor dem Import siehst du den vollständigen Zielpfad. Quelle und Jahresordner dürfen nebeneinander liegen. Nach dem Verschieben eines Fotojahrs bleiben abgeschlossene Importe im Journal berücksichtigt.

## Neu in 1.5.4 (Build 65)

- Die bereits gelesenen Aufnahmezeiten bleiben beim Umbenennen von Dateien und Themenordnern erhalten. Beim Verschieben in den Papierkorb bleibt die zeitliche Reihenfolge der übrigen Dateien erhalten.
- Beim Verlassen eines leeren Live-Video-Filters stellt FotoSort die vorherige Arbeitsposition wieder her, sofern sie im gewählten Filter verfügbar ist.
- Im Dateibaummodus „Manuell“ bleiben Ordner aufgeklappt, wenn der Live-Video-Filter sie vorübergehend ausblendet.

## Neu in 1.5.3 (Build 64)

- „Ansicht → Zielformat filtern → Nur Live-Videos (iPhone)“ zeigt die Videodateien von Live Photos. Klicke in den Dateibaum, drücke ⌘A und dann die Leertaste, um sie gesammelt auszusortieren. Einmal ⌘Z holt sie zurück. Die zugehörigen Fotos bleiben erhalten.

## Neu in 1.5.2 (Build 63)

- Beim MP4-Export bleiben lesbare Tonspuren erhalten, wenn für eine zusätzliche Tonspur ein Decoder fehlt. FotoSort meldet die ausgelassene Spur.

## Neu in 1.5.1 (Build 61)

- Videos in direkt geöffneten Ordnern drehen und die Drehung rückgängig machen oder wiederholen.

## Build 60

- Für direkt geöffnete Ordner gelten beim Bearbeiten und Ersetzen der ausgewählten Bilddatei dieselben Regeln wie im Zielprojekt.

## Build 59

- HEIC-Bilder lassen sich im Viewer drehen und spiegeln, wenn macOS die Ausrichtung nicht verlustfrei einbetten kann.

## Build 58

- Ziehbare Trennlinie bei Licht und Farbe, Filtern und Schärfen. Einzelbilder mit Lanczos oder bikubisch hochskalieren und als Kopie sichern.

## Neu in 1.5.0 (Build 57)

- Animierte GIF-Vorschau, überlappende Fotos zusammensetzen und Bilder ohne Import als neue Dateien speichern.

## Neu in 1.4.0 (Build 53)

Überarbeiteter Importablauf und standardmäßig einzeilige Werkzeugleiste im Viewer.

## Neu in 1.3.12 (Build 51)

- R dreht Fotos, Videos und die angezeigte PDF-Seite um 90° gegen den Uhrzeigersinn. ⇧R dreht im Uhrzeigersinn. Rückgängig und Wiederholen berücksichtigen die jeweilige Drehrichtung.
- Die Hilfe zeigt Tabellen aus den aktuellen Tastenbelegungen. Die Release-Prüfung kontrolliert Version und Dateiinhalt beider Aufnahmen von „Über FotoSort“.

## Neu in 1.3.11 (Build 50)

- Mehrere Ausschnitte in einem Bild platzieren und bearbeiten. Farbeimer und Motivauswahl nutzen, einzelne Änderungen rückgängig machen und gemeinsam sichern.
- Standbilder auch am Ende kurzer MOV-Clips als JPEG oder HEIC speichern. Mit ⇧⌘N Tagesordner anlegen, mit ⌘D duplizieren.
- Die zweisprachige Befehlsübersicht steht in der Hilfe und auf der Website als A4-PDF bereit.

## Neu in 1.3.10 (Build 46)

- Ziehen Sie im Bild ein Rechteck auf, um den Ausschnitt in Originalauflösung zu kopieren oder das Bild zu beschneiden. Ein Ausschnitt aus der Zwischenablage lässt sich im selben oder einem anderen Bild verschieben, skalieren und drehen.
- Bei JPEG- und HEIC-Zielbildern wählen Sie für die Kopie JPEG oder HEIC. Weitere Formate ergeben PNG. Pro Speichervorgang entsteht eine Kopie.
- Die Vorschau folgt dem beweglichen Ende der Umschalt-Auswahl. „Zurück“ und „Vorwärts“ im Menü „Ansicht“ wechseln zwischen zuletzt besuchten Arbeitspositionen. Auf der deutschen Tastatur funktionieren ⌘⌥5 und ⌘⌥6.
- Neue Sonderverzeichnisse erhalten auf der Platte und im Export `SD-`. Ältere Ordner lassen sich pro Jahr umstellen. Zeiträume stehen beim Export mit dem Datum vorn und erscheinen dadurch in CEWE chronologisch. Jeder freie Buchstabe von A bis Z kann als ⌥-Kürzel dienen.

## Neu in 1.3.9

- Ein heller Strich zeigt die Arbeitsposition im Dateibaum. ⇧ wählt einen Bereich, ⌘-Klick einzelne Zeilen. Esc kehrt zur Arbeitsposition zurück.
- ⌘⌫ legt Dateien in den Papierkorb, ⌘Z stellt sie wieder her. Dateien und Ordner lassen sich direkt im Dateibaum umbenennen.
- Der Videoschnitt erhält HLG und PQ in 10-Bit-HEVC. Die Tonspuren werden ohne Neukodierung übernommen.

## Neu in 1.3.8

- R dreht das Standbild im Uhrzeigersinn, X spiegelt es waagerecht und Y senkrecht. Die Vorschau folgt sofort. Rückgängig und Wiederholen stellen die jeweilige Ausrichtung wieder her.
- JPEG, PNG, TIFF und HEIC mit einem Bild speichern die Ausrichtung verlustfrei in der Arbeitsdatei. Bei RAW, GIF, BMP und weiteren Formaten ohne passende Metadaten übernimmt U die Vorschauausrichtung in die umgewandelte Kopie.

## Weitere Korrekturen aus Build 37

- Beim erneuten Import werden Inhalte mit abgeschlossenem Journaleintrag übersprungen, auch wenn Sie die Arbeitsdatei gelöscht, verschoben, gedreht oder bearbeitet haben.
- Die Leertaste sortiert aus oder legt zurück. Der Cursor folgt der Dateibaumreihenfolge. Ist keine passende Datei mehr übrig, bleibt der Tagesordner markiert und der Filter aktiv.
- Kontextmenü und Tastenkürzel verwenden beim Verschieben in und aus Sonderverzeichnissen dieselbe Cursorregel. Auswahl und Vorschau bleiben synchron.

## Neu in 1.3.6

- Bildbearbeitungen bieten Abbrechen, Kopie erstellen und Arbeitsdatei ersetzen. Das Ersetzen ist für unterstützte Formate nach Rückfrage möglich. RAW-Dateien erlauben Kopien.
- Bei Dateibaumfokus treffen Bearbeitungstasten genau eine markierte Datei. Bei Bildfokus treffen sie das angezeigte Medium.
- Z öffnet das Videoschnittfenster. Dort lassen sich Zeitbereich und Bildausschnitt getrennt einstellen und mit Ton exportieren. HDR-Videoexport ist noch offen.
- Die zweisprachige Offline-Hilfe enthält die neuen Bedienabläufe und Abbildungen zu Build 36.

## Neu in 1.3.5

- ↑ und ↓ folgen dem Dateibaum über Sonderverzeichnisse, Andere-Jahre, Tage und Zeiträume hinweg. Die blaue Auswahl bleibt sichtbar. Ein Tastendruck markiert das verlassene ungesichtete Bild grün. Gedrückt halten blättert danach nur weiter. Die Leertaste sortiert aus oder legt zurück.
- Verriegelte Ordner werden übersprungen. Das Filtersymbol blendet sie auf Wunsch aus. Doppelklick öffnet die Ordnerbeschreibung in der Zeile. Die Eingabetaste bestätigt, Esc bricht ab.
- Die Fotobuch-Auswahl umfasst geeignete Dateien außerhalb von `aussortiert`. Die Vorschau zählt ungesichtete Medien.
- Medien werden innerhalb ihres Ordners nach Aufnahmezeit sortiert. In **Zwei Fotos vergleichen** blättern Sie durch benachbarte Fotos mit synchronem Zoom und Bildausschnitt. Auf Wunsch stoppt der Vergleich an Ordnergrenzen.
- Ordnereinstellungen und die letzte Position bleiben beim Arbeitsjahr. FotoSort sichert außerdem Sichtungsentscheidungen in der Projektdatei des Jahres.

## Neu in 1.3.2

- Der Dateibaum unterscheidet Tages-, Zeitraum- und Sonderverzeichnisse. Tagesordner lassen sich beschriften und innerhalb eines Jahres per Maus, Menü oder Tastatur organisieren. Gefüllte Zeiträume erscheinen ab ihrem ersten Tag und erhalten beim Export einen datierten Namen.
- FotoSort sortiert Dateien beim Einfügen in die Jahreszeile nach dem Aufnahmedatum ein. Es legt fehlende Tagesordner an und räumt leere, offene Tagesordner auf. Leere Zeitraumverzeichnisse bleiben zur weiteren Verwendung sichtbar.
- Die Pfeiltasten öffnen im Modus „Aktuell“ den nächsten passenden Tagesordner. Beim ersten Aussortieren zeigt FotoSort den Unterordner „aussortiert“ in Ansichten, die aussortierte Medien enthalten.
- „Licht und Farbe“ bietet eine dosierbare Automatik sowie getrennte Regler für Tiefen, Mitteltöne und Lichter. Aus geeigneten Belichtungsreihen lassen sich lokal HDR- und Fotobuchkopien erzeugen.

## Lizenz
Eigener FotoSort-Quellcode: [Apache License 2.0](LICENSE). Drittkomponenten, insbesondere FFmpeg, behalten ihre eigenen Lizenzbedingungen. FFmpeg-Quellarchiv und Lizenztexte sind im geprüften DMG enthalten; das App-Paket enthält die LaMa-CoreML-Lizenz (Apache 2.0) und die vollständigen mitgelieferten Sparkle-Lizenzhinweise (MIT und weitere Bestandteile). Die vollständige Lizenzkonformität einer öffentlichen Distribution ist vor deren Freigabe gesondert zu prüfen.

# Testplan

## 1.5.5, Build 69

Upgrade von 1.5.4 mit leerer Projektliste und getrennter oder überlappender Quelle prüfen. Nach einem abgebrochenen Erstimport sowohl ein bereits gekennzeichnetes Jahres- als auch ein Zeitraumprojekt mit Quelle wieder öffnen. Eine vor der Kennzeichnung abgebrochene Anlage erzeugt keinen Eintrag.

## 1.5.5, Build 68

Regressionen mit überlappender Quelle, anschließend korrigierter Quelle und einem probeweise ausgewählten Jahr prüfen. Einen Wechsel der SMB-Gerätenummer simulieren und nach einem unterbrochenen Lauf die Wiederverwendung des Cache-Zwischenstands anhand gelesener Bytes prüfen.

## 1.5.5, Build 67

- Nachimport mit synthetischen Dateien prüfen. Der erste Lauf liest Inhalt, der zweite liest bei identischen Dateimerkmalen null Bytes für Prüfsummen. Eine gleich große Datei mit verändertem Inhalt und zurückgesetzter Änderungszeit muss erneut gelesen werden.
- Importvorschau ohne Zieländerung prüfen. Nach Abbruch während der Analyse muss die Oberfläche binnen zwei Sekunden frei sein. Beim Abbruch einer laufenden Kopie darf keine fertige Datei aus einer Teilkopie entstehen. Ein weiterer Lauf muss die Datei übernehmen können.
- Projektkarten in heller und dunkler Darstellung, Deutsch und Englisch, bei minimaler Größe, mit leerer Liste, elf Projekten sowie einer getrennten Quelle prüfen. In „Aktuell“ muss sich der vorige Ordner beim Blättern schließen.

## 1.5.5, Build 66

- Nativer Startfenstertest für sichtbare Jahres- und Zeitraumzeilen und für die gespeicherten Quellpfade. Synthetische Importtests für Nachbarordner, Überschneidungen, umgezogene Jahre und offene Journale.
- Praktisch prüfen: neues Fotojahr aus einer Quelle anlegen, zwischen zwei Jahren wechseln und aus einer zweiten Quelle nachimportieren. Vollständigen Zielpfad, Abbruch, Konfliktdialog und unveränderte Originale prüfen.

## 1.5.4, Build 65

- Der native Navigationstest prüft unmittelbar nach dem Umbenennen die erhaltene Aufnahmezeit, nach einem leeren Live-Video-Filter die wiederhergestellte Arbeitsposition und im Modus „Manuell“ den wiederhergestellten Aufklappzustand.
- Bei der praktischen Abnahme einen Tag mit Fotos aus zwei Kameras öffnen und eine Datei in den Papierkorb verschieben. Die übrigen Fotos müssen weiterhin nach Aufnahmezeit sortiert sein. Nach einer Änderung an einem Themenordner die Reihenfolge der darin enthaltenen Fotos prüfen.

## 1.5.3, Build 64

- Der native Navigationstest erzeugt synthetische MOV-Dateien mit und ohne QuickTime-Inhaltskennung sowie MP4, JPEG und ein defektes MOV. Er prüft die vier Formatfilter, beide Kombinationen mit dem Sichtungsstatus und die Aktualisierung nach dem Hintergrundlauf.
- Über zugeklappte Tagesordner hinweg alle sichtbaren Live-Videos markieren, aussortieren und mit einem Rückgängig wiederherstellen. Verriegelte Ordner und andere Medien bleiben bei der Aktion an ihrem Platz. Die Zahl der Metadaten-Lesevorgänge nach Rückgängig, Umbenennen, Verschieben und Dateiersatz prüfen.
- Fotojahr 2026 in der Praxis prüfen. Den Formatfilter mit Gesichteten, Ungesichteten und Aussortierten kombinieren und bei einer gemischten Auswahl den Dialog „Aussortieren“ bestätigen. Danach ⌘Z und „Alle Formate“ prüfen.

## 1.5.2, Build 63

- Der Paketlauf für Testbuild 62 war erfolgreich. Der Maintainer hat den MP4-Fix praktisch bestätigt und berichtet vom erfolgreichen Einsatz auf zwei Macs und mit CEWE.

- Für den MP4-Export mehrere lesbare Tonspuren, eine zusätzliche APAC-Spur ohne Decoder und eine einzige unlesbare Tonspur mit synthetischen Testclips prüfen. Anzahl und Lesbarkeit der ausgegebenen Spuren sowie unveränderte Quellbytes prüfen.

## 1.5.1, Build 61

- Ein synthetisches MOV in beiden Öffnungswegen in beide Richtungen drehen. Rückgängig, Wiederholen und unveränderte Videodaten prüfen. Zusätzlich dieselbe Prüfung mit synthetischen Clips für alle unterstützten Endungen ausführen: MOV, MP4, M4V, MPG, MPEG, AVI, MKV, WebM, WMV und 3GP.

## 1.5.1, Build 60

- Im direkt geöffneten Ordner JPEG drehen und spiegeln, die Drehung rückgängig machen und wiederholen, ein HEIC mit abgelehnter verlustfreier Speicherung drehen und einen PNG-Zuschnitt nach Bestätigung in der ausgewählten Datei speichern.

## 1.5.1, Build 59

- Den HEIC-Fehler von ImageIO mit einem synthetischen Testbild nachstellen. Beide Drehrichtungen, beide Spiegelachsen, Rückgängig, Wiederholen, unveränderte Bilddaten und die exportierte JPEG-Ausrichtung prüfen.

## 1.5.1, Build 58

- Trennlinie, Moduswechsel und Pipette mit synthetischen Bildern prüfen. Beim Hochskalieren Kopplung, Größenlimit, Pixelausgabe, neue Kopie und Druckqualität prüfen.

## 1.3.9, Build 42

- In „Alle“ und „Aktuell“ die Arbeitsposition mit ⇧+↑/↓, ⌘+Klick, Rechtsklick, ⌘A und Esc prüfen. Der helle Strich, die blaue Auswahl und die Vorschau folgen ihren jeweiligen Regeln. Nach dem Neuladen bleiben die konkret ausgewählten Zeilen erhalten.
- Einen Filter einschalten, der die aktuelle Datei ausblendet und passende Dateien oberhalb und unterhalb stehen lässt. Die Vorschau springt zur nächsten passenden Datei unterhalb.
- „Leeren Ordner entfernen …“ öffnen. Eingabe und Esc erhalten den Ordner. Ausschließlich „Entfernen“ löscht ihn. Ordnertransfers ohne Namenskonflikt zeigen keinen Bestätigungsdialog.
- Das Viewer-Gesamtbild auf Deutsch und Englisch in der eingebauten Hilfe und auf der Website öffnen. Alle sechs Werkzeuggruppen stehen in einer Zeile. Die Arbeitsposition ist neben der blau ausgewählten Datei zu erkennen.

## 1.3.9, Build 41

- Auswahl A und C mit Arbeitsposition A sowie mit Arbeitsposition B. Jeweils B als Vorschau und Auswahl nach dem Aussortieren prüfen. Beide Fälle springen in Build 40 über B hinweg.
- Arbeitsposition über fünf Filter und übliche Auswahlformen prüfen. Dabei einbezogen sind Tage und Zeiträume, Sonderverzeichnisse, der Ordner „aussortiert“, die Jahresgrenze sowie der leere Filter nach einem Befehl.
- Tastatur, Sichtungsmenü und Werkzeugleiste müssen dieselbe Dateiauswahl treffen. Zusätzlich die vorhandenen Tests für Kontextmenü, Papierkorb, Zwischenablage und Ordner-Undo ausführen.

## 1.3.9, Build 40

- Zwei Dateien und ihren Ordner „aussortiert“ gemeinsam markieren. ⌘⌫, Hauptmenü und Kontextmenü in „Alle“ und „Aktuell“ prüfen. Eine Rückgängig-Aktion stellt beide Dateien bytegleich wieder her. Nicht ausgewählte Dateien im Unterordner werden nicht erfasst.
- Synthetische HLG- und PQ-Clips mit Ton prüfen, jeweils kürzen, beschneiden, drehen und kombiniert beschneiden/drehen. Die Tests prüfen die erwarteten Farbfelder und Dimensionen, Farbangaben, Bittiefe, Dauer, Tonspuren und den unveränderten Inhalt der Quelldatei. Die SDR-Prüfungen laufen weiter.
- ⌘+ und ⌘0 bei Bild- und Dateibaumfokus, ⌥-Pfeile im Bild und ⇧-Pfeile im Dateibaum prüfen. Im Videoschnitt bleiben Zoom, Bildausschnitt und Fenstergröße unabhängig voneinander.
- Praktisches Abnahmevideo: eine iPhone-HDR-Arbeitskopie in Fotos und QuickTime mit dem Original vergleichen.

## 1.3.9, Build 39

- Ordner verschieben, JPEG drehen und beide Aktionen rückgängig machen. In umgekehrter Reihenfolge zusätzlich zweimal wiederholen. Fremdersatz unter demselben Namen blockiert Ordner-Undo weiterhin.
- Einzel- und Mehrfachaktionen in den Papierkorb, Rückgängig und Wiederholen, unzugängliche Dateien und belegte Rückgabeziele. Endgültiges Löschen mit Bestätigen und Abbrechen. Rückgabe erhält Herkunft und Sichtung auch aus der portablen Projektsicherung.
- „Bearbeiten → Umbenennen“ öffnet den Editor in der Baumzeile. Ungültige und belegte Namen bleiben korrigierbar, reine Schreibweise und Unicode werden geprüft. Vorhandene Tests decken unter anderem den Doppelklick auf Tagesordner und Esc ab.
- Die anfängliche Fenstergröße folgt der nutzbaren Bildschirmfläche. Gespeicherte Frames werden wiederhergestellt, sofern sie erreichbar sind. Die vorhandenen Videoschnitt- und GUI-Tests prüfen die Vorschau und die Bedienbarkeit nach Größenänderungen.
- Praktische Abnahme gemäß Entwicklungsplan mit einer Arbeitskopie.

## 1.3.8, Build 38

- R, X und Y ändern synthetische JPEG-, PNG-, TIFF- und HEIC-Dateien ohne Speicherdialog. Der Test vergleicht Bildausschnitte und die im Viewer angezeigte Vorschau. Die komprimierten JPEG-Bilddaten bleiben bytegleich.
- Rückgängig und Wiederholen prüfen mehrere Ausrichtungsänderungen und einen früheren Sichtungseintrag. Aufnahmezeit, Herkunft, Sichtungsstatus und geschützte Quellkopie bleiben erhalten. Legacy-Markierungen werden einmalig übernommen und bei Rückgängig wiederhergestellt.
- GIF behält seine Bytes beim Drehen und Spiegeln. Formatumwandlung wendet die Vorschauausrichtung an. Export und Wiederimport prüfen Dateiausrichtung beziehungsweise den Schutz vor Duplikaten.
- Praktische Abnahme: eine gedrehte und eine gespiegelte JPEG aus dem Fotobuch-Export in CEWE vergleichen.

## 1.3.7, Build 37

Automatische Prüfungen in der nativen Testsuite und beim DMG-Bau:

- Leertaste im Dateibaum und in der Vorschau, einschließlich Tageswechsel, Jahresende, Mehrfachauswahl, Zurücklegen und leerer Vorschau mit aktivem Filter. Prüft beide Ansichten „Alle“ und „Aktuell“.
- Verschieben in und aus Sonderverzeichnissen über Tastatur und Kontextmenü, je eine und mehrere Dateien. Auswahl, geladenes Vorschaubild, Herkunft und Rückgängig werden geprüft.
- Wiederimport nach Löschen, Verschieben, Bearbeiten und PNG-Drehung. Weitere Fälle prüfen abgebrochene Importe vor und nach dem Veröffentlichen der Kopie, neue und vorhandene Dateien, identische Quellinhalte unter verschiedenen Namen und die Historie eines Zeitraumprojekts.

Praktische Abnahme mit dem DMG an einer Arbeitskopie:

1. Mit der Leertaste mitten im Tag und am Tagesende aussortieren. Eine aussortierte Datei zurücklegen und die Auswahl beobachten.
2. Drei Dateien mit ⌥ und dem Buchstaben des Sonderverzeichnisses verschieben. Danach ⌘Z drücken und Speicherort sowie Vorschau prüfen. Den Ablauf mit dem Kontextmenü wiederholen.
3. Mit gedrückter Wahltaste eine Datei ziehen. Prüfen, dass Original und Kopie an beiden Arbeitsorten liegen.
4. Eine importierte Arbeitsdatei löschen und eine PNG-Arbeitsdatei drehen. Erneut importieren. Beide Originalinhalte müssen übersprungen und als früher importiert gezählt werden.
5. Eine neue Datei in die Testquelle legen und erneut importieren. Sie muss im Arbeitsziel erscheinen und als neu gezählt werden.

## Build 36 – Fokus und Größenbegrenzung

Der alte Stand scheitert an Tests für eine einzelne markierte Datei bei abweichender Vorschau und für die Fenstergröße nach dem Laden eines großen Videobilds. Geprüft werden gemeinsame Bearbeitungsziele und Menüfreigaben, mehrere ausgewählte Dateien, Ordner, Formatgrenzen, Texteingabe und Z/Q. Große synthetische Videos mit Ton werden als MP4 und MOV exportiert, auch gedreht. Die Prüfungen vergleichen Fenster und Bedienelemente vor und nach dem Laden sowie im tatsächlichen modalen Bearbeitungsfenster. Der ursprüngliche Test mit einem kleinen Clip prüfte nur Mindestgrößen und deckte das Fensterwachstum nicht ab.


## Build 35 – Bearbeitungsausgabe und Videoschnitt

Native Prüfungen decken Abbrechen, Namensabfrage, bestätigtes Ersetzen, Namenskonflikte, inzwischen veränderte Ziele, Symlinks, RAW-Schutz, tatsächliche PNG/JPEG/TIFF/HEIC-Kodierung und den Erhalt von Sichtungsstatus und Herkunft ab. Videos werden aus roten und blauen Flächen mit einem Sinuston synthetisch erzeugt. Die Produktionsfunktion kürzt auf zwei Sekunden und schneidet die rechte Bildhälfte aus. Dauer, Bildgröße, Bildinhalt, Tonspuren, Vorschau und unveränderte Quellbytes werden geprüft. Die Ergebnisse werden zusätzlich mit dem gebündelten FFmpeg dekodiert. Diese Videoexportprüfung ist Bestandteil des DMG-Baus. Persönliche Medien werden nicht für automatische Tests verwendet.


## 1.3.5, Build 34

- Die aufgeklappten Medienzeilen in Standardreihenfolge, A–Z und Z–A mit der Navigation vergleichen. Sonderverzeichnisse, Andere-Jahre, überlappende Tages- und Zeitraumordner und gesperrte Pfade einschließen.
- In „Aktuell“ beide Richtungen mit kurzem Fenster und horizontaler Bildlaufleiste prüfen. Die Auswahl bleibt sichtbar und stoppt an beiden Enden. Bei Platz bleiben drei Zeilen Abstand.
- Beide Einzelpfeile und beide Schaltflächen prüfen. Wiederholungen markieren keine weiteren Medien. Die Konvertierung erhält die Scrollposition.
- Tagesordner per Doppelklick und Eingabetaste umbenennen. Datum, Namenskollision und Abbruch prüfen. Verriegeln mit aktivem Filter meldet den Filterwechsel.
- Deutsche und englische Fensterbefehle sowie Hilfetexte und Abbildungen mit der ausgelieferten App vergleichen.

## FotoSort 1.3.3

- Ungesichtet, Behalten und Aussortiert, unabhängige Fotobuch-Vormerkung sowie
  Nachweis der 15 Format-/Auswahlkombinationen im nativen Exporttest.
- Entscheidungen in einer Arbeitskopie beim Umbenennen, Verschieben,
  Duplizieren und Rückgängig prüfen. Quelldateien und Pfadgrenzen respektieren.
- Arbeitsjahr an einen anderen Ort kopieren und öffnen. Ordnerarten, Sperren,
  virtuelle Gruppen, letzte Position und Markierungen vergleichen. Veraltete
  oder fehlerhafte Verwaltungsdateien nicht überschreiben.
- Bei gemischten Kameras nur Medien desselben Ordners nach Aufnahmezeit
  vergleichen. Fehlende Zeitwerte, Gleichstände und unveränderte Ordnerfolge
  prüfen. Beim schnellen Blättern Vorschau und Auswahl beobachten.
- Zwei Fotos auswählen, synchron zoomen und ziehen. Verschiedene Seitenformate,
  Abbruch, Auswahl von Videos oder Verzeichnissen und Rückkehr zur Sichtung prüfen.
- Englische und deutsche README auf die beiden vorhandenen Bildschirmaufnahmen
  prüfen. Ein echtes Fotojahr, CEWE-Übernahme und ein zweiter Mac bleiben
  praktische Abnahmefälle.

Gezielte Tests für Risiken, keine unnötige Testbürokratie.
- Datum: Schalttag, Jahresgrenze, Mitternacht/Zeitzone, fehlende oder widersprüchliche Metadaten, Internetdateien.
- Import: identische Inhalte mit verschiedenen Namen, gleiche Namen mit verschiedenen Inhalten, bereits aussortierte Dateien, bestehende Ordner, Quellen unverändert (Prüfsummen), Symlinks, überlappende Pfade, Speicherknappheit, NAS-/Plattenabbruch, Wiederaufnahme und erneuter Import.
- Verschieben: Einzel-/Mehrfachauswahl, Gruppen, Undo/Redo, Konflikte, Absturz zwischen Dateioperation und Journal, keine Überschreibung, zweite Instanz.
- Medien: reale lokale iPhone-/Sony-/Internet-Beispiele, Orientierung, Farbprofil, RAW, HDR, Video, Live Photo, Begleitdateien; Fehler sichtbar statt stillschweigend ignoriert.
- UI: Tastaturhilfe, Navigation über Tagesgrenzen, Filter, Vormerkung, Vergleich, Wiederaufnahme, externe Änderungen und Datenbanksicherung.
- Leistung gemäß PERFORMANCE.md; tatsächliche Zielhardware und Datenträger dokumentieren.
- Vor Freigabe Build und App-Start auf unterstützten Macs prüfen. Private Testmedien bleiben außerhalb des Repositorys.

## Priorisierte Prüfungen und Phasenfreigaben
- Kritisch, automatisierte Integrationstests mit künstlichen Beständen: AK-01 bis AK-08; Quell-/Zielüberschneidung, Namenskonflikte, Quelländerung während Kopie, voller Datenträger, Verbindungsabbruch, Prozessabbruch an Journalgrenzen, zweite Instanz, Gruppenoperationen. Fehler gezielt injizieren; Quellen und vorhandene Ziele vor/nach Test vergleichen.
- Hoch, gezielte Unit-Tests: Datumspriorität, Zeitzonen, Schalttag, Gruppierung einschließlich falsch positiver Paare, Zustandsübergänge und Namensbildung.
- Hoch, Integration: Schema-Migration mit Sicherung und Fehlerfall, unbekannte neuere Version, Cacheverlust, externe Änderungen, Wiederaufnahme AK-12.
- Hoch, Systemtests: reale lokale Medien, schnelle Navigation ohne falsche Vorschau/Dateiaktion, RAM-Grenzen, Video, Tastaturhilfe, Filter und Vergleich; Leistung AK-09 bis AK-11 sowie weitere Ziele aus PERFORMANCE.md.
- Abnahme: Nutzer führt alle sechs Bedienabläufe aus; Build und App-Start auf unterstützten Macs. Keine willkürliche Abdeckungsquote.
- Vor Import-Implementierung: Prototyp-Ergebnisse und sicherheitsrelevante technische Entscheidungen dokumentieren. Vor Freigabe des Imports: kritische Importtests grün. Vor Freigabe der Sichtung: Verschiebe-, Undo-, Wiederaufnahme- und Vorschauidentitätstests grün. Vor Release: alle anwendbaren AK, Medien- und Bedienprüfungen bestanden; offene Abweichungen ausdrücklich dokumentieren und vom Nutzer entscheiden lassen.

## Historischer Plan 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale verlinkte HTML-Hilfe mit WKWebView, Startseite, Zurück/Vorwärts und Suche; Steuerfenster und Viewer, Schnellstart, Sicherheit und Fehlerbehebung. Deutsch/Englisch vollständig, initial Deutsch, persistente Sprachwahl; keine Umbenennung bestehender Ordner.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.

## Native quality gate

Before merging changes affecting native code, import, conversion or packaging, run
`python3 scripts/build.py Download/<new-build-directory>` on an Apple Silicon Mac
with the required SDK. The existing builder runs native regression tests and
verifies the DMG. A nonzero exit blocks integration. Record the result in the
work handoff. The Kit 1.4.1 generic CI checks governance; it does not execute
project-specific native tests. Do not treat green generic CI as native test evidence.

The release version anchor is `APP_VERSION` in `Prototypes/Integration/build-dmg.py`.
For the native 1.2.2 candidate, use the existing native build/release procedure.
Kit 1.4.1 release preparation still requires pyproject.toml and is not the native
version authority. The builder uses APP_VERSION for both apps, the disk image
name and install text; do not add artificial Python project metadata.

## Praxisabnahme 1.1.0
Repräsentative CEWE-Importe mit JPEG/PNG/MP4 und übernommenen Rotationen praktisch prüfen; Originale und bestehende Ziele unverändert nachweisen. Datenträgerwechsel und Wiederaufnahme mit entbehrlichen Testdaten prüfen. DMG auf weiteren verfügbaren unterstützten Macs installieren und starten. Nicht ausgeführte Prüfungen als offen dokumentieren, keine Freigabegarantie ableiten. Vor Integration Dokumentationsaussagen mit Code und Testnachweisen abgleichen.

### Nachweis Andere-Jahre (0109)
Nativer Build PASS: synthetischer Fremdjahresimport mit Hashvergleich, erneute Ausführung des Importplans ohne zusätzliche JPEG-Dateien, beide Sichtungszustände und gemeinsame Navigation mit sechs erwarteten Dateipfaden (T22), Navigation T01–T37, Konvertierung und DMG-Prüfung. Kit work check --profile code PASS. Anwender: GUI scheint korrekt. Reale Medienvarianten, umfassende Praxisprüfung und weitere Macs bleiben offen.

### Nachweis Vollbild und Programmabschluss (0114–0117)
0117: nativer Build, Navigation T01–T37, Importer-Aufrufe, Viewer-Konvertierung MOV/GIF mit unveränderten Testoriginalen, DMG-Verifikation und Kit work check --profile code PASS. Anwender meldet GUI in 0116 und nach der angeforderten Abschlussprüfung in 0117 als in Ordnung; keine einzeln protokollierten Ergebnisse aller manuellen Fälle. Weitere Macs und umfassende Praxisbewährung offen.

### Nachweis Steuerfenster (0132)
Nativer Build, Navigation T01–T37, Konvertierung, DMG, GUI-Starttest mit vier Tooltip-Geometrien und Kit-Codeprüfung PASS. Anwender hat die GUI abgenommen. Keine vollständige Prüfung aller Bildschirmgrößen oder Medienvarianten.

### About (0136)
Build, DMG und Kit-Codeprüfung PASS; Anwender hat About-Fenster abgenommen.

### Dokumentationsprojektion
Generator zweimal ausführen und Bytegleichheit prüfen; in isolierter Kopie Build-Version ändern und STALE erwarten; regenerieren und PASS erwarten.

HTML-Projektionen: Sprachwechsel lokal, gleiche Abschnitts-IDs, Bytegleichheit, Inhaltsänderung ohne Regenerierung muss STALE liefern.

Website: check English entry, German switch, release link, image zoom, responsive layout and deterministic generation. Pages deployment and direct DMG download tested separately after release.

## Abnahme ab 1.1.1
- Lightbox: Klick/Tap, persistente Anzeige, Schließkreuz, Escape, Tastaturfokus, Hoch-/Querformat und Mobilgerät.
- GPS: N/S/E/W, fehlende oder ungültige Werte, Nullkoordinaten; Link nur bei gültigen Koordinaten, keine automatische Netzabfrage.
- Alle Metadaten: gruppierte Dateiattribute, ImageIO-Dictionaries einschließlich verschachtelter Werte und Videometadaten; beide Sprachen und beide Ansichten.
- 1.1.2: PDF mehrseitig, Rotation und Konvertierung ohne Originaländerung, Formatmatrix und Fehlerfälle.
- 1.1.3: Standbild, Spiegeln, Datum und Druckqualität mit synthetischen Medien.
- 1.2.0: Deinstallation mit/ohne Einstellungen, aktive Arbeit, fremde Pfade und Nutzermedien unverändert; praktische Tests gemäß Entwicklungsplan.

Abnahme 0187: automatisierter Build und bisherige Regressionstests PASS; lokale GUI-Funktionen vom Owner bestätigt. Mobile Online-Prüfung und Langzeittests bleiben offen.

## Stand Auftrag 0190
1.1.2: synthetischer PDF-Import und zweiseitiger PNG-Export, BMP/TIFF-Konvertierung mit Originalprüfsummen; GUI, PDF-Seitensteuerung und zusätzliche Videocodecs separat abnehmen.

## Architekturabnahme bis 1.2.0
Modulabhängigkeiten, Build, Swift-Concurrency-Diagnostik, bestehende Regressionstests, Originalschutz und GUI-Verhalten vor und nach Extraktionen vergleichen. PDF-Export: Seite, Format, DPI, Originalprüfsumme und Kollisionsschutz prüfen.


- PDF-Exportdialog: manuelle Layoutabnahme in Deutsch und Englisch, hellem und dunklem Modus: drei getrennte sichtbare Auswahlfelder, Standard alle Seiten/PNG/300 dpi, Abbrechen ohne Ausgabe, Export mit gewählten Optionen.


- TIFF: native RGB-TIFF und FFmpeg-Testdatei aus 0193 prüfen; Vorschau, Rotation und PNG-Export, unveränderte Eingabeprüfsummen. Mehrseitige TIFF nicht stillschweigend auf eine Seite reduzieren. WebM/WebP ohne Testdatei bleiben ungeprüft.


- Formatstatus: lange Dateinamen, beide Sichtungszustände, Konvertierung, helle/dunkle Darstellung prüfen. TIFF: BMP-Zwischenformat statt nicht verfügbarem PNG-Encoder. GPS: Standort und Kartenlink in Übersicht und Alle prüfen.


- Dateibaum: getrennte Tooltips für beide Sichtungszustände und beide Formatzeichen, Deutsch/Englisch, nach Statuswechsel und Konvertierung prüfen.


- GUI-Abnahme: native Tooltip-Rechtecke auf Dateibaumzeilen; Maus getrennt über Bullet, Formatzeichen und Dateiname halten, auch nach Scrollen und Sprachwechsel. GPS-Kartenanzeige vom Nutzer bestätigt.

- RAW-Referenzen: CC0 laut Anbieter, SHA-256, native Dekodierung, JPEG-Konvertierung und Originalschutz je Kameramodell; GUI-Vorschau separat abnehmen.

## Abnahme 0200 und geplanter Export
- Nutzer bestätigt Symbol-Tooltips und neue RAW-Formate. 12 RAW- und 12 weitere Konvertierungsprüfungen in 0200 erfolgreich; GPS zuvor abgenommen. Lightbox-Bildvergrößerung vom Nutzer bestätigt. HEIF, WebP, PSD und WebM: synthetische Referenzen in 0202 bereitgestellt; praktische Prüfung offen. PDF: dreiseitige Referenz für Export und spätere Seitennavigation.
- Hilfe und Website DE/EN: Symbolbedeutung, Hover, GPS-Datentransfer, Zielformate, Formatgrenzen und PDF-Export prüfen.
- Export: alle neun Filterkombinationen, Ordnerstruktur, unveränderte Quellen, Zielüberlappung, Symlinks, Konflikte, Abbruch, Platzmangel und Kopierfehler prüfen.

- 0203: HEIF/WebP GUI and conversion accepted; WebM conversion and decoding pass, GUI playback not accepted; PSD native sips succeeds, conversion previously missing. PDF fixture has three pages. 0204: verify PDF navigation and selected-page export, PSD composite PNG and WebM thumbnail; GUI acceptance pending.

- 0204 GUI: PDF navigation and PSD conversion accepted; PSD rotation fails; AVI/WMV/MKV convert but do not play or rotate; WebM GUI conversion and playback fail despite selftest PASS. 0205: test temporary playback proxy, rotation and GUI conversion independently; no overwrite.

- 0206 GUI accepted: PSD rotation; WebM/AVI/WMV/MKV playback, rotation and conversion. PDF navigation accepted. 0207: independent page rotation, persistence, undo/redo and export; GUI acceptance pending.

Owner acceptance 0207: individual PDF page rotation works; previously tested image and video formats accepted. Automated export orientation and original-content checks PASS. Persistence and undo/redo not separately confirmed by owner.

## Native AppKit GUI smoke
Run `python3 scripts/gui_smoke.py` on a logged-in macOS desktop with ReferenceData-v1. Temporary instrumented source copies isolate preferences, logs and media. Tests exercise viewer window, tree, PDF buttons, undo/redo, navigation and image preview in both languages. Not an external end-to-end test; import dialogs, playback and accessibility remain untested.

## Editing copies

- Test both flip axes and video frame extraction, decoded PNG and unchanged source hashes. Manually verify preview, cancellation, collision protection and bilingual controls.

- Verify both mirror directions using an asymmetric four-quadrant image and decoded pixel colors, including source integrity.

- Theme folders: reject, restore, undo and redo with isolated media; rejected media are included on reopening.

- Capture date: verify EXIF date in separate PNG and unchanged source hash; print resolution: verify numerical results for two print sizes. Manually check dialogs.

- Correction self-test: synthetic red pixel inside/outside mask, perspective rectangle and degenerate quadrilateral. GUI acceptance: corner dragging, pupil selection, preview, reset, cancel and safe PNG copy.

### Bildkorrekturen: qualitative Nachprüfung
- Rote Fläche ohne Gesicht bleibt rot; reale Blitzreflexe und Brillen lokal visuell prüfen.
- Perspektive: Rechteckvorschlag, manuelles Ziehen und parallele Vorschau prüfen.

## Stand 12.12.2026 – Release 1.2.0
Native Deinstallation im DMG: automatisierte Prüfungen für Einstellungserhalt und Reset, laufenden Prozess, fremde Identität und unveränderte synthetische Medien erfolgreich (0288). Installation und Signaturprüfung erfolgreich (0289). 48 Dokumentationsscreenshots erzeugt (0285); zusätzliche Videoplayer-Aufnahmen bewusst entfallen. Zweisprachiger Deinstallationsdialog in 0291 vorgesehen; GUI-Abnahme sowie CEWE, weiterer Mac mit aktuellem Build, Datenträgerwechsel, reales Fotojahr und Zeitmessung bleiben offen. Keine Releasefreigabe aus diesen Nachweisen ableiten.


## Abschlussstand 1.2.0 – 2026-12-12

Der native Releasekandidat 0296 wurde erfolgreich gebaut, geprüft und installiert. Der Owner bestätigte anschließend die angefragte praktische Abnahme (Alles ok). Der synthetische Selbsttest der Deinstallationsanwendung des Kandidaten wurde in 0297 erfolgreich ausgeführt. Eine produktive Deinstallation wurde nicht durchgeführt. Frühere offene GUI-Abnahmeeinträge sind für die bestätigten Funktionen durch diesen Stand überholt. Vollständiges Fotojahr, CEWE-Kompatibilität, Datenträgerwechsel und breitere Hardwarevalidierung bleiben offen. Veröffentlichung und CI-Integration stehen noch aus.

## Produktionsnavigation – Kandidat 1.2.2

Die früheren Meldungen „T01–T37 bestanden“ stammen aus einer separat kompilierten
Testsuite mit nachimplementierten Funktionen. Sie belegen nicht die Produktionsnavigation.
0303 lieferte 25 direkte Diagnosefälle, aber keinen DMG- oder GUI-Nachweis.

Die dauerhaften Suites sind jetzt in die tatsächlichen Viewer-/Controller-Binaries
eingelinkt und rufen deren Funktionen über `--navigation-selftest` auf. Die gemeinsame
Quelldateiliste im Builder wird auch vom eigenständigen Runner und GUI-Smoke benutzt.
Keine Kopie von yearMedia, navCommand, orderedIndices oder Pfadschutz im Testtarget.
Themenwerte liegen ausschließlich im prozesslokalen volatilen UserDefaults-Domain;
gespeicherte Nutzereinstellungen werden nicht verändert. Fixtures sind synthetisch.

Verifikation mit dem Projekt-Python (3.12+):

```bash
./.venv/bin/python scripts/test_navigation_contract.py
./.venv/bin/python scripts/test_navigation.py Download/<neues-verzeichnis> --negative-control
```

45 Viewer- und 15 Controller-Prüfungen; T06a/b/c erhalten die drei bisherigen
T06-Assertions. Controller: T12, T21, T22, T24, T29, T32 plus C01–C09;
Viewer: übrige T-IDs plus V01–V12. Bekannte/konfigurierte Themen, aussortierte
Themenmedien, Filter, Ordnergrenzen, Kollisionen, Symlinks und fremde Formate sind abgedeckt.
T26–T28 prüfen Fixture-Dateisystemoperationen, keine GUI-Ordnerverwaltung.

Die strikte Ergebnisauswertung verlangt exakte eindeutige IDs, Exitcode 0 und
einen Abschlussmarker. Fehlende/zusätzliche/doppelte IDs, FAIL, fehlender Marker,
Compilerfehler oder Timeout blockieren. Assertions verwenden explizite Fehler,
keine im optimierten Swift-Build entfernbaren assert-Ausdrücke.
Die negative Kontrolle verändert nur eine temporäre Kopie der produktiven
Pfeilrichtung; T06a und derselbe Ergebnisvalidator des DMG-Builds müssen sie ablehnen.
`navigation-report.json` bindet Compiler/SDK/Target, echte Inputs, Binärhashes,
Einzel-IDs und Rückgabecodes. Nach Quelländerungen ist neue Evidenz nötig.

Weitere Testverfahren: Der Builder ruft Export-, Korrektur- und Konvertierungs-
Selftests der echten Binaries sowie den Importer auf; der Uninstaller wird gebaut
und signaturgeprüft, sein Selbsttest ist separat auszuführen. Synthetische
Inhalts-/Hash-/Dekodierungsprüfungen stehen im Builder. Das ist keine umfassende
Abdeckung aller Fehler-/Abbruchpfade. GUI-Smoke kompiliert instrumentierte Kopien
derselben Viewer-Quellen mit isolierten Einstellungen und ist separat auszuführen.
Die bestehenden GitHub-Jobs verwenden Ubuntu und prüfen Governance/Dokumente/Pages;
ein nativer macOS-CI-Lauf ist damit nicht belegt. Der lokale native Build bleibt Pflicht.

Die neuen Tests ändern weder normale Navigation noch bestehende Themen/Shortcuts.
Neutrale Defaults einschließlich Bestandsschutz und eine größere Codeaufteilung
bleiben Vorschläge mit eigenem Review; sie werden nicht nebenbei umgesetzt.
Der unerreichbare äußere catch-Block beim Export und Apple-Deprecation-Warnungen
bleiben dokumentierte Wartungspunkte. Kein Modernisierungsumbau in diesem Testfix.
Reales Fotojahr, CEWE, weitere Macs und die praktische Abnahme dieses Kandidaten
werden durch synthetische Prüfungen nicht ersetzt.


## Automatische Rote-Augen-Erkennung – Regression für 1.3.0

Der native Paketbau führt zusätzlich `RedEyeTests.swift` mit den kanonischen
Viewer-Produktionsquellen und dem synthetischen Testporträt aus. Der Test prüft
beide automatisch erkannten Pupillen, die tatsächliche Pixelkorrektur bei voller
Stärke, das unveränderte rote Hemd sowie negative Fälle ohne rote Pupillen und
ohne Gesicht. Er prüft außerdem die unveränderten Eingabebytes und bindet das
Testbild an seine SHA-256-Prüfsumme. Ein anderer Rückgabecode oder eine fehlende
abschließende PASS-Markierung bricht den Build ab.

Der Fehler wurde vor dem Fix reproduziert. Die Korrektur nutzt native
Pupillenmarkierungen, ordnet Bitmapzeilen dem richtigen Bildkoordinatensystem zu
und verlangt eindeutige Rotdominanz. Manuelle Bedienung, Korrekturstärke und
Korrekturradius bleiben unverändert. Der synthetische Fall ersetzt keine Abnahme
mit unterschiedlichen realen Gesichtern, Hauttönen und Beleuchtungen.


## Objektretusche – native Produktionsprüfungen 1.3.0

`scripts/test_retouch.py` und der Paketbau verwenden dieselben kanonischen
Viewer-Quelldateien sowie `RetouchTests.swift`. Genau RT01–RT20 und ein eindeutiger
Abschlussmarker sind erforderlich: tatsächliche Modellinferenz, Maskengeometrie,
Bild-/Videoverfügbarkeit, gesamte unmarkierte Fläche, PNG-Export des geprüften
Ergebnisses, Originalbytes, geänderte Bytes/Rotation/Spiegelung, Abbruch, fehlendes
Modell und ungültige Auswahl. Der eigenständige Bericht bindet Quell-/Binär- und
Modellhashes, Compiler, SDK und Zielplattform. Ein fehlender Viewer-Befehl wurde
vor seiner Anbindung am kompilierten Produktionscode reproduziert.

`scripts/test_retouch_model.py` prüft gültigen Cache ohne Netz, unverändert
zurückgewiesenen defekten Cache, Symlinks und falsche Downloadbytes. Der Build
prüft zusätzlich die echten gepinnten Assets, Modellschnittstellen und Lizenzdateien.
`scripts/capture_editing.py` erzeugt native Ansichten mit synthetischen Testbildern;
die Perspektivaufnahme simuliert vier manuell gesetzte Gebäudeecken. Das ist kein
Nachweis einer automatischen Gebäudeeckenerkennung und kein Qualitätsbeweis für
beliebige Hintergründe. Screenshot- und GUI-Nachweise sind getrennt zu bewerten.

## Buildnachweis 1.3.0 – 2026-12-13

Nativer arm64-Build auf macOS 27.2: PASS. Beide Produktionsbinaries mit insgesamt
60 Navigationsfällen, 20 Retusche-/Exportfällen, 10 Rote-Augen-Fällen sowie den
bestehenden Import-, Export-, Korrektur- und Konvertierungsprüfungen erfolgreich.
Modellpaket, Signatur, DMG und eingebettete Hilfe verifiziert. Neun Python-
Vertragsprüfungen und der isolierte native GUI-Smoke in DE/EN bestanden.

DMG SHA-256: `e3b251c2b4f3a65af94e6ff62412e8a4a524310f7fb162e785b98973b0d6e7ac`.
Die praktische Abnahme der installierten 1.3.0-App übernimmt der Owner.
macOS 27.0, weitere Macs, reales Fotojahr und CEWE bleiben offen; komplexe
Hintergrundmuster können weich rekonstruiert werden.

## Nachbesserung 1.3.0, Build 3

`test_editing_followup.py` kompiliert die tatsächlichen Produktionsquellen mit
lediglich isolierten Preferences/Logpfaden. 31 Fälle prüfen W/Umschalt+W, acht Kanten/Ecken
mit bekanntem Hintergrund (gesamte Auswahlregion), O, D/M/I/?-Zyklen,
Rückgewinnung von Fensterfläche und Erhalt des Zooms. Der alte Stand lieferte
reproduzierbare rote Rand-, O- und Fensterprüfungen.
22 weitere native Wischfingerfälle prüfen Farbtransport, unveränderte Umgebung,
Kanten, deterministische Wiederholung, Abbruch, Undo/Redo, zwei Fenstergrößen,
volle Vorschau, PNG-Identität, Originalschutz und Ablehnung geänderter Quellen.
Beide Suites sind verbindlicher Bestandteil des nativen Paketbaus.
Qualität mit beliebigen realen Bildern und weiterer Hardware bleibt praktisch
abzunehmen; die künstlichen Fälle sind keine allgemeine Qualitätsgarantie.

Abschluss Build 3: nativer Paketbau, sämtliche oben genannten Suites, GUI-Smoke
DE/EN, neun Python-Vertragsfälle, Registry und Kit-Code-Gate PASS. Im gemounteten
DMG sind Version 1.3.0, Buildnummer 3, Modell und bytegleiche DE/EN-Hilfe bestätigt.
DMG SHA-256: `ba98d2366cb90f0d8e9ead3cfaec056a8a26a26a7b8bd56ac884287a51dadc4c`. Owner-Abnahme des neuen DMG steht aus.

## Nachbesserung 1.3.0, Build 4

Die Wischfinger-Suite läuft als regulär gestartetes App-Bundle mit AppKit-
Ereignisschleife. Native Mausereignisse durch den Fenster-Hit-Test prüfen beide
Bildflächen, Linksziehen, getrenntes Option-Ziehen, Sperre während des Renderns
und Wiederfreigabe. Der alte Stand versagte reproduzierbar am linken Bild.
31 Wischfingerfälle ersetzen den bisherigen 22-Fälle-Nachweis.
Die zusätzliche Vollbild-Suite prüft 81 D/M/I/?-Zustandskombinationen bei echten
Vollbildwechseln, Zoom-Erhalt, Rückkehr zur maximalen Normalgröße und eine
deterministisch nachgestellte verspätete Rahmenwiederherstellung: 89 Fälle.
Der alte Stand versagte bei den Geometrieprüfungen; Animation und weitere Macs
bleiben außerhalb einer allgemeinen GUI-Garantie. Beide Suites sind Paket-Gates.

Abschluss Build 4: nativer Paketbau, sämtliche oben genannten Suites, GUI-Smoke
DE/EN, neun Python-Vertragsfälle, Registry und Kit-Code-Gate PASS. Im gemounteten
DMG sind Version 1.3.0, Buildnummer 4, Modell und bytegleiche DE/EN-Hilfe bestätigt.
DMG SHA-256: `49f77457e85d9cadff93b47296edf7dd81847a7b78ebe1b22e1af441bd558f4e`. Owner-Abnahme des neuen DMG steht aus.

## Nachbesserung 1.3.0, Build 5

Zehn zusätzliche native Hintergrundfälle prüfen getrennte Wiesen-/Himmelsflächen
an vier Rändern und im Inneren, jeweils mit Pinsel- und Bildmaske. Die gesamte
markierte Fläche muss zum örtlichen Hintergrund passen. Damit umfasst die Suite
41 Fälle. Der alte Kachelfilter wurde vorher mit den neuen Tests rot reproduziert;
eine isolierte Diagnose ohne KI zeigte bereits falsche Bildregionen. Diese Diagnose
ist ein Geometrienachweis, kein Qualitätsnachweis des Modells. Reale verdeckte
Strukturen bleiben anhand der Vorschau praktisch zu beurteilen.

Die native Mausprüfung setzt eine aktive Test-App mit Schlüsselfenster voraus.
Der Test wartet begrenzt auf diese Desktopbedingung und stoppt andernfalls
mit einer eindeutigen Vorbedingungsdiagnose; alle 31 Verhaltensprüfungen bleiben verpflichtend.

Abschluss Build 5: vollständiger nativer Paketbau, 41 Rand-/Hintergrund-/Tastatur-/
Fensterfälle, 31 Wischfingerfälle, 89 Vollbildfälle, 20 Retusche-/Exportfälle,
10 Rote-Augen-Fälle und 60 Navigationsfälle PASS. Neun Python-Vertragsfälle,
GUI-Smoke DE/EN, Registry und Kit-Code-Gate bestanden. Gemountetes DMG:
Version 1.3.0, Buildnummer 5, Modell und bytegleiche DE/EN-Hilfe bestätigt.
DMG SHA-256: `bda93f15eca301b22fba644b1250c19a1577fd8b3fa9e131c044dee841639893`. Private Originalaufnahme und installierte App noch vom Owner zu prüfen.

## Nachbesserung 1.3.0, Build 6

Die direkte Produktionscode-Suite umfasst jetzt RT01–RT35. RT21–RT33 prüfen
alle 13 B-Menü-Filter mit 0,5 und 1,0 Intensität auf PNG, JPEG und einer bereits
retuschierten PNG (78 Exporte): volle Auflösung, Identität mit dem gerenderten
Effekt, neutrale Schwarz-Weiß-Kanäle und unveränderte Quellbytes. RT34 prüft
Schwarz-Weiß → Sepia als Bearbeitungskette, RT35 den unverändert abgewiesenen
unbekannten Modus. Vor der Programmänderung scheiterte RT21 am fehlenden
Filtermodus. Build und eigenständiger Runner verlangen alle 35 eindeutigen IDs.

Abschluss Build 6: nativer Paketbau, alle 35 Retusche-/Exportfälle einschließlich
78 Filterexporten und sämtliche bisherigen nativen Suites PASS. GUI-Smoke DE/EN,
neun Python-Vertragsfälle, Registry und Kit-Code-Gate bestanden. Gemountetes DMG:
Version 1.3.0, Buildnummer 6, Modell und bytegleiche DE/EN-Hilfe bestätigt.
DMG SHA-256: `3d98705ed3ecb4fec35e49ca9f1ceebbdd16aef5d4e20aa77743ff0b9fa4bca8`. Owner-Abnahme des installierten DMG ist offen.

## Releaseabschluss 1.3.0, Build 7

Dokumentationskorrektur ohne Änderung des Programmverhaltens: native DE/EN-
Aufnahmen mit synthetischem Porträt und Gebäude. Der vorherige HTML-Stand
scheiterte am einheitlichen nativen Screenshot-Maßstab. Der neue Vertrag prüft
alle Bildquellen, gemeinsame Pixeldichte, Tastatur-Scrollbereich und unveränderte
Lightbox für beide Hilfen und beide Webseiten. Neue Paketprüfung folgt.

Abschluss Build 7: alle bisherigen nativen Suites erfolgreich; zehn Python-
Prüfungen, Kit-Code-Gate und Registry PASS. Browser DE/EN: 25 Bilder mit Faktor
0,5, bei 485 und 1440 px kein Seitenüberlauf; seitliches Tastaturscrollen und
Gesamtansicht geprüft. Nach dem zusätzlichen Horizontwunsch wurde ausschließlich
die Hilfe im Paket aktualisiert und neu signiert; identischer Programmcode nach
Signaturentfernung und unveränderte übrige Bundle-Dateien nachgewiesen.
Finales DMG: `d1511b5532ad8c4ed01aa6f08713f2a0b1f3d2c2089169416f925f0efb25f816`.

## Nachbesserung nach 1.3.0

Die Hilfeprüfung erfasst alle 25 Bildschirmfotos in beiden Sprachen und den
beiden Webseiten. Breite Beispiele werden proportional eingepasst. Der
Browserlauf prüft 390, 768 und 1440 Pixel sowie Öffnen und Schließen der
Vergrößerung. Die drei neu aufgenommenen AppKit-Dialoge prüfen ihre jeweilige
Logo-Zuweisung gegen die gebündelte FotoSort-Datei. Der native Perspektivtest
prüft die Ablehnung eines kleinen Fassadenausschnitts, die Auswahl eines
größeren gültigen Kandidaten und den erhaltenen Bildausschnitt beim Rückfall.

## 1.3.1 · Abnahmekriterien

Native Ordnersperren: initial offen, Unterordner separat und über Elternsperre, Wiederherstellung nach Neustart, keine Vermischung von Fotojahren. GUI: Schlossaktion mit Maus und fokussierter Leertaste, korrekte Navigation nach Verriegelung, sichtbare rote Einträge im ungesperrten Beispiel. Updates: Appcast-Signatur, DMG-Signatur und Verhalten bei manipulierten Downloads prüfen. Deinstallation ausschließlich an synthetischen Kopien prüfen, einschließlich laufender Prozesse, Einstellungserhalt und Fremdidentität. Beide Hilfen und beide Webseiten prüfen Bilder lokal, Einpassung und Esc.


## 1.3.10 · Build 44

- Dateioperationen unter „Alle“ und „Aktuell“ prüfen. Im Filter „Ungesichtete“ einen Block über einen Tageswechsel löschen. Einzeldatei, letzte Datei des Jahres, Dateien in `aussortiert` und Mehrfachauswahl mit Arbeitsposition außerhalb der Auswahl prüfen. Tastatur, Kontextmenü und Hauptmenü nutzen. Vorschau, Arbeitsposition und ⌘Z nach jedem Vorgang prüfen.
- ⇧+↑/↓ von beiden Seiten prüfen. Erweitern, bis zur Ausgangszeile verkleinern und in Gegenrichtung weitergehen. Vorschau und bewegliches Ende müssen zusammenbleiben.
- Mit gedrückter ↓ über einen Tageswechsel blättern und mit ⌘[ zum Ausgangspunkt zurückkehren. Mit ⌘] wieder vorwärts gehen. Einen Eintrag löschen oder ausfiltern und prüfen, dass der Rücksprung ihn überspringt. Beide Fokusbereiche und einen aktiven Texteditor prüfen.
- Gleichnamigen Zeitraum und Sonderverzeichnis anlegen. Ein altes Jahr öffnen, „Später“ wählen und die Umstellung später über das FotoSort-Menü auslösen. Bei einem Konflikt nur den kollidierenden Ordner überspringen. ⌥-Kürzel, ⌥⌫ und ⌘Z an einer Testkopie prüfen.
- Das Arbeitsjahr erneut importieren. Ausgeschiedene oder verschobene Inhalte dürfen nicht wieder erscheinen. Export auf Deutsch und Englisch prüfen. Ein eintägiger Zeitraum trägt nur ein Datum. Alte Datumsvorsilben erscheinen nur einmal. Im CEWE-Testexport die Reihenfolge der Ordner prüfen.


## 1.3.10 · Build 45

- Ein Bild im Viewer zoomen, mit ⌥-Ziehen verschieben und mit linker Maustaste ein Rechteck ziehen. Auswahl an Bildrändern begrenzen. Klick, Esc und Bildwechsel lösen die Auswahl. Bildfokus, Dateibaum und Texteingaben bei ⌘C getrennt prüfen.
- Pixelkoordinaten bei allen acht EXIF-Ausrichtungen sowie mit vorhandener FotoSort-Drehung und Spiegelung prüfen. Die PNG in der Zwischenablage muss die Originalpixel des Ausschnitts enthalten.
- Abbrechen, Kopie und Ersetzen einer geprüften PNG auslösen. Herkunft, Sichtungsstatus und aktualisierte Projektsicherung prüfen. HEIC mit Zusatzdaten als Kopie speichern.
- Ein gedrehtes iPhone-Foto gezoomt beschneiden und die gespeicherte Kopie in Vorschau öffnen. Außerdem einen kopierten Ausschnitt in eine andere App einfügen. Dateibaum-, Video- und Bearbeitungskürzel mit den vorhandenen Regressionstests prüfen.

## 1.3.10 · Build 46

- Einen Ausschnitt kopieren und mit ⌘V im gleichen, dann in einem anderen Foto einfügen. Zusätzlich ein Bild aus Vorschau verwenden. ⌘V in Textfeldern und im Dateibaum separat prüfen.
- Den Ausschnitt frei verschieben, an Ecken und Kanten skalieren, mit Umschalt proportional skalieren und am runden Griff drehen. Ein Teil darf über den Bildrand ragen. In der gespeicherten Kopie endet er am Bildrand.
- Esc, Abbrechen im Speicherdialog und den Bildwechsel mit Übernehmen, Verwerfen oder Abbrechen prüfen. Die gestrichelte Linie bei beiden Einstellungen für „Bewegung reduzieren“ prüfen.
- Beim Beschneiden und Einfügen in ein gedrehtes iPhone-HEIC beide Formatoptionen in getrennten Durchgängen prüfen. Je Speichervorgang wird eine Datei erzeugt. Die Arbeitsdatei behält ihre Zusatzdaten. Aufnahmedatum, Farben und Ausrichtung in Vorschau prüfen.


## 1.3.11 · Build 47 und 48

- Kurzes HEVC-MOV und H.264-MP4 bei Start, Mitte und am Ende prüfen. Ein gedrehtes
  Video in JPEG und HEIC getrennt speichern. Ausrichtung, tatsächliche
  Standbildzeit, Metadaten und Namenskonflikte mit dem Partnerfoto prüfen.
- Tagesordner im Jahr und im Zeitraum anlegen. Einfache und benannte Ordner
  duplizieren. Konflikte, Sperren, Rückgängig und Wiederholen prüfen. Eine
  Mehrfachauswahl mit ↑ oder ↓ verlassen und die neue Arbeitsposition prüfen.
- Befehlsübersicht in Viewer, Steuerprogramm, Offline-Hilfe und Website auf
  Deutsch und Englisch öffnen. Beide PDF-Fassungen auf je zwei A4-Seiten,
  Tastenfarben, vollständige Rückwege und übereinstimmende Kürzel prüfen.
- Die native Befehlsprüfung mit den Belegungstabellen und Menüaktionen ausführen.
  Zur Negativprüfung ein Viewer-Kürzel lokal ändern und die Abweichung prüfen.


## 1.3.11 · Build 49

- Je zwei Zeiträume und Sonderordner in „Alle“ und „Aktuell“ mit ⌘-Klick
  auswählen. ↑ oder ↓ bewegt die Arbeitsposition und lässt eine Zeile markiert.
  Der Navigationstest prüft auch einen Arbeitsjahrpfad mit Alias.
- Im Bild zwei Ausschnitte absetzen, zweimal rückgängig machen und wiederholen.
  Ausschneiden schreibt die ausgewählten Pixel in die Zwischenablage und macht
  die Stelle transparent. Abbrechen im Speicherdialog behält die Bildsitzung.
- Farbeimer auf synthetischem Verlauf bei Toleranz 0 und 30 mit und ohne
  Nachbarschaft sowie geglätteten Kanten prüfen. Motivauswahl am synthetischen
  Porträt ausführen, Auswahl umkehren und Hintergrund transparent machen.
- Kopien in PNG und HEIC auf Alpha prüfen. JPEG muss weiß füllen. Arbeitsdatei
  und Originalarchiv vor dem Sichern unverändert lassen. Dateibaumkürzel und
  Rückfrage beim Bildwechsel prüfen.
- Hilfebildzuordnung und Übersetzungsstruktur durch Generator und Tests prüfen.
  A4-Beilage in beiden Sprachen kontrollieren. Für die Abnahme ein freigestelltes
  Foto als PNG in CEWE einsetzen und die Transparenz prüfen.

## 1.3.11 · Build 50

- Einen Ausschnitt mit Pfeiltasten um einen Bildpixel und mit ⇧ um zehn
  Bildpixel verschieben. Ein Klick in den Ausschnitt lässt ihn beweglich.
  Linksklick daneben und Eingabe setzen ihn in der Bildsitzung ab. Die
  Arbeitsdatei bleibt bis ⌘S unverändert. ⌥-Ziehen verschiebt die Ansicht.
- Im Abschnitt „Tastatursteuerung“ beider Hilfen steht jeder Katalogbefehl
  genau einmal in einer direkt sichtbaren Tabelle. Die Hilfeprüfung weist
  formale deutsche Anrede und mehr als zwei Bilder pro Unterabschnitt zurück.

## 1.3.12 · Build 51

- R dreht gegen den Uhrzeigersinn, ⇧R im Uhrzeigersinn. JPEG und HEIC anhand
  der Bildpixel prüfen, die aktuelle PDF-Seite und MOV anhand der gespeicherten
  Drehung. ⌘Z stellt den Ausgangszustand wieder her, ⇧⌘Z die ausgeführte Drehung.
- Viermal R stellt die Ausgangsausrichtung her. R und ⇧R heben sich auf.
  Eingebettete Zusatzdaten und vorhandene FotoSort-Drehattribute prüfen.
- Die Release-Vorprüfung weist veraltete Versionsbilder, abweichende Bilddateien
  und fehlende Versionshinweise in den README-Dateien zurück.

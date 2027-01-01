# Änderungsverzeichnis

## 1.5.5 – Build 69

- Beim Wechsel von 1.5.4 übernimmt die Fotojahresübersicht die gespeicherte Quelle eines angelegten Projekts, wenn Quelle und Ziel getrennt sind.
- Ein abgebrochener Erstimport erscheint in der Übersicht, sobald FotoSort den Projektordner angelegt und gekennzeichnet hat.

### Build 68

- Die Projektliste übernimmt angelegte Fotojahre. Falsch gespeicherte Quellen, die mit ihrem eigenen Ziel überlappen, werden aus der Liste entfernt.
- Der Import merkt nach erfolgreicher Prüfung oder nach dem Kopieren, welche Quelle zum Projekt gehört. Der Prüfsummen-Cache speichert während langer Prüfungen Zwischenstände und verwendet bei SMB die Freigabe zur Identifikation.
- Wenn die Prüfung weiterläuft, schließt sich der Hinweis auf die ausbleibende Antwort.

### Build 67

- Das Startfenster verwendet Logo, Seitenleiste und Kartenstil des Importfensters. Projektkarten zeigen Vorschau, Bestand und Quellstatus, sobald sie geladen sind.
- „Neue Fotos holen …“ prüft das gewählte Projekt in einer eigenen Ansicht. Sie zeigt neue und bekannte Medien, Fortschritt, Abbruch und bei ausbleibendem Fortschritt einen erneuten Versuch. Beim Wiederholungslauf verwendet FotoSort bereits gesicherte Prüfsummen für unveränderte Dateien.
- Kurzhinweise und Hilfe erklären das Aufklappen des Dateibaums in „Alle“, „Aktuell“ und „Manuell“.

### Build 66

- Das Startfenster zeigt deine Fotojahre und Zeiträume mit Sichten, Nachimport und Export. Bei einem neuen Fotojahr wählst du zuerst den Fotoordner. FotoSort schlägt das Jahr und die Ablage vor.
- Vor dem Import siehst du den vollständigen Zielpfad. Quelle und Jahresordner dürfen nebeneinander liegen. Nach dem Verschieben eines Fotojahrs bleiben abgeschlossene Importe im Journal berücksichtigt.

## 1.5.4 – Build 65

- Die bereits gelesenen Aufnahmezeiten bleiben beim Umbenennen von Dateien und Themenordnern erhalten. Beim Verschieben in den Papierkorb bleibt die zeitliche Reihenfolge der übrigen Dateien erhalten.
- Beim Verlassen eines leeren Live-Video-Filters stellt FotoSort die vorherige Arbeitsposition wieder her, sofern sie im gewählten Filter verfügbar ist.
- Im Dateibaummodus „Manuell“ bleiben Ordner aufgeklappt, wenn der Live-Video-Filter sie vorübergehend ausblendet.

## 1.5.3 – Build 64

- „Nur Live-Videos (iPhone)“ filtert MOV-Dateien anhand der QuickTime-Inhaltskennung und lässt sich mit dem Sichtungsstatus kombinieren. Die Videos können gesammelt aussortiert und in einem Schritt zurückgelegt werden. Die zugehörigen Fotos bleiben erhalten.
- Die Spezifikation beschreibt den vorhandenen HDR-Videoexport mit HEVC, 10 Bit, BT.2020 und Prüfung der Tonspuren.

## 1.5.2 – Build 63

- Beim MP4-Export werden lesbare Tonspuren erhalten und ausgelassene Spuren gemeldet. Bei ausschließlich unlesbaren Tonspuren bricht der Export ab.

## 1.5.1 – Build 61

- Direkt geöffnete Ordner unterstützen die Videodrehung mit R und ⇧R wie Zielprojekte.

### Build 60

- Direkt geöffnete Ordner unterstützen sofortiges Drehen und Spiegeln sowie das bestätigte Ersetzen der ausgewählten Bilddatei bei geeigneten Bearbeitungen.

### Build 59

- Drehen und Spiegeln funktionieren im Viewer auch bei HEIC-Dateien, bei denen macOS das verlustfreie Einbetten der Ausrichtung ablehnt.

### Build 58

- Licht und Farbe, Bildfilter und Schärfen bieten einen Vergleich mit ziehbarer Trennlinie.
- Bild hochskalieren (L): Faktor oder Pixelmaße wählen und eine neue Kopie speichern. Die Druckqualitätsprüfung berücksichtigt die native Auflösung.

## 1.5.0 – Build 57

- Vorhandene Zielprojekte im Viewer öffnen und bearbeiten, wenn das gewählte Quelllaufwerk nicht erreichbar ist.

### Build 56

- Gespeicherte Panoramen und HDR-Ergebnisse erscheinen sofort im Dateibaum des Viewers.

### Build 55

- Animierte GIFs pausieren, wie PDF-Seiten durchblättern und einzelne Bilder als JPEG oder PNG exportieren.
- Überlappende Fotos direkt über das Kontextmenü der markierten Dateien zusammensetzen.
- Projektordner mit Unterordnern ohne Import im Viewer öffnen.

### Build 54

- Animierte GIFs spielen direkt im Viewer ab.
- Überlappende Fotos automatisch ausrichten, überblenden und als PNG oder JPEG speichern.
- Einen Ordner ohne Import im Viewer öffnen und bearbeitete Bilder als neue Dateien speichern.

## 1.4.0 – Build 53 (rekonstruiert)

- Die integrierte Werkzeugleiste bleibt standardmäßig einzeilig. Zoom lässt sich über „Werkzeuge anpassen“ einblenden.
- Die Importbestätigung zeigt die Verteilung nach Aufnahmejahr. FotoSort warnt vor verschachtelten Jahresordnern.
- Ein abgebrochener Import bleibt offen. Der Drehhinweis berücksichtigt die Nettodrehung.
- Das Paketprotokoll nennt den Git-Commit und den Zustand des Arbeitsbaums.

## 1.4.0 – Build 52

- Importfenster und Jahreswahl überarbeitet. Bearbeiten- und Fenster-Menüs ergänzt.
- Beide Drehrichtungen in der Werkzeugleiste sichtbar. Deutsche Texte und Ordnerbegriffe vereinheitlicht.
- PDF-Vorprüfung und Release-Automatisierung ergänzt. Native Test-Apps werden nach dem Test abgemeldet.

## 1.3.12 – Build 51

- R dreht Fotos, Videos und die aktuelle PDF-Seite um 90° gegen den Uhrzeigersinn, ⇧R im Uhrzeigersinn. Rückgängig und Wiederholen berücksichtigen beide Drehrichtungen.
- „Über FotoSort“ ist in beiden Hilfen neu aufgenommen. Der Build und die Release-Vorprüfung gleichen Versionsangabe und Prüfsumme der Bilder mit dem Freigabestand ab. Die aus den Kürzeln erzeugten Tabellen ersetzen die frühere Abbildung der Tastaturhilfe.

## 1.3.11 – Build 50

- Einen eingefügten Ausschnitt mit Eingabe oder einem Linksklick daneben absetzen. Pfeiltasten verschieben ihn um einen Bildpixel, mit ⇧ um zehn. ⌘S speichert die Bildsitzung.
- Die deutsche Hilfe spricht dich durchgängig mit „du“ an. Jedes Korrekturwerkzeug hat eine eigene Anleitung mit passenden Bildern. Die Befehlsgruppen sind direkt in der Tastaturhilfe sichtbar.

### Build 49

- Mehrere Ausschnitte im selben Bild platzieren, ausschneiden, beschneiden und zusammen sichern. Die Sitzung hat eine eigene Rückgängig-Folge. Der Farbeimer füllt Flächen oder macht sie transparent. Die Motivauswahl arbeitet lokal.
- Eine Pfeiltaste löst auch die Mehrfachauswahl von Zeitraum- und Sonderordnern auf. Die Website bietet die A4-Befehlsübersicht im Kopfbereich an.
- Die zweisprachige Hilfe beginnt die Sichtung mit einer Übung an fünf Fotos. Gezielte Abbildungen stehen direkt bei der jeweiligen Anleitung.

### Build 48

- Die zweisprachige Befehlsübersicht ist im Menü „Hilfe“, in der Online-Hilfe und auf der Website verfügbar. Das A4-Blatt verwendet dieselben Tastenfarben in der Tastaturgrafik und in den Erklärungen.
- Ein Build prüft, ob die Befehlsdatei zu den Tastenbelegungen im Viewer passt und die erzeugten HTML-Seiten aktuell sind.

### Build 47

- V speichert Standbilder auch am Ende kurzer MOV-Clips. Der Kopierdialog bietet JPEG oder HEIC. FotoSort verwendet die Aufnahmezeit des Videos mit dem Zeitversatz des gewählten Bildes.
- ⇧⌘N legt ein Tagesverzeichnis im Jahr oder im Zeitraum der Arbeitsposition an. ⌘D dupliziert ein ausgewähltes Tagesverzeichnis. Kopien erhalten einen freien Namen.
- ↑ und ↓ ohne Zusatztaste verlassen eine Mehrfachauswahl und gehen einen Schritt von der Arbeitsposition aus weiter.

## 1.3.10 – Build 46

- **Bildauswahl:** Ein Rechteck in Originalauflösung kopieren oder das Bild darauf beschneiden. Die schwarz-weiß gestrichelte Markierung wandert und berücksichtigt die macOS-Einstellung „Bewegung reduzieren“.
- **Einfügen:** Einen Ausschnitt aus der Zwischenablage im gleichen oder in einem anderen Foto platzieren, verschieben, frei oder proportional skalieren und drehen. Eingabe öffnet den Speicherdialog.
- **Dateiformate:** Für Kopien von JPEG- oder HEIC-Zielbildern stehen JPEG und HEIC zur Wahl. Pro Speichervorgang entsteht eine Datei. Andere Zielbilder ergeben PNG. Eine Arbeits-PNG lässt sich bei nachgewiesenem Erhalt von Farbprofil, Farbtiefe und Metadaten direkt ersetzen.
- **Dateibaum:** Die Vorschau folgt dem beweglichen Ende der ⇧-Auswahl auch beim Verkleinern. „Zurück“ und „Vorwärts“ wechseln zwischen besuchten Arbeitspositionen. Auf deutscher Tastatur funktionieren ⌘⌥5 und ⌘⌥6.
- **Sonderverzeichnisse:** Alle freien Buchstaben von A bis Z lassen sich als ⌥-Kürzel zuweisen. Neue Verzeichnisse verwenden `SD-` auf der Platte und im Export. Ältere Arbeitsjahre lassen sich einzeln umstellen.
- **Zeiträume:** Im Export steht das Datum vorn, etwa `02-03-bis-02-11-Test`. Zeitraum und Sonderverzeichnis können denselben Anzeigenamen haben.

## 1.3.9 – Build 42

- Ein heller Strich zeigt die Arbeitsposition im Dateibaum unabhängig von der blauen Auswahl. Umschalt- und Befehlstaste erweitern die Auswahl. Escape kehrt zur Arbeitsposition zurück.
- Blendet ein Filter die aktuelle Datei aus, sucht FotoSort von ihrer Position im vollständigen Baum weiter.
- Aussortieren und Zurücklegen stehen im Datei-Kontextmenü. Konfliktfreie Ordnertransfers laufen direkt. Beim Entfernen leerer Ordner ist „Abbrechen“ vorausgewählt.
- Das Viewer-Gesamtbild in Hilfe und Website zeigt die vollständige Iconleiste in einer Zeile.

### Build 41

- Datei-, Ordner- und Sichtungsbefehle teilen sich Zielprüfung und Ausführung.
- Beim Aussortieren, Verschieben oder Löschen bestimmt die bisherige Arbeitsposition, wo es im Dateibaum weitergeht. Kopieren und Duplizieren halten die sichtbare Arbeitsposition fest.
- Die Hinweise bei einem fehlgeschlagenen Rückgängig einer Ausrichtungsänderung unterscheiden eine geänderte Datei von einer Ausrichtung, die sich nicht verlustfrei wiederherstellen lässt.

### Build 40

- **Papierkorb:** Sind Dateien und eine Ordnerzeile gemeinsam markiert, verschiebt FotoSort die markierten Dateien. ⌘Z stellt sie gemeinsam wieder her.
- **Videoschnitt:** HLG und PQ bleiben beim Kürzen und Zuschneiden HDR. Der Export speichert HEVC mit 10 Bit. Die Tonspuren werden ohne Neukodierung übernommen.
- **Zoom:** ⌘+, ⌘− und ⌘0, ⌥-Scrollen und ⌥-Pfeile vereinheitlichen Zoomen und Verschieben. Ein Rechtsklick öffnet das Bildkontextmenü.
- **Hilfe und Website:** Der Videoschnitt zeigt denselben synthetischen Küstenclip wie die Videovorschau.

### Build 39

- Ordnerbewegungen bleiben nach Drehen und Spiegeln rückgängig und wiederholbar. Der Viewer meldet, wenn eine Ausrichtung nur in FotoSort gespeichert wird.
- ⌘⌫ legt Dateien ohne Rückfrage in den Papierkorb. ⌘Z stellt sie wieder her. Endgültiges Löschen über ⌥⌘⌫ fragt ausdrücklich nach.
- Dateien, Tages-, Zeitraum- und Sonderordner lassen sich direkt im Dateibaum umbenennen. Ungültige oder belegte Namen lassen das Eingabefeld geöffnet.
- Bearbeitungsfenster, HDR-Vorschau, Videoschnitt und Vergleich öffnen zunächst auf der nutzbaren Bildschirmfläche. Größe und Lage werden je Fenstertyp gespeichert.

## 1.3.8 – Build 38

- **R, X und Y:** Drehen und Spiegeln wirken sofort auf das ausgewählte Arbeitsbild. JPEG, PNG, TIFF und HEIC mit einem Bild speichern die Ausrichtung verlustfrei in der Arbeitsdatei. Rückgängig und Wiederholen stellen die Ausrichtung wieder her.
- RAW, GIF, BMP und weitere Formate ohne passende Ausrichtungsmetadaten zeigen die Änderung in FotoSort sofort an. Beim Umwandeln wird die Ausrichtung in die Kopie übernommen.

## 1.3.7 – Build 37

### Wichtige Korrekturen

- **Erneuter Import:** Seit 1.0.0 konnten gelöschte Arbeitsdateien oder Originale nach einer Bearbeitung oder Drehung erneut importiert werden. FotoSort berücksichtigt jetzt auch abgeschlossene Importe im Journal. Der Bericht unterscheidet neue, vorhandene und früher importierte Inhalte.
- **Dateibaum:** In 1.3.5 und 1.3.6 konnte die Leertaste nach dem Aussortieren an eine falsche Stelle springen. ⌥ mit einem Buchstaben und ⌥⌫ konnten auf die Vorschau statt auf die markierten Dateien wirken. Die Auswahl folgt jetzt der Reihenfolge im Dateibaum. Kontextmenü und Tastenkürzel setzen Auswahl und Vorschau nach dem Verschieben gleich.

Wer vor 1.3.7 Arbeitsdateien gelöscht, gedreht oder bearbeitet und danach erneut importiert hat, sollte nach wieder aufgetauchten Dateien und Kopien mit Namen wie `_1` suchen. Auch andere Namenskonflikte können solche Zusätze erzeugen. Prüfen Sie die Dateien deshalb einzeln, bevor Sie sie entfernen.

## 1.3.6 – Build 36

- Videoschnitt behält seine Fenstergröße auch nach dem Laden großer Standbilder und Zeitleistenbilder. Bedienelemente bleiben sichtbar.
- Bearbeitungstasten wirken bei Dateibaumfokus auf eine einzelne ausgewählte Datei. Mehrfachauswahl, Ordner und Texteingaben bleiben geschützt. Menü und Werkzeugleiste folgen derselben Regel.
- Z öffnet den Videoschnitt. Q bleibt Druckqualität. Die Leertaste bleibt Aussortieren/Zurücklegen.

## 1.3.6 – Build 35 (Testbuild)

- Einheitliche Speicherauswahl für Bildbearbeitungen einschließlich Drehen und Spiegeln. Kopien mit wählbarem Namen und bestätigtem Überschreiben, optionales Ersetzen der Arbeitsdatei bei unterstützten Formaten.
- Separates Videofenster mit Zeitkürzung, Bildbeschnitt, Seitenverhältnissen, genauer Vorschau und Export mit Ton, Fortschritt und Abbruch.
- Native Speicher- und Videoexporttests sowie aktualisierte Hilfe. HDR-Videoexport bleibt offen und wird mit einem Hinweis abgewiesen.

## 1.3.5 – Build 34

- ↑ und ↓ sowie „Zurück“ und „Weiter“ folgen dem Dateibaum einschließlich Sonderverzeichnissen, Andere-Jahre und Zeiträumen. Die blaue Markierung bleibt beim Ordnerwechsel sichtbar.
- Das Filtersymbol blendet verriegelte Ordner aus. „Alle Ordner entriegeln“ hebt die Sperren auf. Bei automatisch ausgeschaltetem Filter erscheint ein Hinweis.
- Das Umbenennungsfeld hat Platz für die Schrift. Der Viewer übernimmt die gewählte Sprache für die macOS-Fensterbefehle.

- Der Dateibaum bietet Sammelaktionen und Menüs für Zeiträume und Sonderverzeichnisse. Tages-, Zeitraum- und Sonderordner lassen sich direkt in der Zeile umbenennen.
- Verriegelte Ordner bleiben beim Klick auf das Schloss sichtbar und werden beim Blättern übersprungen.
- Der aktive Arbeitsbereich ist sichtbar. ⌘A markiert sichtbare Dateizeilen. Ein beginnender Ziehvorgang mit gedrückter Wahltaste kopiert.
- Einzeldruck auf ↑ oder ↓ markiert das verlassene ungesichtete Medium als gesichtet. Tastaturwiederholungen blättern ohne zusätzliche Markierungen. Die Fotobuch-Auswahl verwendet geeignete Dateien außerhalb von `aussortiert`.
- Rückgängig erkennt Arbeitsdateien auch nach Änderungen der Dateiliste. Manuell angelegte Tagesordner bleiben erhalten.

## 1.3.4 – Build 28

- Die Offline-Hilfe und die Website erläutern auf Deutsch und Englisch den Sichtungsstatus, die Fotobuch-Vormerkung, den Vergleich und die Projektsicherung. Abbildungen mit Versionsnummer zeigen 1.3.4 in der bisherigen Größe.
- Die Release-Prüfung vergleicht beide ausgelieferten Hilfeseiten samt Bilddateien mit dem Stand im Repository.
- Das Steuerfenster startet bei genügend Bildschirmhöhe größer, damit die unterste Import-Kachel vollständig sichtbar ist.

## 1.3.3 – Build 27

[Release 1.3.3 mit DMG und SHA-256-Prüfsumme](https://github.com/vfi64/FotoSort/releases/tag/v1.3.3).

- Bei anhaltenden Schreibfehlern wächst der Warteabstand zwischen Sicherungsversuchen auf bis zu 60 Sekunden. Nur der erste Fehler einer zusammenhängenden Störung wird protokolliert.
- Die Release-Vorprüfung prüft die Fünf-Sekunden-Grenze unabhängig von der Auslastung des Macs und führt zusätzlich den nativen Timer-Test aus.

### Änderungen in Build 26

- Bei einem Schreibfehler der Projektsicherung lässt sich der Viewer nach ausdrücklicher Auswahl schließen oder beenden. Am Medium gespeicherte Entscheidungen bleiben erhalten.
- Auch bei fortlaufenden Entscheidungen startet FotoSort spätestens nach fünf Sekunden einen Sicherungsversuch. Nach einem Schreibfehler wartet es zwei Sekunden bis zum erneuten Versuch.

### Änderungen in Build 25

- FotoSort speichert Sichtungsentscheidungen sofort am Arbeitsmedium und bündelt die portable Sicherung mit der letzten Medienposition. Beim Schließen des Viewers werden offene Änderungen sofort gesichert.
- Die Release-Vorprüfung prüft das gebündelte Schreiben und die sofortige Sicherung beim Schließen am Viewer des vorgesehenen DMG.

### Änderungen in Build 24

- Die Leertaste wählt nach dem Aussortieren das nächste sichtbare Medium außerhalb von „aussortiert“. Im Modus „Aktuell“ klappt der alte Ordner beim Ordnerwechsel zu.
- Der Fotovergleich bietet Schaltflächen für das vorherige und nächste Paar. Beim Aussortieren des linken Fotos rückt das rechte nach links, sofern ein weiteres Vergleichsfoto verfügbar ist.

### Änderungen bis Build 23

- Eigene Sichtungszustände und unabhängige Fotobuch-Vormerkung mit passendem Exportfilter.
- Sonderverzeichnistypen, Sperren, Tagesgruppen und letzte Medienposition im Arbeitsjahr mitführen.
- Medien nach Aufnahmezeit innerhalb ihres Ordners sortieren und zwei Fotos mit synchronem Zoom und Ausschnitt vergleichen.
- Beim Blättern mit ↑ und ↓ wird das verlassene, ungesichtete Medium außerhalb von „aussortiert“ grün. Der Vergleich bleibt beim Blättern mit ← und → offen und stoppt auf Wunsch an der Ordnergrenze.
- Der Projektstand sichert Behalten und Fotobuch-Vormerkungen für Kopien ohne Dateiattribute. FotoSort prüft reservierte Ordnernamen anhand des geöffneten Arbeitsjahrs und synchronisiert Projektdateien vor dem Austausch.
- Englische Projekt-README mit deutscher Fassung und Abbildungen von Steuerprogramm und Viewer.

## 1.3.2 – Build 21

[Release 1.3.2 mit DMG und Prüfsummen](https://github.com/vfi64/FotoSort/releases/tag/v1.3.2).

- Build 21 öffnet beim ersten Aussortieren eines Mediums den Unterordner „aussortiert“. Beim Auf- und Zuklappen sowie nach Dateioperationen behält der Dateibaum seine Scrollposition so weit wie möglich bei.

- Build 20 räumt auch Tagesordner auf, in denen nur verifizierte Finder-Metadaten liegen. Im Modus „Aktuell“ öffnen die Pfeiltasten den passenden Tagesordner auch bei vollständig eingeklapptem Dateibaum.

- Build 19 entfernt beim Öffnen des Viewers bereits leere, offene Tagesordner. Nach dem Kopieren oder Verschieben von Dateien folgt die Dateibaumauswahl dem eingefügten Bild wieder. Das Schema in Hilfe und Website zeigt die Reihenfolge im Viewer.

- Build 18 sortiert Dateien beim Einfügen in die Jahreszeile nach dem Aufnahmedatum ein und legt fehlende Tagesordner an. „Andere-Jahre“ steht vor den datierten Ordnern. Leer gewordene Tagesordner werden automatisch entfernt. Leere Zeitraumverzeichnisse bleiben verfügbar.
- Beim Blättern mit den Pfeiltasten klappt „Aktuell“ wieder den verlassenen Ordner zu und den nächsten auf. Das Info-Bild in Hilfe und Website zeigt das Programmsymbol und die aktuelle Version.

- Build 17 zeigt bei deutscher Sprache „bis“ in Zeitraumverzeichnissen, verwendet ein Viewer-Icon mit Lupe und blendet die Gruppe „Vorschauqualität“ in der Standard-Werkzeugleiste aus. Hilfe und Webfassungen verwenden das FotoSort-Icon und kürzere Bildschirmaufnahmen.
- Build 16 ergänzt unter „Licht und Farbe“ eine dosierbare Automatik mit optionalem Weißabgleich und Regler für Tiefen, Mitteltöne und Lichter. Der Horizont wird manuell ausgerichtet.
- Tab und Pfeiltasten wechseln in FotoSort-Entscheidungsfenstern zwischen den Schaltflächen. Das Menü „Bearbeiten“ und die Jahreszeile bieten „Neues Zeitraumverzeichnis …“. Die Werkzeugleiste bietet HDR für eine passende Mehrfachauswahl.
- Beim Blättern mit den Pfeiltasten verwendet der Viewer die vorbereitete Medienreihenfolge erneut. Änderungen an Dateien, Filtern und Ordnersperren aktualisieren die Liste.
- Build 15 ordnet Zeitraumverzeichnisse nach ihrem ersten Tag und überträgt die datierten Namen beim Export. Sonderverzeichnisse stehen mit eigenem Symbol oberhalb der Trennlinie. Tagesordner können einen Zusatz zum Datum erhalten.
- Ganze Tage lassen sich mehrfach auswählen, verschieben, kopieren und gemeinsam rückgängig machen. Ziehen, Menü „Bearbeiten“ und Kurzbefehle verwenden dieselben Ablageprüfungen. Sonderverzeichnisse werden im Verwaltungsfenster erstellt, umbenannt und nur leer gelöscht.

- Zeitraumprojekte mit frei wählbarem Beginn und Ende, benanntem Projektordner, Importvorschau und parallelen Jahresordnern mit Tagesunterordnern.
- Eigene Ordner direkt unter einem Fotojahr anlegen und verriegeln. Ganze Tagesordner innerhalb desselben Jahres per Drag-and-drop verschieben oder mit Wahltaste kopieren. Gleichnamige Ordner zusammenführen und Namenskonflikte einzeln oder für den Vorgang behandeln. Die Ablage bleibt in Sichtung, Import und Export nachvollziehbar.
- Virtuelle Tagesgruppen bleiben für die Ansicht verfügbar.
- Lokale HDR-Zusammenführung für Belichtungsreihen mit Vorschau, 10-Bit-HEIF und sRGB-JPEG fürs Fotobuch.

## 1.3.1 – Build 11

- Ordnersperren mit Wiederherstellung pro Fotojahr, Sortierung nach Name und Sperrstatus sowie „Nur offene Ordner“ als eigener Schalter.
- Manuelle Suche nach signierten GitHub-Updates und Deinstallation im FotoSort-Menü. Der eigenständige Deinstaller ist weiterhin im DMG enthalten.
- Hilfe und Webseiten teilen sich Dunkelmodus-Screenshots mit sichtbaren offenen, gesperrten und aussortierten Einträgen. Die Bilder passen proportional ins Fenster und schließen vergrößert auch mit Esc.
- Die zweisprachige Hilfe enthält eine Viewer-Gesamtansicht, drei Formattabellen und neue Beispiele für Wischfinger und Videovorschau.
- Nativer macOS-CI-Build mit fokussierten Tests für Navigation, Ordnersperren, Korrekturen und Deinstallation.
- Breite Screenshots werden in Hilfe und Website vollständig und proportional eingepasst. Aufnahmedatum, Druckqualität und Sonderverzeichnisse zeigen in der App und in neuen Hilfebildern das FotoSort-Logo.
- Die automatische Perspektivkorrektur bevorzugt das größte gültige Viereck. Bei kleinen Treffern bleibt das ganze Bild für die manuelle Eckenauswahl sichtbar.

## 1.3.0
- Build 7: richtige native Vorher-/Nachher-Beispiele für rote Augen, Perspektive und Horizont; einheitlicher Screenshot-Maßstab mit seitlich verschiebbaren breiten Ansichten in Hilfe und Website. Programmfunktionen unverändert gegenüber Build 6.
- Nachbesserung Build 6: Speichern aller B-Menü-Filter repariert; der Modus fehlte im gemeinsamen Exportpfad. Native Prüfungen für alle 13 Filter, zwei Intensitäten, PNG/JPEG und bearbeitete PNGs sowie Schwarz-Weiß → Sepia.
- Nachbesserung Build 5: Randretusche verwendet den örtlichen Hintergrund in unverändertem Maßstab; falsche Himmels-/Bildteile durch die Standardverkleinerung des Kachelfilters beseitigt. Zehn zusätzliche native Hintergrundtests für Pinsel und Bildmasken.
- Nachbesserung Build 4: Wischfinger-Mausbedienung in beiden Bildflächen; native Ereignisprüfungen statt ausschließlicher direkter Funktionsaufrufe; Vollbildlayout mit reservierten Zusatzfensterflächen und erneuter Maximierung nach dem Vollbildwechsel.
- Nachbesserung Build 3: O für Objektentfernung, W/Umschalt+W für Wischfinger; gespiegelter Bild-/Maskenkontext gegen Randreste; manueller Wischfinger mit voller Vorschau und sicherer PNG-Kopie; Bildfenster nutzt nach D/M/I/? wieder freien Platz.
- Lokale Objektretusche mit Original/Auswahl und Ergebnisvorschau, Objektauswahl über macOS Vision, Pinsel, Radierer, Rückgängig/Wiederholen und synchronisiertem Zoom.
- Verifiziertes LaMa-Core-ML-Modell im App-Paket; lokale Inferenz ohne Foto-Upload. Vorschau in voller Ausgabeauflösung, unveränderte Originale und Speichern als separate PNG-Kopie.
- Automatische Rote-Augen-Erkennung mit nativen Pupillenmarkierungen, korrigierter Bitmap-Zeilenrichtung und Schutz vor warmbraunen Fehlmarkierungen repariert.
- 20 direkte native Retusche-/Exportprüfungen, Rote-Augen-Regression und Integritätstests im Paketbau; synthetische Dokumentationsmotive für Gebäude, rote Augen und Objektretusche.
- Aktualisierte zweisprachige Hilfe/Webseiten und Modelllizenznachweise. Breites Refactoring erst in 1.3.1. Reales Fotojahr, CEWE und weitere Macs bleiben separat abzunehmen.

## 1.2.2
- Navigation regressions now call the production controller and viewer functions in the actual executables; replace the separately compiled function copies.
- Preserve T01–T37 (T06 has three explicit subcases), add configured/historical topic and rejected-topic coverage, and reject missing, duplicate, failed or incomplete native test results.
- Add a standalone native navigation runner with source/binary hashes, toolchain identity and an isolated negative control; share compilation inputs with packaging and GUI smoke tests.
- Correct current documentation, language/help instructions and screenshot zoom instructions; regenerate bilingual help and website while preserving screenshot widths.
- Local release candidate: full-year, CEWE and broader hardware acceptance remain open. No new editing feature or change to normal navigation behavior.

## 1.2.1
- Limit the display width of six screenshots in both languages of the integrated help and website; preserve image zoom and resolution.

## 1.2.0
- Native image editing: red-eye, perspective and horizon correction, sharpening, color and tonal adjustment, filters, and protected editing copies.
- Export with nine combinations of format and selection filters; preserves the folder structure.
- Viewer controls, navigation, media conversion, bilingual help and updated documentation screenshots.
- Standalone bilingual macOS uninstaller with optional preference removal and active-process protection.
- Local candidate accepted by owner; full-year, CEWE and broader hardware validation remain open. Ad-hoc signed, not notarized.

## 1.1.2
- Expanded image, RAW and video format support; conversion and rotation.
- Temporary playback conversion for non-native video formats.
- Multi-page PDF navigation, individual page rotation and image export.
- Format indicators, bilingual tooltips and updated media documentation.

## 1.1.1
- Persistente Bildvergrößerung mit Schließkreuz in Website und Hilfe.
- GPS-Kartenlink auf ausdrücklichen Klick.
- Gruppierte vollständige Metadaten.
- Releaseplan bis 1.2.0 aktualisiert.

## 1.1.0 – Veröffentlicht
- Deterministische Projektübersicht mit lokaler und CI-Aktualitätsprüfung.
- Natives About-Fenster mit Logo, Version, Lizenz und Repository-Link.
- Neues Logo und App-Icon, überarbeitetes Steuerfenster mit Statusanzeige, Kennzahlen, Darstellungseinstellungen und vier Hover-Hinweisen.
- Ctrl+Cmd+F repariert und Tastaturhilfe bereinigt. Gemeinsamer bestätigter Programmabschluss mit Schutz laufender Importe und Konvertierungen.
- Fremdjahresmedien werden in `Andere-Jahre` importiert und in die Viewer-Navigation einschließlich Sichtungszuständen aufgenommen. Reservierter Ordnername geschützt. Native Prüfungen 0109 bestanden.
- Anforderungen und Entwicklungsplanung dokumentiert.
- Akzeptanzkriterien, Bedienabläufe, Fehlerbehandlung, Testfreigaben und Messverfahren vor dem Swift-Prototyp präzisiert.
- Projektverwaltung vereinheitlicht; eigener Quellcode unter Apache-2.0.

## 1.0.1

FotoSort 1.0.1: Apple Silicon, macOS 27.0+, integriertes FFmpeg (VideoToolbox), GIF-Einzelbildexport, HEIC-Konvertierung. Ad-hoc-signiert, nicht notarisiert. Anwender bestätigt Bild-/Videorotation und Konvertierung auf einem Mac. Weitere Macs und CEWE-Kompatibilität offen. FFmpeg-Quellarchiv und Lizenztexte im DMG; Herausgebersignatur nicht unabhängig geprüft. Build: python3 Prototypes/Integration/build-dmg.py /tmp/FotoSort-build (Python 3.12+, Xcode).

## 1.0.0

FotoSort 1.0.0 – privat erprobter Stand 0069, Abschlussprüfung 0070 PASS.

- Jahresimport mit SHA-256, Duplikaterkennung, Dateizeitstempeln und Wiederaufnahme nach simulierten Abbrüchen.
- Native Sichtung, Dateibaum, EXIF, Hilfe, Werkzeugleiste, konfigurierbare Themenordner, Rücksortierung, Bild- und Videorotation.
- Rotation wird als Dateiattribut gespeichert; externe Programme beachten dieses nicht zwingend. Konvertierung kann die Orientierung übernehmen. Videokonvertierung benötigt ffmpeg.
- Papierkorb mit Bestätigung; kein FotoSort-Undo für Papierkorb.
- 37 Navigationstests, Rotationsgeometrie, Eingabevalidierung, Import-, Kollisions- und Wiederaufnahmetests bestanden. Keine vollständige Sicherheitsgarantie.
- Offen: CEWE-Kompatibilität, alle Medienvarianten, Mehrjahres-Konfiguration, Datenträgerwechsel und weitere Macs. Ad-hoc-signierter, nicht notarisierter Build für die Architektur des Build-Macs.

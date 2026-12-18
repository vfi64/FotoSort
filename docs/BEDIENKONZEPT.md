# FotoSort – Bedienkonzept für Dateibaum, Auswahl und Bildansicht

Für die Umsetzung gilt die Build-Reihenfolge im Entwicklungsplan. Die Versionsaufteilung unter D1 hält den früheren Vorschlag fest.

Analyse von 1.3.8 (Build 38, `main` = `aef31e7`) und Vorschlag für die nächsten Versionen.
Grundlage: Volkers Rückmeldung vom 18.12.2026. Geprüft durch Lesen des Codes, ohne Build und ohne Testlauf.

---

## Teil A – Ist-Zustand in 1.3.8

### A1. Aufrufwege für Dateioperationen

Bildbearbeitungen (R, X, Y, H, P, S, C usw.) laufen schon heute über einen gemeinsamen Weg (`perform`). Taste, Werkzeugleiste, Menü und Kontextmenü verhalten sich gleich.

Bei den **Dateioperationen** gibt es je nach Aufrufweg eigene Funktionen:

| Vorgang | Taste | Kontextmenü (rechte Maustaste) | Menü „Bearbeiten“ / „Sichtung“ | Ziehen mit der Maus |
|---|---|---|---|---|
| Papierkorb, eine Datei | ⌘⌫ bei Dateibaumfokus → `batchTrash` | „In Papierkorb verschieben“ → `trashMedia` | „In den Papierkorb legen“ → wie Taste | – |
| Papierkorb, mehrere | ⌘⌫ → `batchTrash` | „Auswahl in Papierkorb“ → `batchTrash` | wie Taste | – |
| Aussortieren / Zurücklegen | Leertaste | **fehlt** | „Sichtung“ | – |
| Sonderverzeichnis | ⌥+Buchstabe, ⌥⌫ | „In Sonderverzeichnis legen“, „In Tagesverzeichnis zurücklegen“ | – | Ziehen in den Sonderordner |
| Verschieben / Kopieren | ⌘X, ⌘C, ⌘V, ⌘⌥V | Ausschneiden, Kopieren, „Verschieben …“ | Ausschneiden, Kopieren, Einsetzen | Ziehen, ⌥+Ziehen kopiert |
| Duplizieren | ⌘D | „Duplizieren“ | – | – |

Dieselbe Operation heißt dreimal unterschiedlich: „In Papierkorb verschieben“, „Auswahl in Papierkorb“, „In den Papierkorb legen“. In den Menüs stehen die Tastenkürzel meist nicht dabei.

### A2. Deine Beobachtung zum Löschen, belegt im Code

Eine einzelne Datei erzeugt zwei verschiedene Dialoge:

- **⌘⌫ oder Menü** (`batchTrash`): Titel „Ausgewählte Arbeitsdateien in den Papierkorb?“, als Text nur die Zahl „1“, Knopf „Papierkorb“.
- **Kontextmenü** (`trashMedia`): Titel „Datei in den Papierkorb verschieben?“, der vollständige Pfad und ein Hinweistext, der auch in der englischen Oberfläche deutsch erscheint, Knopf „In Papierkorb verschieben“.

Beide Wege lassen sich nicht mit ⌘Z rückgängig machen.

### A3. Cursor nach einer Operation: fünf verschiedene Regeln

Das ist die Hauptursache für die „unlogischen“ Positionen:

1. **Leertaste, ⌥+Buchstabe, Kontextmenü „Sonderverzeichnis“**: die Regel aus 1.3.7 (nächste nicht aussortierte Datei unter der letzten markierten Zeile, sonst darüber, sonst der Ordner).
2. **Papierkorb über das Kontextmenü**: die nächste sichtbare Datei, sonst die vorige.
3. **Papierkorb über ⌘⌫ oder Menü**: `index = min(max(0, index), paths.count - 1)`. Das ist die Position in der **Importreihenfolge**, nicht im Dateibaum. Der Cursor landet auf einer Datei, die zufällig an dieser Stelle der internen Liste steht. **Das ist ein Fehler.**
4. **Verschieben, Kopieren, Duplizieren, Einsetzen und Ziehen**: Der Cursor folgt der übertragenen Datei an ihr Ziel, bei mehreren der zuletzt übertragenen. Wer beim Durchblättern eine Datei in einen anderen Tag verschiebt, verliert seine Stelle.
5. **Ordneroperationen**: Die verschobenen Ordner bleiben markiert.

### A4. Auswahl, Vorschau und Fokus heute

- **Vorschau** (`index`): die angezeigte Datei.
- **Auswahl**: die blau markierten Zeilen. Alle sehen gleich aus.
- **Fokus**: Dateibaum oder Bildbereich (`lastWorkingAreaWasTree`). Er entscheidet seit 1.3.6, ob ein Befehl auf die Auswahl oder auf das angezeigte Bild wirkt.

Folgen bei Mehrfachauswahl:

- Die Vorschau bleibt auf der letzten einzeln gewählten Datei. Im Baum ist nicht erkennbar, welche das ist.
- ⇧+Klick und ⌘+Klick zeigen die hinzugekommene Datei nicht an.
- ⇧+Klick über eine Tagesgrenze nimmt die Ordnerzeile mit. Die Auswahl ist dann gemischt, und viele Befehle tun ohne Meldung nichts.

### A5. Dialoge

- Die Tastaturbedienung ist größtenteils schon da (`DialogKeyboard`): Tab und Pfeiltasten wechseln zwischen den Knöpfen, Esc bricht ab, der aktive Knopf ist blau.
- In den meisten Bestätigungen ist „Abbrechen“ schon vorausgewählt. Ausnahme: Beim Speicherdialog der Bildbearbeitung ist es „Kopie erstellen …“.
- Uneinheitlich sind Titel, Knopftexte, Inhalt (Pfad, Zahl oder Name) und Übersetzung.

### A6. Zoomen und Verschieben

| Fenster | Verschieben | Zoomen |
|---|---|---|
| Bildbereich des Viewers | Ziehen ohne Taste, Scrollen, ⇧+Pfeiltasten | + − 0, ⌘+Scrollen, Zusammenziehen auf dem Trackpad, Doppelklick |
| Rote Augen, Perspektive, Horizont | ⌥+Ziehen (ein Klick setzt Punkte) | nur der Regler |
| Licht und Farbe, Filter, Schärfen | Ziehen ohne Taste | nur der Regler |
| Objekte entfernen, Wischfinger | ⌥+Ziehen (Ziehen malt) | Regler, Zusammenziehen |

Außerdem öffnet im Bildbereich schon ein **einfacher Linksklick** das Kontextmenü (`PreviewView.mouseUp`). Auf dem Mac ist das unüblich.

### A7. Fenstergröße der Bearbeitungen

Die Fenster haben feste Startgrößen: Korrekturen 1200 × 760 (Licht und Farbe 1350), Retusche und Wischfinger 1100 × 720, Videoschnitt 1000 × 820, Vergleich 1100 × 680. Eine vom Nutzer gewählte Größe wird nicht gespeichert.

---

## Teil B – Bewertung deiner Vorschläge

### I a) Ein Mechanismus für alle Aufrufwege – sinnvoll, Kern der Überarbeitung

Der Vorschlag ist eindeutig und richtig. Er beseitigt die Ursachen aus A2 und A3 auf einmal. Die Bildbearbeitung zeigt schon, dass es funktioniert. Umsetzung siehe C8.

Eine Einschränkung gilt für „Abbrechen ist immer vorausgewählt“: In Dialogen mit Eingabe (Umbenennen, neues Tagesverzeichnis) würde ⏎ dann abbrechen statt bestätigen. Empfehlung: „Abbrechen“ nur bei Bestätigungen vorauswählen, deren Wirkung sich nicht rückgängig machen lässt. In Eingabedialogen bleibt die Aktion vorausgewählt.

**Sofort löschen ohne Rückfrage:** Das Ziel (Tempo) ist berechtigt. Der Finder löst es anders: ⌘⌫ legt ohne Rückfrage in den Papierkorb, ⌘Z holt die Datei zurück. Nur „Sofort löschen“ (⌥⌘⌫, endgültig) fragt nach. Für FotoSort empfehle ich genau das:

- ⌘⌫, Kontextmenü und Menü legen ohne Dialog in den Papierkorb. ⌘Z legt zurück. Die Statuszeile meldet „3 Dateien im Papierkorb – ⌘Z macht es rückgängig“.
- **Kein** endgültiges Löschen ohne Rückfrage. Seit 1.3.7 importiert FotoSort gelöschte Inhalte absichtlich nicht wieder. Eine endgültig gelöschte Arbeitsdatei käme nur noch per Finder-Kopie aus dem Archiv zurück. Falls du ⌥⌘⌫ trotzdem willst, dann mit Rückfrage wie im Finder.

### I b) Balken-Cursor – sinnvoll, braucht klare Begriffe

Verstanden habe ich drei Bedeutungen, du hast keine vergessen. Hinzu kommt eine vierte, die heute schon wirkt:

1. **Arbeitsposition**: wo du beim Durchblättern stehst (dein Balken-Cursor).
2. **Auswahl**: die Zeilen, auf die ein Befehl im Dateibaum wirkt.
3. **Vorschau**: die Datei, die im Bildbereich gezeigt wird.
4. **Fokus**: Dateibaum oder Bildbereich. Er entscheidet, ob ein Befehl auf die Auswahl oder auf das angezeigte Bild wirkt.

Deine Faktoren (Baumaufbau, Position, Sichtbarkeitsfilter) lassen sich mit **einer** Regel abdecken, siehe C4. Sie arbeitet auf der Liste der sichtbaren Dateien in Baumreihenfolge, also genau dem, was ↓ durchläuft. Damit sind mehrere Jahre, Zeiträume, Sonderverzeichnisse, verriegelte Ordner und Filter automatisch berücksichtigt.

**Dateien und Ordner nicht mischen:** Ich stimme zu. Im Finder ist eine gemischte Auswahl erlaubt. In FotoSort tragen Ordner aber eine Bedeutung (Aufnahmetag, Zeitraum, Sonderverzeichnis). Datei- und Ordneroperationen sind fachlich verschieden: Eine Datei kann zum Beispiel nicht direkt in einen Zeitraum, ein Tag nicht in ein Sonderverzeichnis. Vorschlag siehe C2.

### I c1) Mehrfachauswahl wie im Finder – eindeutig, umsetzen

⇧+Klick und ⇧+↑↓ für zusammenhängende Bereiche, ⌘+Klick für einzelne Zeilen. Ergänzung: Ein ⇧-Bereich über eine Tagesgrenze wählt nur die Dateien, nicht die Ordnerzeilen dazwischen.

### I c2) Arbeitsposition in der Mehrfachauswahl erkennbar – sinnvoll

Der Finder kennt das nicht, Fotoverwaltungen wie Lightroom schon (ein „aktives“ Foto innerhalb der Auswahl). Vorschlag: eine eigene, immer sichtbare Marke für die Arbeitsposition, getrennt von der blauen Auswahl. Siehe C3.

### I c3) Vorschau zeigt die hinzugefügte Datei, Arbeitsposition bleibt – eindeutig und sinnvoll

So verstanden:

- ⇧/⌘ fügt hinzu: Die Vorschau zeigt die neue Datei, die Arbeitsposition bleibt.
- Esc: Die Auswahl schrumpft auf die Arbeitsposition, die Vorschau springt dorthin zurück.
- Klick ohne Taste: Die Arbeitsposition wandert dorthin.

Daraus folgt eine Verbesserung gegenüber 1.3.7. Heute gilt nach einer Aktion „nächste Datei unter der **letzten markierten** Zeile“. Wer bei Datei 10 steht und mit ⌘ die Dateien 12 und 15 aussortiert, landet bei 16 und überspringt 11, 13 und 14, die er noch nicht gesehen hat. Bezieht sich die Regel auf die Arbeitsposition, bleibt er bei 10.

### II) Bearbeitungsfenster bildschirmfüllend – sinnvoll, einfach

Empfehlung: Die Fenster öffnen in voller Größe des Bildschirms, auf dem der Viewer steht, aber **nicht** als macOS-Vollbild in einem eigenen Space. Modale Fenster und eigene Spaces vertragen sich schlecht. Verkleinert der Nutzer ein Fenster, merkt sich FotoSort die Größe je Fenstertyp. Gilt für alle Bearbeitungs-, Video- und Vergleichsfenster. Die Tests zur Fenstergröße des Videoschnitts müssen dafür angepasst werden.

### III) Verschieben nur mit ⌥ – teilweise

Für ⌥ spricht: Überall dort, wo ein Klick ins Bild etwas tut (Punkte setzen, malen), muss Verschieben eine Taste brauchen. Dort ist es schon ⌥.

Im Bildbereich des Viewers und bei Licht/Farbe, Filter und Schärfen hat ein Ziehen ohne Taste keine andere Bedeutung. Es dort zu verbieten, kostet einen Handgriff und bringt nichts.

Empfehlung:

- ⌥+Ziehen und ⌥+Pfeiltasten verschieben **überall**.
- Ziehen ohne Taste verschiebt zusätzlich dort, wo ein Klick keine andere Wirkung hat.
- Scrollen mit zwei Fingern verschiebt überall.
- ⇧+Pfeiltasten verschieben nicht mehr. Sie bleiben der Auswahl im Dateibaum vorbehalten (c1).
- Das Kontextmenü öffnet sich nur noch mit Rechtsklick oder ⌃+Klick.

### IV) Zoomen nur mit ⌥ – teilweise

Für die Maus passt ⌥: ⌥+Scrollen zoomt überall (ersetzt ⌘+Scrollen im Viewer), Zusammenziehen auf dem Trackpad ebenfalls, ein Doppelklick wechselt zwischen „Einpassen“ und 100 %.

Für die Tasten empfehle ich **⌘+ / ⌘− / ⌘0** statt ⌥. Das ist der Mac-Standard (Vorschau, Safari, Fotos), ⌥+ erzeugt auf deutschen Tastaturen „±“. Außerdem stört ⌘ nicht, wenn in einem Bearbeitungsfenster ein Zahlenfeld aktiv ist. Im Viewer bleiben + − 0 ohne Taste zusätzlich erhalten. Der Zoomregler in den Bearbeitungsfenstern bleibt und läuft synchron.

---

## Teil C – Vorschlag Bedienkonzept

### C1. Begriffe

- **Sichtbare Dateien L**: alle Dateizeilen in Baumreihenfolge unter dem aktuellen Filter, ohne verriegelte Ordner. Das ist die Folge, die ↓ durchläuft.
- **Arbeitsposition A**: eine Zeile, normalerweise eine Datei.
- **Auswahl S**: die blauen Zeilen.
- **Vorschau V**: die angezeigte Datei.
- **Fokus**: Dateibaum oder Bildbereich, sichtbar am bestehenden Rahmen des aktiven Arbeitsbereichs.

### C2. Auswahlregeln

| Eingabe | Auswahl | Arbeitsposition | Vorschau |
|---|---|---|---|
| Klick, ↑, ↓ | nur diese Zeile | wandert mit | zeigt A |
| ⇧+Klick, ⇧+↑↓ | Bereich von A bis hier, nur Zeilen derselben Art | bleibt | zeigt die zuletzt hinzugekommene Datei |
| ⌘+Klick | Zeile hinzu oder weg, nur dieselbe Art | bleibt | zeigt die zuletzt hinzugekommene, sonst A |
| Rechtsklick außerhalb der Auswahl | nur diese Zeile | bleibt | zeigt die Zeile |
| Esc | nur A | bleibt | zeigt A |
| ⌘A | alle sichtbaren Dateien | bleibt | bleibt |

„Dieselbe Art“ heißt: nur Dateien, oder nur Tagesverzeichnisse. Zeiträume, Sonderverzeichnisse und Jahre sind nur einzeln wählbar. Ein Klick auf eine Zeile der anderen Art mit ⌘ wird ignoriert, die Statuszeile nennt den Grund.

### C3. Darstellung

- Auswahl: blau wie bisher.
- Arbeitsposition: zusätzlich eine eigene Marke, etwa ein ▸ am linken Rand oder ein weißer Balken links. Die Marke ist auch sichtbar, wenn die Zeile nicht ausgewählt ist.
- Die Vorschau braucht keine eigene Marke. Ihr Dateiname steht in Titel und Statuszeile.

### C4. Arbeitsposition nach einer Operation (eine Regel für alle Aufrufwege)

Befehle fallen in zwei Klassen:

- **Erledigend**: Aussortieren, Zurücklegen, Papierkorb, in ein Sonderverzeichnis legen, in den Tag zurücklegen, Verschieben (auch Ausschneiden + Einsetzen und Ziehen).
- **Bleibend**: Kopieren, Duplizieren, Lesezeichen, als gesichtet markieren, Umbenennen, Drehen und alle Bildbearbeitungen.

Regel, B ist die Menge der betroffenen Dateien:

1. Ist A nicht betroffen (oder der Befehl bleibend) und steht A noch in L, **bleibt A**.
2. Sonst wird A die nächste Datei **unter der alten Stelle von A** in L, die nicht in B liegt. Beim Aussortieren zählt zusätzlich nur eine nicht aussortierte Datei, wie in 1.3.7. Die Suche geht über Ordner-, Zeitraum- und Jahresgrenzen hinweg.
3. Gibt es darunter keine, die nächstgelegene darüber.
4. Gibt es keine mehr, wird der Ordner von A markiert. Ist er leer geworden und entfernt, das übergeordnete Verzeichnis. Der Filter bleibt.

Danach gilt: Auswahl = A, Vorschau = A. Ausnahme Ordneroperationen: Die verschobenen Ordner bleiben markiert, A und die Vorschau bleiben auf ihrer Datei, auch wenn deren Pfad sich ändert.

Für einen zusammenhängenden Block, der bei A beginnt, liefert die Regel dasselbe wie 1.3.7. Bei verstreuter Auswahl überspringt sie keine ungesehenen Dateien mehr.

**Hinweis:** Die Regel gilt auch für das Ziehen mit der Maus. Das ändert die Entscheidung aus 1.3.7, das Ziehen unverändert zu lassen. Heute folgt der Cursor der verschobenen Datei.

### C5. Löschen

- ⌘⌫, Kontextmenü und Menü: sofort in den Papierkorb, ohne Dialog, eine Meldung in der Statuszeile.
- ⌘Z legt aus dem Papierkorb zurück. Vorher wird geprüft, dass die Datei dort noch liegt und der alte Platz frei ist, sonst eine klare Meldung.
- Sichtungsstatus, Herkunft und die Projektsicherung reisen mit.
- Kein endgültiges Löschen ohne Rückfrage.

### C6. Dialoge

- Es gibt einen Dialog je Befehl. Jeder Aufrufweg zeigt dadurch denselben.
- Titel als Frage mit dem Gegenstand: „„IMG_1234.jpg“ in den Papierkorb legen?“ oder „12 Dateien in den Papierkorb legen?“
- Text: was passiert und wie man es rückgängig macht. Bei mehreren Dateien bis zu fünf Namen und „und 7 weitere“. Pfade relativ zum Fotojahr, nie absolut. Immer in der gewählten Sprache.
- Knöpfe: Die vorausgewählte Taste steht rechts und ist blau. Bei nicht umkehrbaren Aktionen ist das „Abbrechen“. Der Aktionsknopf trägt das Verb aus dem Menü, nie „OK“. Tab und Pfeiltasten wechseln, Esc bricht ab (vorhanden).
- Weniger Dialoge: Was mit ⌘Z umkehrbar ist, fragt nicht. Rückfragen nur bei nicht umkehrbaren Aktionen (Arbeitsdatei ersetzen, Sonderverzeichnis mit Inhalt löschen), bei Namenskonflikten und bei gemischtem Sichtungsstatus.
- Ist ein Befehl nicht möglich, meldet die Statuszeile den Grund. Kein stilles Nichtstun mehr.

### C7. Zoomen und Verschieben (alle Bildfenster)

| Aktion | Maus / Trackpad | Tastatur |
|---|---|---|
| Verschieben | ⌥+Ziehen überall. Ohne Taste nur, wo ein Klick nichts anderes tut. Zwei-Finger-Scrollen überall. | ⌥+Pfeiltasten |
| Zoomen | ⌥+Scrollen, Zusammenziehen auf dem Trackpad | ⌘+ ⌘− ⌘0, im Viewer zusätzlich + − 0 |
| Einpassen / 100 % | Doppelklick | ⌘0 |
| Kontextmenü | Rechtsklick, ⌃+Klick | – |

### C8. Ein Befehlsweg im Code

1. **Befehl**: eine Aufzählung aller Datei-, Ordner- und Sichtungsbefehle (aussortieren, Papierkorb, ausschneiden, kopieren, einsetzen, duplizieren, umbenennen, verschieben nach, in Sonderverzeichnis, in Tag zurück, neuer Tag, Zeitraum aus Auswahl …). Bildbearbeitungen bleiben bei `perform`.
2. **Ziel**: eine einzige Funktion ermittelt aus Fokus, Auswahl, angeklickter Zeile und Arbeitsposition das Ziel. Sie erweitert das `OperationTarget` aus 1.3.7.
3. **Verfügbarkeit**: `canRun(Befehl, Ziel)` liefert „möglich“ oder einen Grund. Das Kontextmenü zeigt nur mögliche Befehle. Das Hauptmenü graut aus und nennt das Kürzel. Die Taste meldet den Grund.
4. **Ausführen**: `run(Befehl, Ziel)` – Rückfrage nach C6, Ausführung, Undo-Eintrag, Arbeitsposition nach C4, Aktualisierung.
5. **Aufrufwege**: Taste, Kontextmenü, Hauptmenü, Werkzeugleiste und Ablegen nach dem Ziehen erzeugen nur noch (Befehl, Ziel) und rufen `run` auf.

Nutzen für die Tests: Die Cursor- und Dialogtests laufen einmal auf Befehlsebene. Je Aufrufweg reicht ein Test, dass er denselben (Befehl, Ziel) liefert. Die Testmatrix schrumpft deutlich.

Das ist zugleich das in der Übergabe vorgesehene Herauslösen der Dateioperationen aus `viewer.swift`. Die 38 Szenariotests aus 1.3.7 sind die Voraussetzung dafür und vorhanden.

---

## Teil D – Umsetzung

### D1. Stufen

*Stand 18.12.2026, nach Volkers Entscheidungen. Ersetzt die erste Fassung.*

**1.3.9 – Dateibaum: Korrekturen und Umbenennen**

1. Die offenen Punkte aus `FotoSort-1.3.8-Pruefbericht-21fd1d2.md`, vor allem das Ordner-Undo nach R, X und Y.
2. Papierkorb nach C5 und den Entscheidungen: ein Weg für alle Aufrufe, ohne Rückfrage, mit ⌘Z. Ordner mit Inhalt fragt mit Anzahl. ⌥⌘⌫ „Sofort löschen …“ immer mit Rückfrage. Cursor nach der Regel aus 1.3.7, behebt den Fehler aus A3 Nr. 3.
3. Umbenennen vollständig nach C9: alle Wege gleich und funktionsfähig.
4. Bearbeitungsfenster öffnen bildschirmfüllend und merken sich ihre Größe je Fenstertyp.

**1.3.10 – HDR-Video nach C10**

Unabhängig vom Dateibaum. Kann parallel auf einem eigenen Branch entstehen.

**1.4.0 – Befehlsweg, Auswahl und Arbeitsposition, mehrere Builds**

1. Rote Tests für C2 und C4 auf Befehlsebene: Filter (5), Lage von A (erste, mittlere, letzte Datei im Tag, letzte im Jahr, einzige, im Sonderverzeichnis, im Zeitraum, in `aussortiert`), Auswahlform (einzeln, Block abwärts, Block aufwärts, verstreut mit und ohne A, über eine Tagesgrenze), Befehl.
2. Befehlsschicht nach C8, zuerst für Papierkorb, Aussortieren und Sonderverzeichnis, dann Verschieben, Kopieren und Einsetzen, zuletzt Ordner. Das Umbenennen aus 1.3.9 wird ohne Verhaltensänderung eingehängt.
3. Auswahlregeln C2 und Marke C3.
4. Dialoge nach C6, Menütexte und Kürzel vereinheitlichen, „Aussortieren“ ins Kontextmenü.

**1.4.x – Zoomen und Verschieben nach C7**

### D2. Was sich für Nutzer ändert (fürs CHANGELOG)

- ⌘⌫ fragt nicht mehr, ⌘Z legt zurück.
- Nach Verschieben und Ziehen bleibt man an seiner Stelle, statt der Datei zu folgen.
- ⇧+Pfeiltasten im Bild verschieben nicht mehr, dafür ⌥+Pfeiltasten.
- ⌘+Scrollen zoomt nicht mehr, dafür ⌥+Scrollen.
- Ein Linksklick ins Bild öffnet kein Menü mehr.

---

## Entscheidungen von Volker (18.12.2026)

1. **Löschen:** angenommen. ⌘⌫ legt ohne Rückfrage in den Papierkorb, ⌘Z legt zurück. Endgültiges Löschen nur mit Rückfrage über ⌥⌘⌫ bzw. „Sofort löschen …“ (im Kontext- und Bearbeiten-Menü bei gehaltener ⌥-Taste). Ein Ordner mit Inhalt kommt nur nach einer Rückfrage mit Anzahl der Dateien in den Papierkorb, leere Ordner ohne.
2. **Stelle nach Verschieben und Ziehen (C4):** angenommen. Alle Aufrufwege einschließlich Ziehen bleiben an der Stelle. Damit gilt C4 ohne Ausnahme.
3. **Mehrfachauswahl von Ordnern:** angenommen. Nur Tagesverzeichnisse, auch aus Zeiträumen und gemischt mit Tagen auf Jahresebene. Zeiträume, Sonderverzeichnisse und Jahre nur einzeln.
4. **Zoom-Tasten:** angenommen. ⌘+ / ⌘− / ⌘0, im Viewer zusätzlich + − 0.

## Klarstellungen nach Prüfung auf Widersprüche (18.12.2026)

1. **C6 und Ordner:** Die Regel „was mit ⌘Z umkehrbar ist, fragt nicht“ hat genau eine Ausnahme: ein Ordner mit Inhalt in den Papierkorb.
2. **Arbeitsposition auf einem Ordner:** Ein Klick auf eine Ordnerzeile macht den Ordner zur Arbeitsposition. Die Vorschau zeigt dessen erste sichtbare Datei, ↓ geht zur nächsten Zeile. Bei C4 gilt dann die alte Stelle der Ordnerzeile als Ausgangspunkt.
3. **Bildfokus während einer Mehrfachauswahl:** Ein Befehl wirkt auf die angezeigte Datei, nicht auf die Auswahl (Regel seit 1.3.6). Danach gilt C4: Die Arbeitsposition bleibt, wenn sie nicht betroffen ist.
4. **Esc:** Bei laufender Umbenennung bricht Esc nur die Umbenennung ab. Erst ein weiteres Esc reduziert die Auswahl auf die Arbeitsposition.
5. **⇧+Pfeiltasten bei Bildfokus:** keine Wirkung. Verschieben im Bild nur mit ⌥+Pfeiltasten.
6. **↑/↓ bei Mehrfachauswahl:** Sie gehen von der Arbeitsposition aus, nicht vom Rand der Auswahl wie im Finder. Grund: Die Arbeitsposition ist die Stelle, an der man blättert.
7. **Destruktive Knöpfe:** zusätzlich rot darstellen (`hasDestructiveAction`, macOS-Standard). Nie die vorausgewählte Taste.
8. **Menütexte:** „…“ nur, wenn danach ein Dialog folgt. Umbenennen im Dateibaum heißt deshalb „Umbenennen“ ohne „…“.
9. **Tastenabstand:** ⌥⌫ (in den Tag zurücklegen) und ⌥⌘⌫ (sofort löschen) liegen nah beieinander. Die Rückfrage bei ⌥⌘⌫ fängt Vertipper ab.

Bewusste Abweichungen vom Finder: Leertaste sortiert aus (Finder: Übersicht), Doppelklick benennt um (Finder: öffnen), Ordner tragen Bedeutung (keine gemischte Auswahl).

## C9. Umbenennen (ergänzt 18.12.2026)

**Befund 1.3.8 (Code gelesen):**

- **Dateien:** eigener modaler Dialog „Datei umbenennen“ (⏎, Doppelklick, Kontextmenü). Ein ungültiger Name meldet sich erst nach dem Schließen, die Eingabe ist dann weg. Die Fehlermeldung bei belegtem Namen ist nur deutsch und nennt eine Fehlernummer.
- **Tages-, Zeitraum- und Sonderordner:** Bearbeitung direkt in der Zeile wie im Finder. Beim Tagesordner bleibt das Datum fest.
- **Sonderverzeichnisse:** zusätzlich im Fenster „Sonderverzeichnisse verwalten“.
- **Menü „Bearbeiten → Umbenennen …“:** ist aktiv, tut aber nichts. `treeTransferCommand("rename")` landet in `finderShortcut`, dort gibt es keinen Zweig dafür. **Fehler.**
- Namensfelder in „Kopie erstellen“, „Neues Tagesverzeichnis“ und „Neuer Zeitraum“ prüfen jeweils eigene Regeln mit eigenen Meldungen.

**Vorschlag:**

1. Dateien und Ordner werden **in der Zeile** umbenannt, wie im Finder. Auslöser: ⏎, Doppelklick, Kontextmenü und Menü „Bearbeiten“, alle über denselben Befehl.
2. Bei Dateien ist nur der Name markiert und änderbar, die Endung steht grau daneben. Bei Tagesordnern bleibt das Datum grau und fest wie bisher.
3. Bei einem ungültigen oder belegten Namen bleibt das Feld offen, rot umrandet, mit einer Zeile darunter, die den Grund nennt. Esc bricht ab.
4. Ist der Dateibaum ausgeblendet, öffnet ihn „Umbenennen“ kurz, statt einen Dialog zu zeigen.
5. Eine gemeinsame Prüffunktion für alle Namen (Datei, Ordner, Kopie, neuer Tag, neuer Zeitraum) mit denselben Regeln und Meldungen, immer übersetzt.
6. „Sonderverzeichnisse verwalten“ behält das Umbenennen (Entscheidung 18.12.2026). Das Fenster ist der Ort für Namen und Tastenbelegung zusammen. Die Ausführung ist schon heute gemeinsam: Die Umbenennung in der Baumzeile ruft intern `updateThemeFolders` auf, dieselbe Funktion wie das Fenster. Neu: dieselbe Prüffunktion und je übernommener Änderung im Fenster ein ⌘Z-Schritt, wie in der Baumzeile.

**Weitere Befunde (Code gelesen):**

- Beim Umbenennen einer Datei wird die Projektsicherung des Sichtungsstatus nicht abgeglichen (`renameFile` ruft `syncReviewBackups` nicht auf). Unter dem neuen Namen fehlt der Eintrag. Gehen die Dateiattribute verloren, etwa beim Kopieren des Projekts, ist die Entscheidung weg.
- Ein Sonderverzeichnis in der Zeile umzubenennen erzeugt keinen ⌘Z-Eintrag. Tages- und Zeitraumordner haben einen.
- Tages- und Zeitraumordner: Die Projektsicherung erhält die neuen Pfade, die alten Einträge bleiben liegen. `manualDays` wird nicht mitgeführt (bekannt).
- Alle Wege nutzen `renamex_np` mit `RENAME_EXCL`. Auf einem Laufwerk ohne Unterscheidung von Groß- und Kleinschreibung wird eine reine Änderung der Schreibweise („img_1.jpg“ → „IMG_1.jpg“) vermutlich als belegter Name abgelehnt. Mit Test prüfen.

**Anforderung: alle Umbenennungen gleich und funktionsfähig.** Gilt für Dateien, Tages-, Zeitraum- und Sonderordner.

| Aufrufweg | Wirkung |
|---|---|
| ⏎ bei Dateibaumfokus | Bearbeitung in der Zeile |
| Doppelklick im Dateibaum | Bearbeitung in der Zeile |
| Kontextmenü „Umbenennen“ (Baum und Bild) | Bearbeitung in der Baumzeile |
| Menü „Bearbeiten → Umbenennen“ (Baum- und Bildfokus) | Bearbeitung in der Baumzeile, heute ohne Wirkung |
| „Sonderverzeichnisse verwalten“ | dieselbe Prüfung und dieselbe Ausführung |

Gemeinsam für alle:

1. Ein Editor für Dateien und Ordner, eine Erweiterung des bestehenden `FolderNameEditor`. Der Dialog „Datei umbenennen“ entfällt.
2. Eine Prüffunktion für alle Namen: Umbenennen, „Kopie erstellen“, neuer Tag, neuer Zeitraum, Sonderverzeichnisse. Gleiche Regeln, gleiche Meldungen, immer übersetzt, ohne Fehlernummern.
3. Eine Ausführung je Art mit: Sperre, Identitätsprüfung, exklusivem Umbenennen (Sonderfall reine Schreibweise), ⌘Z und ⇧⌘Z für **jede** Art, Abgleich der Projektsicherung (neue Pfade hinzu, alte entfernen), Ordnersperren, `manualDays`, `lastMedia`, Tastenbelegung der Sonderverzeichnisse.
4. Arbeitsposition und Vorschau bleiben auf der umbenannten Datei bzw. dem Ordner.

Tests, zuerst rot:

- Jeder Aufrufweg × jede Art öffnet denselben Editor. Das Menü „Bearbeiten“ ist heute rot.
- Ungültiger Name, belegter Name, reine Schreibweise, Unicode in zusammengesetzter und zerlegter Form, Esc.
- ⌘Z und ⇧⌘Z je Art, auch für Sonderverzeichnisse.
- Der Sichtungsstatus übersteht das Umbenennen auch ohne Dateiattribut. Die Ordnersperre bleibt.

**Einordnung:** vollständig in 1.3.9.

## C10. HDR-Video (ergänzt 18.12.2026)

**Befund 1.3.8 (Code gelesen):**

- Der Videoschnitt lehnt Videos mit HLG- oder PQ-Übertragung ab (`videoExportSession`). Das betrifft die meisten iPhone-Videos. Der Export nutzt `AVAssetExportPresetHighestQuality`, also 8 Bit ohne HDR.
- Die Vorschau im Viewer und im Videofenster läuft über AVFoundation, das HDR für die Anzeige selbst umsetzt.
- **Nicht geprüft, wahrscheinlich betroffen:** U (Umwandeln in MP4) nutzt FFmpeg mit `h264_videotoolbox` und `yuv420p`, ohne Tonwertumsetzung. V (Standbild) liest das Bild über FFmpeg als BMP. Bei HDR-Quellen kann das blasse, flaue Farben ergeben. Mit einer Kopie eines echten iPhone-Videos prüfen.

**Ziel:**

1. Der Videoschnitt nimmt HDR an: HLG, PQ und Dolby Vision mit HLG-Basis (iPhone).
2. **Nur kürzen** (kein Ausschnitt, keine Drehung): ohne Neukodierung. HDR und Dolby Vision bleiben vollständig erhalten. Nachweisen, dass Anfang und Ende bildgenau sitzen. Gelingt das nicht sicher, gilt Punkt 3.
3. **Ausschnitt oder Drehung**: Neukodierung als HEVC mit 10 Bit, Farbraum BT.2020 und der Übertragungsfunktion der Quelle (HLG oder PQ), gesetzt in der Videokomposition. Dolby-Vision-Zusatzdaten entfallen dabei, das Video bleibt HDR. Der Exportdialog sagt das in einem Satz.
4. Ausgabe als .mov, bei einer .mp4-Quelle als .mp4 mit HEVC. Ton unverändert übernehmen.
5. Prüfung vor dem Austausch: Dauer, Größe und Tonspuren wie bisher, dazu Übertragungsfunktion, Farbraum und Bittiefe.
6. Die Ergebnisvorschau im Videofenster nutzt dieselben Farbangaben, damit Vorschau und Datei übereinstimmen.
7. U und V bei HDR-Quellen bleiben unverändert. Volker hat es am 18.12.2026 an einem iPhone-Video geprüft: Die Farben sehen fast gleich aus, das reicht ihm.
8. SDR-Videos verhalten sich unverändert.

**Tests:**

- Ein synthetisches HDR-Testvideo (HEVC 10 Bit, HLG, mit Ton), erzeugt mit `AVAssetWriter`. Keine echten Medien in automatischen Tests.
- Je Fall (nur kürzen, Ausschnitt, gedreht): Farbangaben, Bittiefe, Dauer, Ton und Bildgröße der Ausgabe, dazu Pixelvergleich an Testfeldern.
- Die bestehenden SDR-Tests bleiben grün.

**Abnahme durch Volker:** ein kopiertes iPhone-HDR-Video kürzen, beschneiden und drehen, das Ergebnis in Fotos und QuickTime am Mac vergleichen. Am selben Video U und V prüfen.

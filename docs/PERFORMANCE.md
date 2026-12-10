# Leistungsziele
Historische Dekodierungsmessungen siehe unten; End-to-End-UI-Latenzen und reale Jahresbearbeitungszeit noch nicht belegt. Ziele: vorgeladenes Bild <50 ms; SSD-Cache <100 ms; kalte Standardvorschau <300 ms; hochwertige Vorschau <500 ms; Video-Vorschaubild <500 ms; Aussortieren und Wechsel <100 ms. Keine Garantie für jedes Format oder jeden Datenträger.

Messentwurf: monotone Zeit von Navigation bis sichtbarer korrekter Vorschau; beim Aussortieren zusätzlich Dauer bis bestätigter Dateioperation erfassen. Kalte, warme und vorgeladene Fälle getrennt; Median und 95. Perzentil, Stichprobengröße, Dateiformat, Auflösung, Mac, Laufwerk, Cachezustand und RAM dokumentieren. Schnelle Navigation darf keine veralteten Bilder anzeigen. Zielwerte zunächst als typische Latenzen prüfen; verbindliche Perzentilgrenzen nach Prototyp festlegen. Sicherheit nicht für Geschwindigkeit opfern.

## Mess- und Abnahmeverfahren
Die bisher genannten Latenzziele werden als p95-Ziele unter definierten Bedingungen geprüft (nicht als Mittelwerte). Pro Messreihe möglichst mindestens 100 Navigationen; bei kleinen Stichproben Anzahl und eingeschränkte Aussagekraft nennen. Median, p95, Maximum, Fehler und Spitzen-RAM erfassen. Formate und Cachezustände getrennt ausweisen; keine langsamen oder fehlgeschlagenen Fälle still ausschließen. Hardware, macOS, Datenträger/Dateisystem, Bildgrößen, Cachebudget und Parallelität dokumentieren.
- Prototyp misst Dekodierung/Thumbnail-Erzeugung separat; erst die App misst Eingabe bis sichtbarer korrekter Vorschau. Kalte App-Cache-Fälle von OS-Dateicache unterscheiden.
- Ziele: p95 vorgeladen <50 ms, SSD-Cache <100 ms, kalte Standardvorschau <300 ms, hochwertige Vorschau <500 ms, Video-Thumbnail <500 ms, Aussortieren und Wechsel <100 ms. Bei letzterem sichtbaren Wechsel und bestätigte Dateioperation separat messen; Erfolg erst nach Bestätigung anzeigen.
- Import: Baseline für Lesen/Kopieren und Verifikation auf tatsächlicher NAS-/Thunderbolt-Konfiguration messen; Dateien/s und MiB/s, Gesamtzeit, Datenmenge und Fehler dokumentieren. Keine willkürliche absolute Importdauer vor Messung festlegen.
- Cachebudget, Prefetch-Tiefe und RAM-Grenze nach Messung festlegen. Sicherheit und korrekte Vorschauidentität haben Vorrang. Abweichungen von Zielen begründen und vor Release entscheiden lassen.

## Wiederholungsmessung 0030
Einzelprozesse, 1600 px, OS-Dateicache nicht kontrolliert; keine UI-Latenzmessung. Kleine Formatstichproben sind nicht repräsentativ.

- .dng: 5/5; Median 261.1 ms; p95 395.2 ms; Max 395.2 ms
- .gif: 2/2; Median 20.4 ms; p95 26.5 ms; Max 26.5 ms
- .heic: 40/40; Median 110.3 ms; p95 157.5 ms; Max 381.4 ms
- .jpeg: 3/3; Median 5.0 ms; p95 63.2 ms; Max 63.2 ms
- .jpg: 45/45; Median 52.7 ms; p95 139.7 ms; Max 186.9 ms
- .m4v: 1/1; Median 119.4 ms; p95 119.4 ms; Max 119.4 ms
- .mov: 17/17; Median 96.8 ms; p95 157.9 ms; Max 157.9 ms
- .mp4: 12/12; Median 90.1 ms; p95 113.4 ms; Max 113.4 ms
- .mpg: 1/1; Median 434.0 ms; p95 434.0 ms; Max 434.0 ms
- .nef: 23/23; Median 145.5 ms; p95 194.2 ms; Max 195.9 ms
- .png: 15/15; Median 25.2 ms; p95 338.1 ms; Max 338.1 ms
- .psd: 1/1; Median 95.2 ms; p95 95.2 ms; Max 95.2 ms
- .webp: 3/3; Median 15.0 ms; p95 16.9 ms; Max 16.9 ms

Frühere Messung 0012: 168/168 dekodiert, geschätzter Cache 39,4 MiB, Peak-RSS 182,9 MiB. Beobachtete GIF-Anzeige von 92,5 s nicht ursächlich geklärt.

## Nutzenmessung im realen Jahresablauf
Aktive Sichtungs- und Aufbereitungszeit, Importdauer, Medienzahl, Konvertierungszeit und CEWE-Nacharbeit getrennt erfassen. Vorhandene Logs nutzen, keine privaten Medien oder Pfade versionieren. 100 Stunden bisherige Vorbereitung sind eine Nutzerschätzung; 2–3 Stunden mit FotoSort sind ein zu prüfendes Ziel. Dekodierzeit nicht mit UI-Latenz gleichsetzen.

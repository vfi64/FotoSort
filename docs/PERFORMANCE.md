# Leistungsziele
Noch keine Messungen. Ziele: vorgeladenes Bild <50 ms; SSD-Cache <100 ms; kalte Standardvorschau <300 ms; hochwertige Vorschau <500 ms; Video-Vorschaubild <500 ms; Aussortieren und Wechsel <100 ms. Keine Garantie für jedes Format oder jeden Datenträger.

Messentwurf: monotone Zeit von Navigation bis sichtbarer korrekter Vorschau; beim Aussortieren zusätzlich Dauer bis bestätigter Dateioperation erfassen. Kalte, warme und vorgeladene Fälle getrennt; Median und 95. Perzentil, Stichprobengröße, Dateiformat, Auflösung, Mac, Laufwerk, Cachezustand und RAM dokumentieren. Schnelle Navigation darf keine veralteten Bilder anzeigen. Zielwerte zunächst als typische Latenzen prüfen; verbindliche Perzentilgrenzen nach Prototyp festlegen. Sicherheit nicht für Geschwindigkeit opfern.

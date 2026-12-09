# Entscheidungen
Bestätigt: Swift, native macOS-App, FotoSort, eine rekursive Quelle, nur benötigte Tage, beliebiges Jahresziel, Originalarchiv nur lesend, keine endgültige Medienlöschung, Bildvergleich, alle fünf abschließenden Ergänzungen. Privates vfi64/FotoSort, lokales Repo /Users/hof/Dropbox/Privat/GitHub/FotoSort, next und ignoriertes Download/.

Entwürfe: SwiftUI/AppKit, native Medienframeworks, SQLite am Ziel, lokaler SSD-Cache, zusätzliche Tastenkürzel, versteckter Verwaltungsordner, Messmethodik. Vor Implementierung bzw. Prototyp konkretisieren. Offene Details: Mindest-macOS, konkrete Sony-Modelle/Formate, Zeitzonen bei fehlenden Angaben, sichere Gruppierung, Cachebudget, Verhalten bei unklaren Metadaten. Keine stillschweigende Annahme eines Aufnahmedatums.

## Qualitätsreview vor Prototyp (Auftrag 0004)
Bestätigt: gezielte Akzeptanzkriterien, konkrete Bedienabläufe, risikobasierte Tests und Messung statt Vermutung; keine zusätzlichen Verwaltungsdokumente oder Personas. Sicherheitsanforderungen bleiben verbindlich.
Experimentell zu klären: konkrete Sony-RAW-/Video-Unterstützung, Mindest-macOS anhand Zielgeräte und APIs, Metadaten-/Zeitzonenfälle, zuverlässige Live-Photo-/RAW-JPEG-Zuordnung, Cachebudget und Prefetch-Tiefe, Dateisystem- und Sperrsemantik. Prototyp liefert Evidenz; keine erfundenen Ergebnisse. Fehlende Zeitzone nicht automatisch als UTC interpretieren; genaue Fallback-Regel nach Untersuchung und Nutzerentscheidung. Schema-Versionierung und Sicherung vor Migration verbindlich, konkretes Schema noch offen.

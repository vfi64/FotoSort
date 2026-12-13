# Sicherheit

FotoSort arbeitet mit privaten Fotos, Videos und Metadaten. Originalarchive sollen unverändert bleiben; vor produktiver Nutzung unabhängige Sicherungen vorhalten. Destruktive Vorgänge im Zielarchiv nur nach den in der Spezifikation vorgesehenen Bestätigungen. Papierkorb bietet kein FotoSort-Undo.

Sicherheitsprobleme bitte privat dem Projektinhaber melden, mit Version, reproduzierbaren Schritten und anonymisierten Beispielen. Keine privaten Medien, Zugangsdaten oder personenbezogenen Metadaten in öffentlichen Issues oder Entwicklungslogs veröffentlichen.

Der aktuelle Build ist ad-hoc-signiert und nicht notarisiert. Keine globale Abschaltung von macOS-Sicherheitsfunktionen. Tests sind keine vollständige Sicherheitsgarantie. Unterstützte und geprüfte Versionen sowie offene Grenzen stehen im README, CHANGELOG und Testplan.

Die Objektretusche verwendet das gebündelte lokale Core-ML-Modell; FotoSort
sendet dafür keine Fotos an eine Cloud-API. Apples optionale präzise Objektauswahl
kann Modellassets nachladen. Bearbeitungsergebnisse werden als neue PNG-Kopien
gespeichert; prüfen Sie die Vorschau, besonders bei verdeckten Strukturen.

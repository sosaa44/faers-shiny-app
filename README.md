# FAERS Drug Explorer

R Shiny App zur Analyse von Medikamenten-Nebenwirkungen aus der FDA FAERS Datenbank.

**Modul:** PM2 ZHAW 2026  
**Gruppe:** thiruth1, omokaais

---

## Was ist FAERS?

Das *FDA Adverse Event Reporting System* ist ein amerikanisches Meldesystem für unerwünschte Arzneimittel-Ereignisse. Ärzte, Patienten und Pharmafirmen können Nebenwirkungen melden. Die Daten sind öffentlich zugänglich und werden quartalsweise veröffentlicht.

---

## Projektstruktur

```
FAERS-Adverse-Event-Reporting-Shiny-App/
├── code/
│   ├── 00_setup.R            # Pakete installieren
│   ├── 01_download.R         # Daten von FDA herunterladen und entpacken
│   ├── 02_load_merge.R       # Daten einlesen und als parquet speichern
│   ├── 03_drug_function.R    # Funktion für medikamentenspezifische Analyse
│   └── app/
│       ├── app.R             # App starten
│       ├── ui.R              # Benutzeroberfläche
│       └── server.R          # Server-Logik und Plots
├── raw/
│   ├── *.zip                 # Heruntergeladene ZIP-Dateien (nicht im Repo)
│   ├── extracted/            # Entpackte Quartals-Ordner (nicht im Repo)
│   └── processed/            # Parquet-Dateien (nicht im Repo)
└── README.md
```

> Die `raw/` Ordner sind in `.gitignore` — Daten werden nicht ins Repo eingecheckt.

---

## Voraussetzungen

R-Pakete installieren (einmalig):
```r
source("code/00_setup.R")
```

---

## Erste Verwendung

Die folgenden Schritte müssen einmalig ausgeführt werden:

**Schritt 1 — Daten herunterladen:**
```r
source("code/01_download.R")
download_faers()   # lädt ZIP-Dateien von der FDA-Webseite
extract_faers()    # entpackt und organisiert die Ordner
verify_structure() # prüft ob alle 7 Tabellen vorhanden sind
```

**Schritt 2 — Daten verarbeiten:**
```r
source("code/02_load_merge.R")
process_faers()    # liest ein, bereinigt, speichert als parquet
```

**Schritt 3 — App starten:**
```r
source("code/03_drug_function.R")
shiny::runApp("code/app")
```

---

## Datenstruktur

Die FAERS-Daten bestehen aus 7 Tabellen, verknüpft über `primaryid`:

| Tabelle | Inhalt |
|---------|--------|
| DEMO    | Demografische Daten (Alter, Geschlecht, Land) |
| DRUG    | Medikamente inkl. Rolle (PS/SS/C/I) |
| REAC    | Gemeldete Reaktionen / Nebenwirkungen |
| OUTC    | Outcome (Tod, Hospitalisierung, etc.) |
| THER    | Therapiedauer |
| INDI    | Indikation (wofür das Medikament gegeben wurde) |
| RPSR    | Report Source (wer hat gemeldet) |

**Rolle des Medikaments (ROLE_COD):**
- `PS` = primär verdächtig
- `SS` = sekundär verdächtig
- `C` = begleitend
- `I` = interagierend

---

## App-Funktionalität

Die App erlaubt:
- Auswahl eines Medikaments aus der gesamten FAERS-Datenbank
- Filter nach Altersbereich, Geschlecht und Rolle
- Automatische Berechnung aller Statistiken nach Filteränderung

**Angezeigte Statistiken:**
- Meldungen nach Quartal & Rolle
- Outcome-Verteilung
- Therapielänge (Histogramm)
- Häufigstes Co-Medikament pro Rolle
- Top-10-Reaktionen
- Top-10-Indikationen
- Altersverteilung bei Top-5-Reaktionen *(eigene Statistik 1)*
- Zeitlicher Trend der Meldungen *(eigene Statistik 2)*
- Anzahl fehlender Werte

---

## Technische Details

- **Sprache:** R
- **Framework:** Shiny
- **Datenverarbeitung:** data.table, nanoparquet
- **Visualisierung:** ggplot2
- **Datenmenge:** ~3.1 Mio. Fälle, 9 Quartale (2024Q1–2026Q1)
- **Speicherformat:** parquet (schnelles Laden beim App-Start)

---

## Datenquelle

FDA FAERS ASCII-Daten:  
https://fis.fda.gov/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html

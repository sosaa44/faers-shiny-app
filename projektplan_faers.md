# Projektplan: FAERS Adverse Event Reporting — Shiny App
**Modul:** PM2 ZHAW 2026  
**Gruppe:** Person A (du) + Person B (Partner)  
**Ziel:** Bestnote  
**Deadline intern:** 10. Mai 2026  
**Deadline offiziell:** 21. Mai 2026, 8:00 Uhr (Code-Abgabe Moodle)  
**Präsentation:** 21. Mai 2026 ab 9:00 Uhr, Raum TN O1.46

---

## Eigene Statistiken (Entscheidung)
1. **Altersverteilung pro Top-5-Reaktion** — Boxplot: Alter auf Y-Achse, Top-5-Reaktionen auf X-Achse. Zeigt ob bestimmte Nebenwirkungen eher bei älteren oder jüngeren Patienten auftreten.
2. **Zeitlicher Trend der Meldungen** — Linienchart: Anzahl Meldungen pro Quartal für das gewählte Medikament. Zeigt ob ein Medikament über die Zeit auffälliger wird.

---

## Arbeitsaufteilung — Prinzipien
- **Niemand wartet auf den anderen.** Jede Person kann ihre Aufgaben unabhängig starten.
- **Beide verstehen alles.** Am Ende jeder Phase kurzer gegenseitiger Review (async via Git/Chat), damit beide den Code der anderen Person kennen.
- **Fair geteilt.** Gleich viele und gleich schwere Aufgaben pro Person.
- **Parallel möglich** durch klar getrennte Dateien / Funktionen — kein Merge-Konflikt-Risiko.

---

## Phase 0: Setup
**Datum:** Sa 03. Mai  
**Beide zusammen (~1–2h, einmaliges kurzes Meeting oder Call)**

### Aufgaben (beide gemeinsam):
- [ ] GitHub Repository erstellen (z.B. `faers-shiny-app`, privat)
- [ ] Beide clonen das Repo lokal
- [ ] Folgende Ordnerstruktur anlegen:
```
faers-shiny-app/
├── code/
│   ├── 01_download.R
│   ├── 02_load_merge.R
│   ├── 03_drug_function.R
│   └── app/
│       ├── app.R
│       ├── ui.R
│       └── server.R
├── data/
│   ├── raw/          ← heruntergeladene ZIP-Dateien
│   ├── extracted/    ← entpackte .txt Dateien
│   └── processed/    ← feather/parquet Dateien
├── docs/
│   └── README.md
└── .gitignore
```
- [ ] `.gitignore` erstellen: `data/` Ordner ignorieren (Daten nicht ins Repo!)
- [ ] `README.md` schreiben: kurze Beschreibung, Ordnerstruktur, wer was gemacht hat
- [ ] Alle nötigen R-Pakete installieren (beide lokal):
```r
install.packages(c(
  "rvest", "stringr", "data.table", "feather",
  "nanoparquet", "shiny", "ggplot2", "dplyr",
  "shinydashboard", "DT", "plotly"
))
```
- [ ] Kurz gemeinsam die FAERS-Webseite anschauen und Datenstruktur besprechen
- [ ] Dokument `ASC_NTS.DOC` (auf Moodle) kurz anschauen — beide lesen die wichtigsten Abschnitte

---

## Phase 1: Daten herunterladen (Woche 1)
**Datum:** So 04. – Mo 05. Mai  
**Datei:** `code/01_download.R`

### Person A — Download-Script (Scraping + Download)
**Datei:** `code/01_download.R`, Teil 1

**Aufgabe:** R-Funktion schreiben, die alle ZIP-Links ab 2012 von der FDA-Webseite findet und herunterlädt.

**Schritte im Detail:**
1. Webseite laden mit `rvest`:
```r
library(rvest)
library(stringr)

url <- "https://fis.fda.gov/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html"
page <- read_html(url)
```
2. Alle `<a href=...>` Links extrahieren:
```r
links <- page |> html_elements("a") |> html_attr("href")
```
3. Nur die ASCII ZIP-Dateien filtern (nicht die XML-Variante):
```r
zip_links <- links[str_which(links, "faers_ascii.*\\.zip")]
```
4. Auf Jahre ab 2012 einschränken — Jahreszahl aus Dateiname extrahieren:
```r
years <- as.integer(str_extract(zip_links, "20[0-9]{2}"))
zip_links <- zip_links[years >= 2012]
```
5. Funktion `download_faers(dest_dir, years_from = 2012)` schreiben:
   - Erstellt `data/raw/` falls nicht vorhanden
   - Lädt jede ZIP-Datei herunter mit `download.file(url, destfile, mode = "wb")`
   - Überspringt bereits vorhandene Dateien (Check mit `file.exists()`)
   - Gibt Fortschritts-Meldungen aus (`message("Downloading: ", filename)`)

**Ergebnis:** Alle ZIP-Dateien liegen in `data/raw/`

---

### Person B — Entpacken und Organisieren
**Datei:** `code/01_download.R`, Teil 2

**Aufgabe:** Funktion schreiben, die alle ZIPs entpackt und in einheitliche Ordnerstruktur bringt.

**Schritte im Detail:**
1. Funktion `extract_faers(raw_dir, extract_dir)` schreiben:
   - Listet alle ZIP-Dateien auf: `list.files(raw_dir, pattern = "\\.zip$", full.names = TRUE)`
   - Für jede ZIP: `unzip(zipfile, exdir = extract_dir)`
2. Ordner umbenennen in einheitliches Format `faers_ascii_YYYYQN/`:
   - Jahreszahl und Quartal aus Ordnernamen extrahieren mit `str_extract()`
   - Neuer Name z.B.: `faers_ascii_2023Q1`
   - Umbenennen mit `file.rename(old_path, new_path)`
3. Sicherstellen dass jeder Ordner die gleiche interne Struktur hat wie der aktuellste Quartal:
   - Unterordner `ASCII/` mit den `.txt` Dateien
   - Falls abweichende Struktur: Dateien in `ASCII/` verschieben mit `file.copy()` + `file.remove()`
4. Funktion `verify_structure(extract_dir)` schreiben:
   - Prüft ob alle erwarteten Dateien vorhanden sind (DEMO, DRUG, REAC, OUTC, RPSR, THER, INDI)
   - Gibt eine Übersichtstabelle aus: Quartal | vorhandene Dateien | fehlende Dateien

**Ergebnis:** Alle Daten liegen sauber in `data/extracted/faers_ascii_YYYYQN/ASCII/`

---

### Review Phase 1 (beide, ~30 min async)
- Person A schaut Code von Person B an (und umgekehrt)
- Kurzes Feedback via Git-Kommentar oder Chat
- Gemeinsam einmal das komplette Script `01_download.R` von Anfang bis Ende durchlaufen lassen
- Commit: `git add . && git commit -m "Phase 1: Download und Extraktion fertig"`

---

## Phase 2: Daten einlesen und zusammenführen (Woche 2)
**Datum:** Di 06. – Mi 07. Mai  
**Dateien:** `code/02_load_merge.R`, `code/03_drug_function.R`

### Person A — Einlese-Funktion
**Datei:** `code/02_load_merge.R`, Teil 1

**Aufgabe:** Allgemeine Einlese-Funktion schreiben + alle 7 Entitäten zusammenführen.

**Schritte im Detail:**
1. Funktion `read_entity(entity, path, years)` schreiben:
   - `entity`: z.B. `"DRUG"`, `"DEMO"`, `"REAC"` etc.
   - `path`: Pfad zu `data/extracted/`
   - `years`: Vektor von Jahren, z.B. `2023:2024`
   - Findet alle passenden Ordner: `list.files(path, pattern = paste0("faers_ascii_(", paste(years, collapse="|"), ")Q[1-4]"))`
   - Liest für jeden Ordner die entsprechende `.txt` Datei mit `data.table::fread()`
   - Fügt Spalten `year` und `quarter` hinzu
   - Gibt eine Liste zurück: ein `data.table` pro Quartal

2. Besonderheit 2014Q3-Strukturänderung berücksichtigen:
   - Vor 2014Q3: andere Spaltennamen (siehe FAERS Dokumentation)
   - Spalten-Mapping Tabelle erstellen (alte Namen → neue Namen)
   - In der Einlese-Funktion: if/else je nach Quartal die richtigen Spaltennamen setzen

3. Funktion `merge_entity(entity_list)` schreiben:
   - Nimmt die Liste aus `read_entity()`
   - Führt alle `data.table`s zusammen mit `rbindlist(entity_list, fill = TRUE)`
   - `fill = TRUE` ist wichtig: fehlende Spalten werden mit `NA` aufgefüllt

4. Alle 7 Entitäten zusammenführen und als feather speichern:
```r
for (entity in c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")) {
  dt_list <- read_entity(entity, path = "data/extracted/", years = 2023:2024)
  dt_merged <- merge_entity(dt_list)
  feather::write_feather(dt_merged, paste0("data/processed/", entity, ".feather"))
}
```

**Ergebnis:** 7 `.feather` Dateien in `data/processed/`

---

### Person B — Drug-Funktion (Medikament-spezifische Zusammenführung)
**Datei:** `code/03_drug_function.R`

**Aufgabe:** Funktion schreiben, die für ein bestimmtes Medikament alle Tabellen vereinigt.

**Schritte im Detail:**
1. Funktion `get_drug_data(drugname, processed_dir)` schreiben:

**Schritt 1 — Drug Tabelle filtern:**
```r
DRUG <- feather::read_feather(file.path(processed_dir, "DRUG.feather"))
# Alle Zeilen mit dem gesuchten Medikament
drug_filtered <- DRUG[str_to_upper(drugname) == str_to_upper(drugname_col)]
# Alle primaryids dieser Meldungen (vollständige Sequenzen!)
relevant_ids <- unique(drug_filtered$primaryid)
# Alle Zeilen dieser primaryids aus der DRUG Tabelle
drug_full <- DRUG[primaryid %in% relevant_ids]
```

**Schritt 2 — Mit DEMO und OUTC joinen:**
```r
DEMO <- feather::read_feather(file.path(processed_dir, "DEMO.feather"))
OUTC <- feather::read_feather(file.path(processed_dir, "OUTC.feather"))

# Nur letzter Eintrag pro primaryid aus OUTC
OUTC_last <- OUTC[, .SD[.N], by = primaryid]

result <- drug_full |>
  merge(DEMO[primaryid %in% relevant_ids], by = "primaryid", all.x = TRUE) |>
  merge(OUTC_last[primaryid %in% relevant_ids], by = "primaryid", all.x = TRUE)
```

**Schritt 3 — THER und INDI dazu:**
```r
THER <- feather::read_feather(file.path(processed_dir, "THER.feather"))
INDI <- feather::read_feather(file.path(processed_dir, "INDI.feather"))

result <- result |>
  merge(THER[primaryid %in% relevant_ids], by = c("primaryid", "drug_seq"), all.x = TRUE) |>
  merge(INDI[primaryid %in% relevant_ids], by = c("primaryid", "drug_seq"), all.x = TRUE)
```

**Schritt 4 — Top 10 Reaktionen berechnen:**
```r
REAC <- feather::read_feather(file.path(processed_dir, "REAC.feather"))
top10_reac <- REAC[primaryid %in% relevant_ids][
  , .N, by = pt][order(-N)][1:10]
```

2. Funktion gibt eine Liste zurück: `list(data = result, top_reactions = top10_reac)`

**Ergebnis:** Funktion `get_drug_data()` ist fertig und getestet

---

### Review Phase 2 (beide, ~30 min async)
- Gegenseitiger Code-Review
- Gemeinsam `get_drug_data("aspirin")` testen — schaut das Ergebnis sinnvoll aus?
- Commit: `git commit -m "Phase 2: Einlese- und Drug-Funktion fertig"`

---

## Phase 3: Shiny App (Woche 3)
**Datum:** Do 08. – Fr 09. Mai  
**Dateien:** `code/app/ui.R`, `code/app/server.R`, `code/app/app.R`

### Person A — UI (Benutzeroberfläche)
**Datei:** `code/app/ui.R`

**Aufgabe:** Das komplette Layout und alle Input-Widgets der App.

**Schritte im Detail:**

1. App-Struktur mit `navbarPage` und mehreren Tabs:
```r
ui <- navbarPage("FAERS Drug Explorer",
  tabPanel("📊 Übersicht", ...),
  tabPanel("💊 Reaktionen & Indikationen", ...),
  tabPanel("📈 Trends", ...),
  tabPanel("ℹ️ Benutzeranleitung", ...)
)
```

2. **Sidebar mit Inputs** (Tab "Übersicht"):
```r
sidebarLayout(
  sidebarPanel(
    selectizeInput("drug", "Medikament auswählen:", choices = NULL, options = list(placeholder = "Tippen zum Suchen...")),
    sliderInput("age", "Altersbereich:", min = 0, max = 120, value = c(0, 120)),
    selectInput("sex", "Geschlecht:", choices = c("Alle", "M", "F", "UNK")),
    checkboxGroupInput("role_cod", "Rolle des Medikaments:", choices = c("PS", "SS", "C", "I"), selected = c("PS", "SS", "C", "I")),
    actionButton("go", "Analyse starten", class = "btn-primary")
  ),
  mainPanel(...)
)
```

3. **Output-Elemente definieren** (Platzhalter für Server):
   - `plotOutput("hist_therapy")` — Histogramm Therapielänge
   - `plotOutput("bar_outcome")` — Balkendiagramm Outcome
   - `plotOutput("bar_role")` — Meldungen nach Quartal & Rolle
   - `DT::dataTableOutput("tbl_comed")` — Co-Medikamente
   - `plotOutput("top_indications")` — Top Indikationen
   - `plotOutput("top_reactions")` — Top Reaktionen
   - `plotOutput("boxplot_age")` — Eigene Statistik 1: Altersverteilung
   - `plotOutput("line_trend")` — Eigene Statistik 2: Zeitlicher Trend
   - `textOutput("missing_info")` — Anzahl fehlende Werte

4. **Benutzeranleitung Tab** — kurzer HTML-Text:
   - Wie wähle ich ein Medikament?
   - Was bedeuten die Filter?
   - Was zeigen die Grafiken?

**Ergebnis:** Vollständiges UI ohne Server-Logik, App startet (zeigt leere Plots)

---

### Person B — Server (Logik & Berechnungen)
**Datei:** `code/app/server.R`

**Aufgabe:** Alle reaktiven Berechnungen und Plot-Erstellungen.

**Schritte im Detail:**

1. **Daten beim Start laden** (einmalig):
```r
server <- function(input, output, session) {
  # Einmalig beim App-Start
  DEMO <- feather::read_feather("data/processed/DEMO.feather")
  DRUG <- feather::read_feather("data/processed/DRUG.feather")
  REAC <- feather::read_feather("data/processed/REAC.feather")
  OUTC <- feather::read_feather("data/processed/OUTC.feather")
  THER <- feather::read_feather("data/processed/THER.feather")
  INDI <- feather::read_feather("data/processed/INDI.feather")

  # Medikamentenliste für Dropdown
  drug_choices <- sort(unique(DRUG$drugname))
  updateSelectizeInput(session, "drug", choices = drug_choices, server = TRUE)
```

2. **Reaktive Datentransformation** (nach Klick auf "Analyse starten"):
```r
drug_data <- eventReactive(input$go, {
  get_drug_data(input$drug, "data/processed/")
})

filtered_data <- reactive({
  df <- drug_data()$data
  # Filter Alter
  df <- df[age >= input$age[1] & age <= input$age[2]]
  # Filter Geschlecht
  if (input$sex != "Alle") df <- df[sex == input$sex]
  # Filter Rolle
  df <- df[role_cod %in% input$role_cod]
  df
})
```

3. **Alle Plots** erstellen:

**Plot 1 — Meldungen nach Quartal & Rolle:**
```r
output$bar_role <- renderPlot({
  filtered_data() |>
    count(quarter, year, role_cod) |>
    ggplot(aes(x = paste(year, quarter), y = n, fill = role_cod)) +
    geom_col() + labs(title = "Meldungen nach Quartal und Rolle") +
    theme_minimal() + theme(axis.text.x = element_text(angle = 45))
})
```

**Plot 2 — Histogramm Therapielänge:**
```r
output$hist_therapy <- renderPlot({
  ggplot(filtered_data(), aes(x = dur)) +
    geom_histogram(bins = 30, fill = "#2196F3") +
    labs(title = "Verteilung der Therapielänge (Tage)", x = "Tage", y = "Anzahl") +
    theme_minimal()
})
```

**Plot 3 — Top 10 Indikationen:**
```r
output$top_indications <- renderPlot({
  filtered_data() |>
    count(indi_pt) |> slice_max(n, n = 10) |>
    ggplot(aes(x = reorder(indi_pt, n), y = n)) +
    geom_col(fill = "#4CAF50") + coord_flip() +
    labs(title = "Top 10 Indikationen", x = "", y = "Anzahl") + theme_minimal()
})
```

**Plot 4 — Top 10 Reaktionen:** (analog zu Indikationen)

**Plot 5 — Outcome Balkendiagramm:**
```r
output$bar_outcome <- renderPlot({
  filtered_data() |>
    filter(!is.na(outc_cod)) |>
    count(outc_cod) |>
    ggplot(aes(x = reorder(outc_cod, n), y = n)) +
    geom_col(fill = "#FF5722") + coord_flip() +
    labs(title = "Outcome Verteilung", x = "", y = "Anzahl") + theme_minimal()
})
```

**Plot 6 (eigene Statistik 1) — Altersverteilung pro Top-5-Reaktion:**
```r
output$boxplot_age <- renderPlot({
  top5 <- filtered_data() |> count(pt) |> slice_max(n, n = 5) |> pull(pt)
  filtered_data() |>
    filter(pt %in% top5) |>
    ggplot(aes(x = pt, y = age, fill = pt)) +
    geom_boxplot() + coord_flip() +
    labs(title = "Altersverteilung bei Top-5-Reaktionen", x = "", y = "Alter") +
    theme_minimal() + theme(legend.position = "none")
})
```

**Plot 7 (eigene Statistik 2) — Zeitlicher Trend:**
```r
output$line_trend <- renderPlot({
  drug_data()$data |>
    count(year, quarter) |>
    mutate(period = paste(year, quarter)) |>
    ggplot(aes(x = period, y = n, group = 1)) +
    geom_line(color = "#9C27B0", size = 1) + geom_point() +
    labs(title = "Meldungen pro Quartal (zeitlicher Trend)", x = "Quartal", y = "Anzahl") +
    theme_minimal() + theme(axis.text.x = element_text(angle = 45))
})
```

**Co-Medikamente Tabelle:**
```r
output$tbl_comed <- DT::renderDataTable({
  filtered_data() |>
    filter(drugname != input$drug) |>
    count(role_cod, drugname) |>
    group_by(role_cod) |>
    slice_max(n, n = 1) |>
    rename("Rolle" = role_cod, "Häufigstes Co-Medikament" = drugname, "Anzahl" = n)
})
```

**Fehlende Werte anzeigen:**
```r
output$missing_info <- renderText({
  df <- filtered_data()
  paste("Fehlende Werte — Alter:", sum(is.na(df$age)),
        "| Geschlecht:", sum(is.na(df$sex)),
        "| Therapielänge:", sum(is.na(df$dur)))
})
```

**Ergebnis:** Vollständiger Server, alle Plots funktionieren

---

### `app.R` (beide zusammen, 5 min):
```r
source("ui.R")
source("server.R")
shinyApp(ui = ui, server = server)
```

---

### Review Phase 3 (beide, ~1h zusammen oder async)
- App vollständig durchklicken mit 2–3 echten Medikamenten
- Auf Fehler prüfen (fehlende Spalten, leere Datensätze etc.)
- UI auf Benutzerfreundlichkeit prüfen
- Commit: `git commit -m "Phase 3: Shiny App fertig"`

---

## Phase 4: Finalisierung
**Datum:** Sa 10. Mai

### Person A — Technischer Abschluss:
- [ ] Code aufräumen: Kommentare hinzufügen, unnötige Zeilen entfernen
- [ ] Sicherstellen dass App mit frischen Daten startet (kein gespeicherter State)
- [ ] `README.md` aktualisieren: Anleitung zum Starten der App
- [ ] Finaler Commit und Push

### Person B — Präsentationsvorbereitung:
- [ ] 2–3 Medikamente aussuchen für Demo (z.B. Aspirin, Ibuprofen, ein Krebsmedikament)
- [ ] Für jedes Medikament: was zeigt die App Interessantes?
- [ ] Stichpunkte zu den 2 eigenen Statistiken: Warum wurden sie gewählt, was sieht man?
- [ ] Stichpunkte zur Datenpipeline (für Dozenten-Fragen): Download → Merge → App

### Beide gemeinsam (Sa 10. Mai, ~1h):
- [ ] App einmal komplett zusammen durchklicken
- [ ] Sicherstellen dass beide JEDEN Teil des Codes erklären können
- [ ] Fertig! 🎉

---

## Pufferzeit: 11.–20. Mai
- Semesterprüfungen vorbereiten
- Falls doch noch Bugs auftauchen: Zeit vorhanden
- Letzter Check: 20. Mai abends — Code auf Moodle hochladen vorbereiten

---

## Abgabe: 21. Mai, 8:00 Uhr
- Kompletten R-Code (alle Dateien aus `code/`) auf Moodle hochladen
- Daten müssen NICHT abgegeben werden

---

## Checkliste Bestnote

### Technisch
- [ ] Download-Script läuft automatisch, keine manuellen Schritte
- [ ] Einlese-Funktion funktioniert mit neuen Quartalen ohne Code-Änderung
- [ ] 2014Q3-Strukturänderung korrekt behandelt
- [ ] Alle 7 Pflicht-Statistiken in der App vorhanden
- [ ] 2 eigene Statistiken implementiert und gut begründet
- [ ] Fehlende Werte werden angezeigt
- [ ] Benutzeranleitung in der App

### Präsentation
- [ ] Beide können ALLE Teile des Codes erklären
- [ ] Beide können die App einem technischen Laien erklären (Journalist, Auftraggeberin)
- [ ] 2 konkrete Beispiele vorbereitet (was sieht man bei Medikament X?)
- [ ] Eigene Statistiken gut begründet und interpretiert

---

## Nützliche R-Ressourcen
- FAERS Webseite: https://fis.fda.gov/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html
- Strukturänderung 2014Q3: https://fis.fda.gov/content/Exports/SummaryofChanges2014Q3QDE.pdf
- Shiny Widgets: https://shiny.posit.co/r/gallery/widgets/widget-gallery/
- data.table Cheatsheet: https://rdatatable.gitlab.io/data.table/

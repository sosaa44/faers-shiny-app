# Dieses Script laedt die entpackten FAERS-Dateien, bereinigt sie und
# speichert alles als Parquet-Dateien fuer die spaeteren Auswertungen.

library(data.table)
library(stringr)
library(here)
library(nanoparquet)

# Pfade zu den entpackten und den verarbeiteten Daten
EXT_DIR  <- here("raw", "extracted")
PROC_DIR <- here("raw", "processed")

# Das sind die 7 Dateitypen die wir aus jedem Quartal brauchen
TABLE_TYPES <- c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")


# Eine bestimmte Tabellenart (z.B. DEMO oder DRUG) aus allen Quartalen laden
# und zu einer grossen Tabelle zusammenfuegen

load_table <- function(type, extract_dir = EXT_DIR) {

  quarter_dirs <- list.files(extract_dir,
                             pattern    = "^faers_ascii_[0-9]{4}Q[1-4]$",
                             full.names = TRUE)

  if (length(quarter_dirs) == 0)
    stop("Keine Quartal-Ordner gefunden in: ", extract_dir)

  # Jeden Quartal-Ordner durchgehen und die passende Datei einlesen
  tables <- lapply(quarter_dirs, function(qdir) {
    ascii_dir <- file.path(qdir, "ASCII")
    files     <- list.files(ascii_dir,
                            pattern    = paste0("^", type, ".*\\.txt$"),
                            full.names = TRUE,
                            ignore.case = TRUE)

    if (length(files) == 0) {
      message("Kein ", type, "-File in: ", basename(qdir))
      return(NULL)
    }

    tryCatch({
      dt <- fread(files[1], sep = "$", quote = "", fill = TRUE,
                  colClasses = "character", encoding = "Latin-1")
      # Spaltennamen immer in Kleinbuchstaben damit spaetere Schritte einheitlich laufen
      setnames(dt, tolower(names(dt)))
      dt[, quarter := basename(qdir)]
      dt
    }, error = function(e) {
      message("Fehler beim Lesen von ", basename(files[1]), ": ", conditionMessage(e))
      NULL
    })
  })

  # Alle Quartale zusammenfuegen, fehlende Spalten mit NA auffuellen
  rbindlist(Filter(Negate(is.null), tables), fill = TRUE)
}


# Doppelte Eintraege aus der DEMO-Tabelle entfernen
# FAERS-Regel: wenn ein Fall mehrfach gemeldet wurde, immer die neueste Version behalten

deduplicate_demo <- function(demo) {
  demo[, caseversion := as.integer(caseversion)]
  demo <- demo[order(caseid, -caseversion)]
  demo[!duplicated(caseid)]
}


# Alle Tabellen laden, bereinigen und als Parquet speichern
# Parquet ist ein kompaktes Format das viel schneller zu lesen ist als CSV

process_faers <- function(extract_dir = EXT_DIR, proc_dir = PROC_DIR) {

  if (!dir.exists(proc_dir)) dir.create(proc_dir, recursive = TRUE)

  # Zuerst DEMO laden weil wir daraus die gueltigen Fall-IDs ziehen
  message("=== Lade DEMO ===")
  demo <- load_table("DEMO", extract_dir)

  if (nrow(demo) == 0) stop("DEMO-Tabelle ist leer - Extraktion pruefen.")

  demo      <- deduplicate_demo(demo)
  valid_ids <- demo$primaryid
  message(length(valid_ids), " eindeutige Faelle nach Deduplizierung")

  write_parquet(demo, file.path(proc_dir, "demo.parquet"))
  message("DEMO gespeichert: ", nrow(demo), " Zeilen")

  # Alle anderen Tabellen laden und auf die gueltigen IDs einschraenken
  for (type in setdiff(TABLE_TYPES, "DEMO")) {
    message("=== Lade ", type, " ===")
    dt <- load_table(type, extract_dir)

    if (nrow(dt) == 0) {
      message(type, ": keine Daten - uebersprungen")
      next
    }

    # Nur Eintraege behalten die zu einem gueltigen DEMO-Fall gehoeren
    dt <- dt[primaryid %in% valid_ids]
    write_parquet(dt, file.path(proc_dir, paste0(tolower(type), ".parquet")))
    message(type, " gespeichert: ", nrow(dt), " Zeilen")
  }

  message("\nFertig. Alle Dateien in: ", proc_dir)
}


# Ausfuehren
# Erst ausfuehren nachdem extract_faers() erfolgreich durchgelaufen ist:
# process_faers()

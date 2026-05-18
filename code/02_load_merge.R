library(data.table)
library(stringr)
library(here)
library(nanoparquet)

EXT_DIR  <- here("raw", "extracted")
PROC_DIR <- here("raw", "processed")

TABLE_TYPES <- c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")


# ---- Laden ----

load_table <- function(type, extract_dir = EXT_DIR) {

  quarter_dirs <- list.files(extract_dir,
                             pattern    = "^faers_ascii_[0-9]{4}Q[1-4]$",
                             full.names = TRUE)

  if (length(quarter_dirs) == 0)
    stop("Keine Quartal-Ordner gefunden in: ", extract_dir)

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
      # Spaltennamen konsistent in Kleinbuchstaben — wichtig fuer spaetere Schritte
      setnames(dt, tolower(names(dt)))
      dt[, quarter := basename(qdir)]
      dt
    }, error = function(e) {
      message("Fehler beim Lesen von ", basename(files[1]), ": ", conditionMessage(e))
      NULL
    })
  })

  rbindlist(Filter(Negate(is.null), tables), fill = TRUE)
}


# ---- Deduplizieren ----

deduplicate_demo <- function(demo) {
  # FAERS-Standard: hoechste caseversion pro caseid behalten
  demo[, caseversion := as.integer(caseversion)]
  demo <- demo[order(caseid, -caseversion)]
  demo[!duplicated(caseid)]
}


# ---- Verarbeiten und Speichern ----

process_faers <- function(extract_dir = EXT_DIR, proc_dir = PROC_DIR) {

  if (!dir.exists(proc_dir)) dir.create(proc_dir, recursive = TRUE)

  message("=== Lade DEMO ===")
  demo <- load_table("DEMO", extract_dir)

  if (nrow(demo) == 0) stop("DEMO-Tabelle ist leer — Extraktion pruefen.")

  demo      <- deduplicate_demo(demo)
  valid_ids <- demo$primaryid
  message(length(valid_ids), " eindeutige Faelle nach Deduplizierung")

  write_parquet(demo, file.path(proc_dir, "demo.parquet"))
  message("DEMO gespeichert: ", nrow(demo), " Zeilen")

  for (type in setdiff(TABLE_TYPES, "DEMO")) {
    message("=== Lade ", type, " ===")
    dt <- load_table(type, extract_dir)

    if (nrow(dt) == 0) {
      message(type, ": keine Daten — uebersprungen")
      next
    }

    dt <- dt[primaryid %in% valid_ids]
    write_parquet(dt, file.path(proc_dir, paste0(tolower(type), ".parquet")))
    message(type, " gespeichert: ", nrow(dt), " Zeilen")
  }

  message("\nFertig. Alle Dateien in: ", proc_dir)
}


# ---- Ausfuehren ----
# Manuell in der Console aufrufen, nachdem die ZIPs entpackt sind:
# process_faers()

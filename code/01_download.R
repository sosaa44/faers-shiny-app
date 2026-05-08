# =============================================================================
# 01_download.R — FAERS Daten herunterladen und entpacken
# Praktikum 3, PM2 ZHAW 2026
# =============================================================================

library(rvest)
library(stringr)

# =============================================================================
# TEIL 1 (Person A): Download-Funktion
# =============================================================================

#' Lädt alle FAERS ASCII ZIP-Dateien ab einem bestimmten Jahr herunter
#'
#' @param dest_dir  Zielordner für die ZIPs (z.B. "data/raw")
#' @param years_from Erstes Jahr, ab dem Daten geladen werden (Standard: 2012)
download_faers <- function(dest_dir = "data/raw", years_from = 2012) {
  
  # Zielordner erstellen falls nicht vorhanden
  if (!dir.exists(dest_dir)) {
    dir.create(dest_dir, recursive = TRUE)
    message("Ordner erstellt: ", dest_dir)
  }
  
  # FDA-Webseite laden
  url <- "https://fis.fda.gov/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html"
  message("Lade Webseite: ", url)
  page <- read_html(url)
  
  # Alle href-Attribute aus <a>-Tags extrahieren
  links <- page |> html_elements("a") |> html_attr("href")
  
  # Nur ASCII ZIP-Dateien (nicht XML-Variante)
  # Dateinamen haben Format: faers_ascii_2013q1.zip
  zip_links <- links[str_which(links, "faers_ascii.*\\.zip")]
  
  # Jahre aus Dateinamen extrahieren und auf years_from einschränken
  years <- as.integer(str_extract(zip_links, "20[0-9]{2}"))
  zip_links <- zip_links[!is.na(years) & years >= years_from]
  
  if (length(zip_links) == 0) {
    stop("Keine passenden ZIP-Links gefunden. Bitte Webseite und Filter prüfen.")
  }
  
  message(length(zip_links), " ZIP-Dateien gefunden (ab ", years_from, ")")
  
  # Alle ZIPs herunterladen
  for (link in zip_links) {
    
    # Dateiname aus URL extrahieren (letztes Segment nach dem letzten "/")
    filename <- basename(link)
    destfile <- file.path(dest_dir, filename)
    
    # Bereits vorhandene Dateien überspringen
    if (file.exists(destfile)) {
      message("Bereits vorhanden, überspringe: ", filename)
      next
    }
    
    message("Lade herunter: ", filename)
    
    tryCatch({
      download.file(
        url      = link,
        destfile = destfile,
        mode     = "wb",   # binary mode wichtig für ZIP-Dateien!
        quiet    = TRUE
      )
      message("  ✓ Fertig: ", filename)
    }, error = function(e) {
      message("  ✗ Fehler bei ", filename, ": ", conditionMessage(e))
    })
  }
  
  message("\nDownload abgeschlossen. Dateien in: ", dest_dir)
}


# =============================================================================
# TEIL 2 (Person B): Entpacken und Organisieren
# =============================================================================

#' Entpackt alle FAERS ZIP-Dateien und bringt sie in einheitliche Struktur
#'
#' @param raw_dir     Ordner mit den heruntergeladenen ZIPs (z.B. "data/raw")
#' @param extract_dir Zielordner für entpackte Daten (z.B. "data/extracted")
extract_faers <- function(raw_dir = "data/raw", extract_dir = "data/extracted") {
  
  # Zielordner erstellen falls nicht vorhanden
  if (!dir.exists(extract_dir)) {
    dir.create(extract_dir, recursive = TRUE)
    message("Ordner erstellt: ", extract_dir)
  }
  
  # Alle ZIP-Dateien im raw-Ordner auflisten
  zip_files <- list.files(raw_dir, pattern = "\\.zip$", full.names = TRUE)
  
  if (length(zip_files) == 0) {
    stop("Keine ZIP-Dateien in ", raw_dir, " gefunden.")
  }
  
  message(length(zip_files), " ZIP-Dateien gefunden zum Entpacken")
  
  for (zipfile in zip_files) {
    
    filename <- basename(zipfile)
    message("Entpacke: ", filename)
    
    # Jahr und Quartal aus Dateinamen extrahieren
    # Dateiname: faers_ascii_2013q1.zip → Jahr=2013, Quartal=Q1
    year    <- str_extract(filename, "20[0-9]{2}")
    quarter <- str_to_upper(str_extract(filename, "q[1-4]"))  # q1 → Q1
    
    if (is.na(year) || is.na(quarter)) {
      message("  Überspringe (kein Jahr/Quartal erkannt): ", filename)
      next
    }
    
    # Einheitlicher Zielordnername: faers_ascii_2013Q1
    target_name <- paste0("faers_ascii_", year, quarter)
    target_path <- file.path(extract_dir, target_name)
    
    # Bereits entpackte Ordner überspringen
    if (dir.exists(target_path)) {
      message("  Bereits entpackt, überspringe: ", target_name)
      next
    }
    
    # Temporär entpacken
    tmp_dir <- file.path(extract_dir, paste0("_tmp_", target_name))
    dir.create(tmp_dir, recursive = TRUE)
    
    tryCatch({
      unzip(zipfile, exdir = tmp_dir)
      
      # Entpackten Ordner in einheitlichen Namen umbenennen/verschieben
      # (manchmal ist der Ordner direkt im ZIP, manchmal nicht)
      extracted_contents <- list.files(tmp_dir, full.names = TRUE)
      
      if (length(extracted_contents) == 1 && file.info(extracted_contents[1])$isdir) {
        # Ein einzelner Ordner wurde entpackt → umbenennen
        file.rename(extracted_contents[1], target_path)
        unlink(tmp_dir, recursive = TRUE)
      } else {
        # Dateien direkt im ZIP → tmp_dir umbenennen
        file.rename(tmp_dir, target_path)
      }
      
      # Interne Struktur normalisieren (ASCII/-Unterordner sicherstellen)
      normalize_structure(target_path)
      
      message("  ✓ Entpackt nach: ", target_name)
      
    }, error = function(e) {
      message("  ✗ Fehler bei ", filename, ": ", conditionMessage(e))
      unlink(tmp_dir, recursive = TRUE)
    })
  }
  
  message("\nEntpacken abgeschlossen. Ordner in: ", extract_dir)
}


#' Stellt sicher, dass jeder Quartal-Ordner eine ASCII/-Unterstruktur hat.
#' Ältere Quartale haben manchmal eine andere interne Struktur.
#'
#' @param quarter_dir Pfad zum Quartal-Ordner, z.B. "data/extracted/faers_ascii_2013Q1"
normalize_structure <- function(quarter_dir) {
  
  ascii_dir <- file.path(quarter_dir, "ASCII")
  
  if (!dir.exists(ascii_dir)) {
    # Kein ASCII/-Unterordner → alle .txt Dateien in ASCII/ verschieben
    dir.create(ascii_dir)
    txt_files <- list.files(quarter_dir, pattern = "\\.(txt|TXT)$", full.names = TRUE)
    
    if (length(txt_files) > 0) {
      file.copy(txt_files, ascii_dir)
      file.remove(txt_files)
      message("    → Dateien in ASCII/ verschoben")
    }
  }
}


#' Prüft ob alle erwarteten Dateien in allen Quartal-Ordnern vorhanden sind
#'
#' @param extract_dir Ordner mit den entpackten Quartal-Ordnern
#' @return data.frame mit Übersicht: Quartal, vorhandene und fehlende Dateien
verify_structure <- function(extract_dir = "data/extracted") {
  
  # Erwartete Dateien pro Quartal (Großbuchstaben, wie FDA sie liefert)
  expected_entities <- c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")
  
  # Alle Quartal-Ordner finden
  quarter_dirs <- list.files(
    extract_dir,
    pattern    = "^faers_ascii_[0-9]{4}Q[1-4]$",
    full.names = TRUE
  )
  
  if (length(quarter_dirs) == 0) {
    message("Keine Quartal-Ordner gefunden in: ", extract_dir)
    return(invisible(NULL))
  }
  
  # Ergebnis-Tabelle aufbauen
  results <- lapply(quarter_dirs, function(qdir) {
    
    quarter_name <- basename(qdir)
    ascii_dir    <- file.path(qdir, "ASCII")
    
    if (!dir.exists(ascii_dir)) {
      return(data.frame(
        Quartal        = quarter_name,
        Vorhanden      = "",
        Fehlend        = paste(expected_entities, collapse = ", "),
        Vollstaendig   = FALSE,
        stringsAsFactors = FALSE
      ))
    }
    
    # Vorhandene Dateien (Basisname ohne Endung, in Großbuchstaben)
    files_present <- toupper(
      tools::file_path_sans_ext(
        list.files(ascii_dir, pattern = "\\.(txt|TXT)$")
      )
    )
    
    present <- intersect(expected_entities, files_present)
    missing <- setdiff(expected_entities, files_present)
    
    data.frame(
      Quartal      = quarter_name,
      Vorhanden    = paste(present, collapse = ", "),
      Fehlend      = ifelse(length(missing) == 0, "–", paste(missing, collapse = ", ")),
      Vollstaendig = length(missing) == 0,
      stringsAsFactors = FALSE
    )
  })
  
  result_df <- do.call(rbind, results)
  
  # Ausgabe
  cat("\n=== Strukturprüfung FAERS Daten ===\n")
  print(result_df, row.names = FALSE)
  cat("\nVollständige Quartale:", sum(result_df$Vollstaendig), "/", nrow(result_df), "\n")
  
  invisible(result_df)
}


# =============================================================================
# HAUPTPROGRAMM — Alles der Reihe nach ausführen
# =============================================================================

# Schritt 1: Alle ZIPs ab 2012 herunterladen
download_faers(dest_dir = "data/raw", years_from = 2012)

# Schritt 2: ZIPs entpacken und Struktur normalisieren
extract_faers(raw_dir = "data/raw", extract_dir = "data/extracted")

# Schritt 3: Prüfen ob alle Dateien vollständig sind
verify_structure(extract_dir = "data/extracted")

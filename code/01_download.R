# Zuerst laden wir die Pakete, die wir brauchen
library(rvest)
library(stringr)
library(here)

# Der Download darf bis zu 10 Minuten dauern, weil die Dateien gross sind
options(timeout = 600)

# Basis-URL der FDA und die Ordner wo alles gespeichert wird
BASE_URL <- "https://fis.fda.gov"
RAW_DIR  <- here("raw")
EXT_DIR  <- here("raw", "extracted")


# Schritt 1: ZIPs von der FDA-Webseite herunterladen
# Die Funktion liest die FDA-Seite aus, sucht alle ZIP-Links und laedt sie herunter.
# Mit years_from kann man festlegen ab welchem Jahr man Daten haben moechte.

download_faers <- function(dest_dir = RAW_DIR, years_from = 2024) {

  # Zielordner anlegen falls er noch nicht existiert
  if (!dir.exists(dest_dir)) dir.create(dest_dir, recursive = TRUE)

  # FDA-Seite aufrufen und alle Links rausziehen
  page  <- read_html(paste0(BASE_URL, "/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html"))
  links <- page |> html_elements("a") |> html_attr("href")
  links <- links[!is.na(links)]

  # Nur die Links behalten die auf FAERS-ZIPs zeigen
  zip_links <- links[str_detect(links, regex("faers_ascii.*\\.zip", ignore_case = TRUE))]
  zip_links <- ifelse(str_starts(zip_links, "http"), zip_links, paste0(BASE_URL, zip_links))

  # Links nach Jahreszahl filtern
  years     <- as.integer(str_extract(zip_links, "20[0-9]{2}"))
  zip_links <- zip_links[!is.na(years) & years >= years_from]

  message(length(zip_links), " ZIP-Dateien gefunden ab ", years_from)

  # Jede ZIP-Datei einzeln herunterladen, bereits vorhandene ueberspringen
  for (link in zip_links) {
    filename <- basename(link)
    destfile <- file.path(dest_dir, filename)

    if (file.exists(destfile)) {
      message("Bereits vorhanden: ", filename)
      next
    }

    message("Lade herunter: ", filename)
    tryCatch(
      download.file(link, destfile, mode = "wb", quiet = TRUE),
      error = function(e) message("Fehler bei: ", filename, " - ", conditionMessage(e))
    )
  }

  message("Fertig. Dateien in: ", dest_dir)
}


# Schritt 2: ZIPs entpacken
# Jede ZIP-Datei wird in einen eigenen Ordner entpackt (z.B. faers_ascii_2024Q1).
# Wir benutzen das System-unzip statt R's eingebautes, weil die FDA-ZIPs
# ein Kompressionsformat (Deflate64) verwenden das R nicht unterstuetzt.

extract_faers <- function(raw_dir = RAW_DIR, extract_dir = EXT_DIR) {

  # Zielordner anlegen falls er noch nicht existiert
  if (!dir.exists(extract_dir)) dir.create(extract_dir, recursive = TRUE)

  zip_files <- list.files(raw_dir, pattern = "\\.zip$", full.names = TRUE, ignore.case = TRUE)
  message(length(zip_files), " ZIP-Dateien zum Entpacken")

  for (zipfile in zip_files) {
    filename <- basename(zipfile)

    # Jahr und Quartal aus dem Dateinamen lesen
    year    <- str_extract(filename, "20[0-9]{2}")
    quarter <- str_to_upper(str_extract(filename, regex("q[1-4]", ignore_case = TRUE)))

    if (is.na(year) || is.na(quarter)) {
      message("Ueberspringe (kein Jahr/Quartal erkannt): ", filename)
      next
    }

    # Zielordner fuer dieses Quartal bestimmen
    target_name <- paste0("faers_ascii_", year, quarter)
    target_path <- file.path(extract_dir, target_name)

    # Bereits entpackte Quartale ueberspringen
    if (dir.exists(target_path)) {
      message("Bereits entpackt: ", target_name)
      next
    }

    # Temporaeren Ordner fuer die Extraktion anlegen
    tmp_dir <- file.path(extract_dir, paste0("_tmp_", target_name))
    if (dir.exists(tmp_dir)) unlink(tmp_dir, recursive = TRUE)
    dir.create(tmp_dir, recursive = TRUE)

    tryCatch({
      # ZIP entpacken mit System-unzip (unterstuetzt Deflate64)
      ret <- system2("unzip", args = c("-o", zipfile, "-d", tmp_dir),
                     stdout = FALSE, stderr = FALSE)
      if (ret != 0) stop("unzip exit code ", ret, " - ist unzip.exe im PATH?")

      # Pruefen was in dem entpackten Ordner liegt
      contents <- list.files(tmp_dir, full.names = TRUE)

      # Wenn die ZIP nur einen Unterordner hatte, diesen direkt umbenennen
      if (length(contents) == 1 && file.info(contents[1])$isdir) {
        file.rename(contents[1], target_path)
        unlink(tmp_dir, recursive = TRUE)
      } else {
        file.rename(tmp_dir, target_path)
      }

      # Ordnerstruktur vereinheitlichen (ASCII-Unterordner sicherstellen)
      normalize_structure(target_path)
      message("Entpackt: ", target_name)

    }, error = function(e) {
      message("Fehler bei: ", filename, " - ", conditionMessage(e))
      unlink(tmp_dir, recursive = TRUE)
    })
  }

  message("Fertig. Ordner in: ", extract_dir)
}


# Hilfsfunktion: stellt sicher dass die Textdateien immer in einem ASCII-Unterordner liegen.
# Manche ZIPs haben die Dateien direkt drin, andere schon in ASCII/ - das wird hier angeglichen.

normalize_structure <- function(quarter_dir) {
  ascii_dir <- file.path(quarter_dir, "ASCII")

  # Schauen ob ein Ordner namens "ascii" (egal in welcher Schreibweise) existiert
  existing      <- list.files(quarter_dir, full.names = TRUE)
  existing_dirs <- existing[file.info(existing)$isdir]
  ascii_candidate <- existing_dirs[tolower(basename(existing_dirs)) == "ascii"]

  # Falls der Ordner anders geschrieben ist (z.B. "ascii" statt "ASCII"), umbenennen
  if (length(ascii_candidate) == 1 && ascii_candidate != ascii_dir) {
    file.rename(ascii_candidate, ascii_dir)
    return(invisible(NULL))
  }

  # Falls noch gar kein ASCII-Ordner da ist, einen anlegen und die Dateien reinverschieben
  if (!dir.exists(ascii_dir)) {
    dir.create(ascii_dir)
    txt_files <- list.files(quarter_dir, pattern = "\\.(txt|dat)$",
                            full.names = TRUE, recursive = FALSE,
                            ignore.case = TRUE)
    if (length(txt_files) > 0) {
      file.copy(txt_files, ascii_dir)
      unlink(txt_files)
    }
  }
}


# Schritt 3: Pruefen ob alle Dateien da sind
# Die Funktion geht jeden Quartal-Ordner durch und schaut ob die 7 wichtigsten
# Dateitypen vorhanden sind: DEMO, DRUG, REAC, OUTC, RPSR, THER, INDI

verify_structure <- function(extract_dir = EXT_DIR) {

  # Das sind die Dateien die wir in jedem Quartal erwarten
  expected     <- c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")
  quarter_dirs <- list.files(extract_dir,
                             pattern   = "^faers_ascii_[0-9]{4}Q[1-4]$",
                             full.names = TRUE)

  if (length(quarter_dirs) == 0) {
    message("Keine Quartal-Ordner gefunden in: ", extract_dir)
    return(invisible(NULL))
  }

  # Jeden Quartal-Ordner einzeln pruefen
  results <- lapply(quarter_dirs, function(qdir) {
    ascii_dir <- file.path(qdir, "ASCII")

    # Wenn der ASCII-Ordner fehlt, sind alle Dateien als fehlend markiert
    if (!dir.exists(ascii_dir)) {
      return(data.frame(Quartal = basename(qdir), Vorhanden = "",
                        Fehlend = paste(expected, collapse = ", "),
                        OK = FALSE, stringsAsFactors = FALSE))
    }

    # Dateien im ASCII-Ordner auflisten und mit der Erwartungsliste abgleichen
    files_raw <- toupper(list.files(ascii_dir, pattern = "\\.(txt|dat)$", ignore.case = TRUE))
    present   <- expected[sapply(expected, function(e) any(str_detect(files_raw, e)))]
    missing   <- setdiff(expected, present)

    data.frame(
      Quartal   = basename(qdir),
      Vorhanden = paste(present, collapse = ", "),
      Fehlend   = ifelse(length(missing) == 0, "-", paste(missing, collapse = ", ")),
      OK        = length(missing) == 0,
      stringsAsFactors = FALSE
    )
  })

  result_df <- do.call(rbind, results)
  print(result_df, row.names = FALSE)
  cat("Vollstaendig:", sum(result_df$OK), "/", nrow(result_df), "\n")

  invisible(result_df)
}


# Ausfuehren
# Alle Funktionen sind auskommentiert damit das Script beim Laden nicht automatisch startet.
# Einfach die gewuenschte Zeile in der Konsole ausfuehren.

# Schritt 1: ZIPs herunterladen
# download_faers()

# Schritt 2: entpacken
# extract_faers()

# Schritt 3: pruefen
# verify_structure()

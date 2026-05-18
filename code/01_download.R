library(rvest)
library(stringr)
library(here)

options(timeout = 600)

BASE_URL <- "https://fis.fda.gov"
RAW_DIR  <- here("raw")
EXT_DIR  <- here("raw", "extracted")


# ---- Download ----

download_faers <- function(dest_dir = RAW_DIR, years_from = 2024) {

  if (!dir.exists(dest_dir)) dir.create(dest_dir, recursive = TRUE)

  page  <- read_html(paste0(BASE_URL, "/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html"))
  links <- page |> html_elements("a") |> html_attr("href")
  links <- links[!is.na(links)]

  zip_links <- links[str_detect(links, regex("faers_ascii.*\\.zip", ignore_case = TRUE))]
  zip_links <- ifelse(str_starts(zip_links, "http"), zip_links, paste0(BASE_URL, zip_links))

  years     <- as.integer(str_extract(zip_links, "20[0-9]{2}"))
  zip_links <- zip_links[!is.na(years) & years >= years_from]

  message(length(zip_links), " ZIP-Dateien gefunden ab ", years_from)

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
      error = function(e) message("Fehler bei: ", filename, " — ", conditionMessage(e))
    )
  }

  message("Fertig. Dateien in: ", dest_dir)
}


# ---- Entpacken ----

extract_faers <- function(raw_dir = RAW_DIR, extract_dir = EXT_DIR) {

  if (!dir.exists(extract_dir)) dir.create(extract_dir, recursive = TRUE)

  zip_files <- list.files(raw_dir, pattern = "\\.zip$", full.names = TRUE, ignore.case = TRUE)
  message(length(zip_files), " ZIP-Dateien zum Entpacken")

  for (zipfile in zip_files) {
    filename <- basename(zipfile)
    year     <- str_extract(filename, "20[0-9]{2}")
    quarter  <- str_to_upper(str_extract(filename, regex("q[1-4]", ignore_case = TRUE)))

    if (is.na(year) || is.na(quarter)) {
      message("Überspringe (kein Jahr/Quartal erkannt): ", filename)
      next
    }

    target_name <- paste0("faers_ascii_", year, quarter)
    target_path <- file.path(extract_dir, target_name)

    if (dir.exists(target_path)) {
      message("Bereits entpackt: ", target_name)
      next
    }

    tmp_dir <- file.path(extract_dir, paste0("_tmp_", target_name))
    if (dir.exists(tmp_dir)) unlink(tmp_dir, recursive = TRUE)
    dir.create(tmp_dir, recursive = TRUE)

    tryCatch({
      unzip(zipfile, exdir = tmp_dir)

      contents <- list.files(tmp_dir, full.names = TRUE)

      if (length(contents) == 1 && file.info(contents[1])$isdir) {
        file.rename(contents[1], target_path)
        unlink(tmp_dir, recursive = TRUE)
      } else {
        file.rename(tmp_dir, target_path)
      }

      normalize_structure(target_path)
      message("Entpackt: ", target_name)

    }, error = function(e) {
      message("Fehler bei: ", filename, " — ", conditionMessage(e))
      unlink(tmp_dir, recursive = TRUE)
    })
  }

  message("Fertig. Ordner in: ", extract_dir)
}


normalize_structure <- function(quarter_dir) {
  ascii_dir <- file.path(quarter_dir, "ASCII")

  # Falls schon ein "ascii" (kleingeschrieben) o.ae. existiert: umbenennen
  existing <- list.files(quarter_dir, full.names = TRUE)
  existing_dirs <- existing[file.info(existing)$isdir]
  ascii_candidate <- existing_dirs[tolower(basename(existing_dirs)) == "ascii"]

  if (length(ascii_candidate) == 1 && ascii_candidate != ascii_dir) {
    file.rename(ascii_candidate, ascii_dir)
    return(invisible(NULL))
  }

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


# ---- Prüfen ----

verify_structure <- function(extract_dir = EXT_DIR) {

  expected     <- c("DEMO", "DRUG", "REAC", "OUTC", "RPSR", "THER", "INDI")
  quarter_dirs <- list.files(extract_dir,
                             pattern    = "^faers_ascii_[0-9]{4}Q[1-4]$",
                             full.names = TRUE)

  if (length(quarter_dirs) == 0) {
    message("Keine Quartal-Ordner gefunden in: ", extract_dir)
    return(invisible(NULL))
  }

  results <- lapply(quarter_dirs, function(qdir) {
    ascii_dir <- file.path(qdir, "ASCII")

    if (!dir.exists(ascii_dir)) {
      return(data.frame(Quartal = basename(qdir), Vorhanden = "",
                        Fehlend = paste(expected, collapse = ", "),
                        OK = FALSE, stringsAsFactors = FALSE))
    }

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


# ---- Ausfuehren ----
# Reihenfolge — alles auskommentiert, damit das Script gefahrlos source-bar ist.
# Funktionen einzeln in der Console aufrufen:

# Schritt 1: ZIPs herunterladen
# download_faers()

# Schritt 2: entpacken
# extract_faers()

# Schritt 3: pruefen
# verify_structure()

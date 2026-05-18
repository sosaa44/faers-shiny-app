library(data.table)
library(stringr)
library(here)
library(nanoparquet)

PROC_DIR <- here("raw", "processed")


# ---- Hilfsfunktionen ----

normalize_age <- function(age, age_cod) {
  age_num <- suppressWarnings(as.numeric(age))
  factor  <- fcase(
    age_cod == "YR",  1,
    age_cod == "MON", 1 / 12,
    age_cod == "WK",  1 / 52.18,
    age_cod == "DY",  1 / 365.25,
    age_cod == "DEC", 10,
    default = NA_real_
  )
  round(age_num * factor, 1)
}

# Finds the first matching column name from candidates
find_col <- function(candidates, nms) {
  hit <- intersect(candidates, nms)
  if (length(hit) == 0L) NA_character_ else hit[1]
}


# ---- Hauptfunktion ----

get_drug_data <- function(drugname,
                          proc_dir    = PROC_DIR,
                          DRUG        = NULL,
                          DEMO        = NULL,
                          REAC        = NULL,
                          OUTC        = NULL,
                          THER        = NULL,
                          INDI        = NULL) {
  
  load_pq <- function(file, pre) {
    if (!is.null(pre)) return(as.data.table(pre))
    path <- file.path(proc_dir, file)
    if (!file.exists(path)) stop("Nicht gefunden: ", path)
    as.data.table(read_parquet(path))
  }
  
  drug <- load_pq("drug.parquet", DRUG)
  demo <- load_pq("demo.parquet", DEMO)
  reac <- load_pq("reac.parquet", REAC)
  outc <- load_pq("outc.parquet", OUTC)
  ther <- load_pq("ther.parquet", THER)
  indi <- load_pq("indi.parquet", INDI)
  
  message("DRUG cols: ", paste(names(drug), collapse = ", "))
  message("THER cols: ", paste(names(ther), collapse = ", "))
  message("INDI cols: ", paste(names(indi), collapse = ", "))
  
  # ---- Schritt 1: Medikament filtern ----
  # NA-sicher: which() ignoriert NAs in str_detect()
  .pattern   <- toupper(drugname)
  match_idx  <- which(str_detect(toupper(drug$drugname), fixed(.pattern)))
  drug_match <- drug[match_idx]
  
  if (nrow(drug_match) == 0) {
    warning("Kein Medikament gefunden: '", drugname, "'")
    return(list(data = data.table(), top_reactions = data.table()))
  }
  
  relevant_ids <- unique(drug_match$primaryid)
  drug_full    <- copy(drug[primaryid %in% relevant_ids])
  
  # Normalize drug_seq column name in DRUG table
  drug_seq_col <- find_col(c("drug_seq", "dsg_drug_seq"), names(drug_full))
  if (!is.na(drug_seq_col) && drug_seq_col != "drug_seq") {
    setnames(drug_full, drug_seq_col, "drug_seq")
  }
  use_drug_seq <- !is.na(drug_seq_col)
  message("drug_seq in DRUG: ", ifelse(use_drug_seq, drug_seq_col, "NICHT GEFUNDEN"))
  
  # ---- Schritt 2: DEMO — Alter normalisieren ----
  demo_sub <- copy(demo[primaryid %in% relevant_ids])
  
  if ("age" %in% names(demo_sub) && "age_cod" %in% names(demo_sub))
    demo_sub[, age := normalize_age(age, age_cod)]
  
  keep_demo <- intersect(c("primaryid", "age", "sex", "occp_cod",
                           "reporter_country", "quarter"), names(demo_sub))
  demo_sub <- demo_sub[, ..keep_demo]
  
  # ---- Schritt 3: OUTC ----
  outc_sub <- copy(outc[primaryid %in% relevant_ids])
  if (nrow(outc_sub) > 0)
    outc_sub <- outc_sub[, .SD[.N], by = "primaryid"]
  keep_outc <- intersect(c("primaryid", "outc_cod"), names(outc_sub))
  outc_sub  <- outc_sub[, ..keep_outc]
  
  # ---- Schritt 4: THER — Therapiedauer ----
  ther_sub <- copy(ther[primaryid %in% relevant_ids])
  
  if (!"dur" %in% names(ther_sub) &&
      all(c("start_dt", "end_dt") %in% names(ther_sub))) {
    ther_sub[, dur := as.integer(
      as.Date(as.character(end_dt), "%Y%m%d") -
        as.Date(as.character(start_dt), "%Y%m%d")
    )]
  }
  
  ther_seq_col <- find_col(c("drug_seq", "dsg_drug_seq"), names(ther_sub))
  if (!is.na(ther_seq_col) && ther_seq_col != "drug_seq")
    setnames(ther_sub, ther_seq_col, "drug_seq")
  
  ther_keep <- intersect(c("primaryid", "drug_seq", "dur", "start_dt", "end_dt"),
                         names(ther_sub))
  if (length(ther_keep) > 0)
    ther_sub <- ther_sub[, ..ther_keep]
  
  # ---- Schritt 5: INDI ----
  indi_sub <- copy(indi[primaryid %in% relevant_ids])
  
  indi_seq_col <- find_col(c("drug_seq", "indi_drug_seq"), names(indi_sub))
  if (!is.na(indi_seq_col) && indi_seq_col != "drug_seq")
    setnames(indi_sub, indi_seq_col, "drug_seq")
  
  indi_keep <- intersect(c("primaryid", "drug_seq", "indi_pt"), names(indi_sub))
  if (length(indi_keep) > 0)
    indi_sub <- indi_sub[, ..indi_keep]
  
  # ---- Schritt 6: Zusammenführen ----
  ther_by <- if (use_drug_seq && "drug_seq" %in% names(ther_sub))
    c("primaryid", "drug_seq") else "primaryid"
  indi_by <- if (use_drug_seq && "drug_seq" %in% names(indi_sub))
    c("primaryid", "drug_seq") else "primaryid"
  
  message("Merge THER by: ", paste(ther_by, collapse = "+"))
  message("Merge INDI by: ", paste(indi_by, collapse = "+"))
  
  result <- drug_full |>
    merge(demo_sub, by = "primaryid",    all.x = TRUE) |>
    merge(outc_sub, by = "primaryid",    all.x = TRUE) |>
    merge(ther_sub, by = ther_by,        all.x = TRUE) |>
    merge(indi_sub, by = indi_by,        all.x = TRUE)
  
  # ---- Schritt 7: Top-10-Reaktionen ----
  top_reactions <- reac[primaryid %in% relevant_ids][
    , .N, by = pt][order(-N)][seq_len(min(10, .N))]
  
  list(data = result, top_reactions = top_reactions)
}

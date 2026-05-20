library(shiny)
library(data.table)
library(ggplot2)
library(stringr)
library(here)
library(nanoparquet)
library(DT)

server <- function(input, output, session) {
  
  # ---- Daten einmalig beim App-Start laden ----
  PROC_DIR <- here("raw", "processed")
  
  DRUG <- as.data.table(read_parquet(file.path(PROC_DIR, "drug.parquet")))
  DEMO <- as.data.table(read_parquet(file.path(PROC_DIR, "demo.parquet")))
  REAC <- as.data.table(read_parquet(file.path(PROC_DIR, "reac.parquet")))
  OUTC <- as.data.table(read_parquet(file.path(PROC_DIR, "outc.parquet")))
  THER <- as.data.table(read_parquet(file.path(PROC_DIR, "ther.parquet")))
  INDI <- as.data.table(read_parquet(file.path(PROC_DIR, "indi.parquet")))
  
  # Dropdown server-side befüllen (performant bei grossen Listen)
  drug_choices <- sort(unique(DRUG$drugname))
  updateSelectizeInput(session, "drug", choices = drug_choices, server = TRUE)
  
  
  # ---- Reaktive Datentransformation ----
  
  drug_data <- eventReactive(input$go, ignoreInit = TRUE, {
    req(input$drug, nzchar(trimws(input$drug)))
    withProgress(message = "Daten werden geladen ...", value = 0.5, {
      get_drug_data(input$drug,
                    DRUG = DRUG, DEMO = DEMO, REAC = REAC,
                    OUTC = OUTC, THER = THER, INDI = INDI)
    })
  })
  
  filtered_data <- reactive({
    df <- drug_data()$data
    
    # Klare Fehlermeldung wenn Medikament nicht gefunden
    validate(
      need(nrow(df) > 0,
           paste0("Kein Medikament '", input$drug, "' gefunden. Bitte einen anderen Namen versuchen."))
    )
    
    req(length(input$role_cod) > 0)
    
    if ("age" %in% names(df)) {
      df <- df[is.na(age) | (age >= input$age[1] & age <= input$age[2])]
    }
    
    if (input$sex != "Alle" && "sex" %in% names(df))
      df <- df[sex == input$sex]
    
    if ("role_cod" %in% names(df))
      df <- df[role_cod %in% input$role_cod]
    
    # Fehlermeldung wenn Filter zu streng
    validate(
      need(nrow(df) > 0,
           "Keine Daten für die gewählten Filter. Bitte Filter anpassen.")
    )
    
    df
  })
  
  # Hilfsfunktion: quarter-Spalte finden
  get_quarter_col <- function(df) {
    if ("quarter" %in% names(df)) return("quarter")
    if ("quarter.x" %in% names(df)) return("quarter.x")
    return(NA_character_)
  }
  
  # REAC gefiltert auf die verbleibenden Fälle
  filtered_reac <- reactive({
    ids <- unique(filtered_data()$primaryid)
    REAC[primaryid %in% ids]
  })
  
  # Top-10-Reaktionen aus gefilterten Daten
  top_reactions_filtered <- reactive({
    ids <- unique(filtered_data()$primaryid)
    REAC[primaryid %in% ids][, .N, by = pt][order(-N)][seq_len(min(10, .N))]
  })
  
  
  # ---- Fehlende Werte ----
  
  output$missing_info <- renderText({
    df <- filtered_data()
    n_age <- if ("age" %in% names(df)) sum(is.na(df$age)) else NA
    n_sex <- if ("sex" %in% names(df)) sum(is.na(df$sex)) else NA
    n_dur <- if ("dur" %in% names(df)) sum(is.na(df$dur)) else NA
    paste0("Fehlende Werte — Alter: ", n_age,
           " | Geschlecht: ", n_sex,
           " | Therapiedauer: ", n_dur)
  })
  
  
  # ---- Plot 1: Meldungen nach Quartal & Rolle ----
  
  output$bar_role <- renderPlot({
    df <- copy(filtered_data())
    req(nrow(df) > 0, "role_cod" %in% names(df))
    
    q_col <- get_quarter_col(df)
    req(!is.na(q_col))
    
    df[, period := str_extract(get(q_col), "20[0-9]{2}Q[1-4]")]
    df <- df[!is.na(period)]
    req(nrow(df) > 0)
    
    df[, .N, by = .(period, role_cod)][order(period)] |>
      ggplot(aes(x = period, y = N, fill = role_cod)) +
      geom_col() +
      scale_fill_brewer(palette = "Set2") +
      labs(title = "Meldungen nach Quartal & Rolle",
           x = "Quartal", y = "Anzahl", fill = "Rolle") +
      theme_minimal() +
      theme(axis.text.x = element_text(angle = 45, hjust = 1))
  })
  
  
  # ---- Plot 2: Outcome-Verteilung ----
  
  output$bar_outcome <- renderPlot({
    fd <- filtered_data()
    req("outc_cod" %in% names(fd))
    df <- fd[!is.na(outc_cod), .N, by = outc_cod][order(-N)]
    validate(need(nrow(df) > 0, "Keine Outcome-Daten vorhanden."))
    ggplot(df, aes(x = reorder(outc_cod, N), y = N)) +
      geom_col(fill = "#FF5722") +
      coord_flip() +
      labs(title = "Outcome-Verteilung", x = "", y = "Anzahl") +
      theme_minimal()
  })
  
  
  # ---- Plot 3: Therapielänge ----
  
  output$hist_therapy <- renderPlot({
    fd <- filtered_data()
    req("dur" %in% names(fd))
    df <- fd[!is.na(dur) & as.numeric(dur) >= 0 & as.numeric(dur) <= 3650]
    validate(need(nrow(df) > 0, "Keine Therapiedauer-Daten vorhanden."))
    ggplot(df, aes(x = as.numeric(dur))) +
      geom_histogram(bins = 30, fill = "#2196F3", color = "white") +
      labs(title = "Therapielänge (Tage)", x = "Tage", y = "Anzahl") +
      theme_minimal()
  })
  
  
  # ---- Tabelle: Co-Medikamente (Top 5 pro Rolle) ----
  
  output$tbl_comed <- DT::renderDataTable({
    fd <- filtered_data()
    req("drugname" %in% names(fd), "role_cod" %in% names(fd))
    
    .pat <- toupper(input$drug)
    keep_idx <- which(!str_detect(toupper(fd$drugname), fixed(.pat)))
    co <- fd[keep_idx]
    co <- co[!is.na(role_cod) & !is.na(drugname)]
    validate(need(nrow(co) > 0, "Keine Co-Medikamente gefunden."))
    
    # Top 5 pro Rolle statt nur 1
    co[, .N, by = .(role_cod, drugname)][
      order(role_cod, -N)
    ][
      , .SD[seq_len(min(5, .N))], by = role_cod
    ][, .(Rolle = role_cod,
          `Co-Medikament` = drugname,
          `Anzahl Meldungen` = N)]
  }, options = list(pageLength = 10, dom = "tp"), rownames = FALSE)
  
  
  # ---- Plot 4: Top-10-Reaktionen (gefiltert) ----
  
  output$top_reactions <- renderPlot({
    tr <- top_reactions_filtered()
    validate(need(nrow(tr) > 0, "Keine Reaktionsdaten für die gewählten Filter."))
    ggplot(tr, aes(x = reorder(pt, N), y = N)) +
      geom_col(fill = "#E91E63") +
      coord_flip() +
      labs(title = "Top-10-Reaktionen (gefiltert)",
           x = "", y = "Anzahl Meldungen") +
      theme_minimal()
  })
  
  
  # ---- Plot 5: Top-10-Indikationen ----
  
  output$top_indications <- renderPlot({
    fd <- filtered_data()
    req("indi_pt" %in% names(fd))
    df <- fd[!is.na(indi_pt), .N, by = indi_pt][order(-N)][seq_len(min(10, .N))]
    validate(need(nrow(df) > 0, "Keine Indikationsdaten vorhanden."))
    ggplot(df, aes(x = reorder(indi_pt, N), y = N)) +
      geom_col(fill = "#4CAF50") +
      coord_flip() +
      labs(title = "Top-10-Indikationen", x = "", y = "Anzahl") +
      theme_minimal()
  })
  
  
  # ---- Plot 6 (eigene Statistik 1): Altersverteilung pro Top-5-Reaktion ----
  
  output$boxplot_age <- renderPlot({
    fd <- filtered_data()
    req("age" %in% names(fd), "primaryid" %in% names(fd))
    
    demo_sub  <- unique(fd[, .(primaryid, age)])
    reac_demo <- merge(filtered_reac(), demo_sub, by = "primaryid")
    validate(need(nrow(reac_demo) > 0, "Keine Altersdaten für die gewählten Filter."))
    
    top5 <- reac_demo[, .N, by = pt][order(-N)][seq_len(min(5, .N))]$pt
    plot_df <- reac_demo[pt %in% top5 & !is.na(age)]
    validate(need(nrow(plot_df) > 0, "Keine Altersangaben in den gefilterten Daten."))
    
    ggplot(plot_df, aes(x = reorder(pt, age, median, na.rm = TRUE),
                        y = age, fill = pt)) +
      geom_boxplot(outlier.alpha = 0.3) +
      coord_flip() +
      labs(title = "Altersverteilung bei Top-5-Reaktionen",
           x = "", y = "Alter (Jahre)") +
      theme_minimal() +
      theme(legend.position = "none")
  })
  
  
  # ---- Plot 7 (eigene Statistik 2): Zeitlicher Trend (gefiltert) ----
  
  output$line_trend <- renderPlot({
    df <- copy(filtered_data())
    req(nrow(df) > 0)
    
    q_col <- get_quarter_col(df)
    req(!is.na(q_col))
    
    df[, period := str_extract(get(q_col), "20[0-9]{2}Q[1-4]")]
    trend <- df[!is.na(period), .N, by = period][order(period)]
    validate(need(nrow(trend) > 0, "Keine Quartalsdaten vorhanden."))
    
    ggplot(trend, aes(x = period, y = N, group = 1)) +
      geom_line(color = "#9C27B0", linewidth = 1) +
      geom_point(color = "#9C27B0", size = 2.5) +
      labs(title = paste0("Meldungen pro Quartal — ", input$drug),
           x = "Quartal", y = "Anzahl Meldungen") +
      theme_minimal() +
      theme(axis.text.x = element_text(angle = 45, hjust = 1))
  })
}
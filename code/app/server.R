# Server-Logik der Shiny-App
# Hier passiert die eigentliche Arbeit: Daten laden, filtern und Grafiken erzeugen

library(shiny)
library(data.table)
library(ggplot2)
library(stringr)
library(here)
library(nanoparquet)
library(DT)

server <- function(input, output, session) {

  # Alle Parquet-Dateien einmal beim App-Start laden, nicht bei jeder Suche neu
  PROC_DIR <- here("raw", "processed")

  DRUG <- as.data.table(read_parquet(file.path(PROC_DIR, "drug.parquet")))
  DEMO <- as.data.table(read_parquet(file.path(PROC_DIR, "demo.parquet")))
  REAC <- as.data.table(read_parquet(file.path(PROC_DIR, "reac.parquet")))
  OUTC <- as.data.table(read_parquet(file.path(PROC_DIR, "outc.parquet")))
  THER <- as.data.table(read_parquet(file.path(PROC_DIR, "ther.parquet")))
  INDI <- as.data.table(read_parquet(file.path(PROC_DIR, "indi.parquet")))

  # Dropdown mit allen Medikamentennamen befuellen
  # server = TRUE bedeutet die Liste wird erst bei Bedarf geladen, nicht alles auf einmal
  drug_choices <- sort(unique(DRUG$drugname))
  updateSelectizeInput(session, "drug", choices = drug_choices, server = TRUE)


  # Wenn der Nutzer auf "Analyse starten" klickt, get_drug_data() aufrufen
  # eventReactive sorgt dafuer dass das nur bei Klick passiert, nicht automatisch
  drug_data <- eventReactive(input$go, ignoreInit = TRUE, {
    req(input$drug, nzchar(trimws(input$drug)))
    withProgress(message = "Daten werden geladen ...", value = 0.5, {
      get_drug_data(input$drug,
                    DRUG = DRUG, DEMO = DEMO, REAC = REAC,
                    OUTC = OUTC, THER = THER, INDI = INDI)
    })
  })

  # Die geladenen Daten nochmal nach den Sidebar-Filtern einschraenken
  filtered_data <- reactive({
    df <- drug_data()$data

    validate(
      need(nrow(df) > 0,
           paste0("Kein Medikament '", input$drug, "' gefunden. Bitte einen anderen Namen versuchen."))
    )

    req(length(input$role_cod) > 0)

    if ("age" %in% names(df))
      df <- df[is.na(age) | (age >= input$age[1] & age <= input$age[2])]

    if (input$sex != "Alle" && "sex" %in% names(df))
      df <- df[sex == input$sex]

    if ("role_cod" %in% names(df))
      df <- df[role_cod %in% input$role_cod]

    validate(
      need(nrow(df) > 0, "Keine Daten fuer die gewaehlten Filter. Bitte Filter anpassen.")
    )

    df
  })

  # Hilfsfunktion: quarter-Spalte finden (der Name aendert sich nach dem Merge manchmal)
  get_quarter_col <- function(df) {
    if ("quarter"   %in% names(df)) return("quarter")
    if ("quarter.x" %in% names(df)) return("quarter.x")
    NA_character_
  }

  # Reaktionen auf die gefilterten Faelle einschraenken
  filtered_reac <- reactive({
    ids <- unique(filtered_data()$primaryid)
    REAC[primaryid %in% ids]
  })

  # Top-10-Reaktionen neu berechnen nach dem Filtern
  top_reactions_filtered <- reactive({
    ids <- unique(filtered_data()$primaryid)
    REAC[primaryid %in% ids][, .N, by = pt][order(-N)][seq_len(min(10, .N))]
  })

  # Hilfsfunktionen fuer die Download-Buttons unter den Grafiken
  dl_name <- function(suffix) {
    function() paste0(gsub("[^A-Za-z0-9]", "_", input$drug), "_", suffix, ".png")
  }
  dl_save <- function(plot_reactive, w = 10, h = 6) {
    function(file) ggsave(file, plot = plot_reactive(), width = w, height = h, dpi = 150)
  }


  # Fehlende Werte anzeigen damit der Nutzer weiss wie vollstaendig die Daten sind
  output$missing_info <- renderText({
    df <- filtered_data()
    n_age <- if ("age" %in% names(df)) sum(is.na(df$age)) else NA
    n_sex <- if ("sex" %in% names(df)) sum(is.na(df$sex)) else NA
    n_dur <- if ("dur" %in% names(df)) sum(is.na(df$dur)) else NA
    paste0("Fehlende Werte - Alter: ", n_age,
           " | Geschlecht: ", n_sex,
           " | Therapiedauer: ", n_dur)
  })


  # Plot 1: Wie viele Meldungen gibt es pro Quartal, aufgeteilt nach Rolle?
  plot_bar_role <- reactive({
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

  output$bar_role    <- renderPlot({ plot_bar_role() })
  output$dl_bar_role <- downloadHandler(filename = dl_name("quartal_rolle"),
                                        content  = dl_save(plot_bar_role))


  # Plot 2: Welche Outcomes kommen am haeufigsten vor?
  plot_bar_outcome <- reactive({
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

  output$bar_outcome    <- renderPlot({ plot_bar_outcome() })
  output$dl_bar_outcome <- downloadHandler(filename = dl_name("outcome"),
                                           content  = dl_save(plot_bar_outcome))


  # Plot 3: Wie lange wurde das Medikament eingenommen?
  plot_hist_therapy <- reactive({
    fd <- filtered_data()
    req("dur" %in% names(fd))
    df <- fd[!is.na(dur) & as.numeric(dur) >= 0 & as.numeric(dur) <= 3650]
    validate(need(nrow(df) > 0, "Keine Therapiedauer-Daten vorhanden."))
    ggplot(df, aes(x = as.numeric(dur))) +
      geom_histogram(bins = 30, fill = "#2196F3", color = "white") +
      labs(title = "Therapielaenge (Tage)", x = "Tage", y = "Anzahl") +
      theme_minimal()
  })

  output$hist_therapy    <- renderPlot({ plot_hist_therapy() })
  output$dl_hist_therapy <- downloadHandler(filename = dl_name("therapielaenge"),
                                            content  = dl_save(plot_hist_therapy))


  # Tabelle: Welche anderen Medikamente wurden zusammen eingenommen? (Top 20)
  output$tbl_comed <- DT::renderDataTable({
    fd <- filtered_data()
    req("drugname" %in% names(fd), "role_cod" %in% names(fd))

    # Das gesuchte Medikament selbst aus der Liste rausfiltern
    .pat     <- toupper(input$drug)
    keep_idx <- which(!str_detect(toupper(fd$drugname), fixed(.pat)))
    co <- fd[keep_idx][!is.na(role_cod) & !is.na(drugname)]
    validate(need(nrow(co) > 0, "Keine Co-Medikamente gefunden."))

    co[, .N, by = .(role_cod, drugname)][order(-N)][
      seq_len(min(20, .N))
    ][, .(Rolle = role_cod, `Co-Medikament` = drugname, `Anzahl Meldungen` = N)]
  }, options = list(pageLength = 10, dom = "tp"), rownames = FALSE)


  # Plot 4: Die 10 haeufigsten Nebenwirkungen aus den gefilterten Daten
  plot_top_reactions <- reactive({
    tr <- top_reactions_filtered()
    validate(need(nrow(tr) > 0, "Keine Reaktionsdaten fuer die gewaehlten Filter."))
    ggplot(tr, aes(x = reorder(pt, N), y = N)) +
      geom_col(fill = "#E91E63") +
      coord_flip() +
      labs(title = "Top-10-Reaktionen (gefiltert)", x = "", y = "Anzahl Meldungen") +
      theme_minimal()
  })

  output$top_reactions    <- renderPlot({ plot_top_reactions() })
  output$dl_top_reactions <- downloadHandler(filename = dl_name("top_reaktionen"),
                                             content  = dl_save(plot_top_reactions))


  # Plot 5: Wofuer wurde das Medikament am haeufigsten verschrieben?
  plot_top_indications <- reactive({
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

  output$top_indications    <- renderPlot({ plot_top_indications() })
  output$dl_top_indications <- downloadHandler(filename = dl_name("top_indikationen"),
                                               content  = dl_save(plot_top_indications))


  # Plot 6 (eigene Statistik 1): Sind bestimmte Nebenwirkungen eher bei aelteren
  # oder juengeren Patienten? Boxplot der Altersverteilung fuer die Top-5-Reaktionen

  plot_boxplot_age <- reactive({
    fd <- filtered_data()
    req("age" %in% names(fd), "primaryid" %in% names(fd))

    demo_sub  <- unique(fd[, .(primaryid, age)])
    reac_demo <- merge(filtered_reac(), demo_sub, by = "primaryid")
    validate(need(nrow(reac_demo) > 0, "Keine Altersdaten fuer die gewaehlten Filter."))

    top5    <- reac_demo[, .N, by = pt][order(-N)][seq_len(min(5, .N))]$pt
    plot_df <- reac_demo[pt %in% top5 & !is.na(age)]
    validate(need(nrow(plot_df) > 0, "Keine Altersangaben in den gefilterten Daten."))

    ggplot(plot_df, aes(x = reorder(pt, age, median, na.rm = TRUE),
                        y = age, fill = pt)) +
      geom_boxplot(outlier.alpha = 0.3) +
      coord_flip() +
      labs(title = "Altersverteilung bei Top-5-Reaktionen", x = "", y = "Alter (Jahre)") +
      theme_minimal() +
      theme(legend.position = "none")
  })

  output$boxplot_age    <- renderPlot({ plot_boxplot_age() })
  output$dl_boxplot_age <- downloadHandler(filename = dl_name("altersverteilung"),
                                           content  = dl_save(plot_boxplot_age, w = 10, h = 7))


  # Plot 7 (eigene Statistik 2): Wird das Medikament ueber die Zeit haeufiger
  # oder seltener gemeldet?

  plot_line_trend <- reactive({
    df <- copy(filtered_data())
    q_col <- get_quarter_col(df)
    req(!is.na(q_col))
    df[, period := str_extract(get(q_col), "20[0-9]{2}Q[1-4]")]
    trend <- df[!is.na(period), .N, by = period][order(period)]
    validate(need(nrow(trend) > 0, "Keine Quartalsdaten vorhanden."))
    ggplot(trend, aes(x = period, y = N, group = 1)) +
      geom_line(color = "#9C27B0", linewidth = 1) +
      geom_point(color = "#9C27B0", size = 2.5) +
      labs(title = paste0("Meldungen pro Quartal - ", input$drug),
           x = "Quartal", y = "Anzahl Meldungen") +
      theme_minimal() +
      theme(axis.text.x = element_text(angle = 45, hjust = 1))
  })

  output$line_trend    <- renderPlot({ plot_line_trend() })
  output$dl_line_trend <- downloadHandler(filename = dl_name("trend"),
                                          content  = dl_save(plot_line_trend))
}

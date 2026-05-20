library(shiny)
library(DT)

# Hilfsfunktion: Plot + Download-Button zusammen
plot_with_dl <- function(plot_id, dl_id, height = "300px") {
  tagList(
    plotOutput(plot_id, height = height),
    downloadButton(dl_id, "PNG", class = "btn-xs btn-default",
                   style = "margin-top:4px; margin-bottom:8px;")
  )
}

ui <- fluidPage(

  titlePanel("FAERS Drug Explorer"),

  sidebarLayout(
    # ---- Sidebar (sichtbar auf allen Tabs) ----
    sidebarPanel(
      width = 3,
      h4("Filter"),
      selectizeInput("drug", "Medikament:",
                     choices = NULL,
                     options = list(placeholder = "Tippen zum Suchen...")),
      sliderInput("age", "Altersbereich (Jahre):",
                  min = 0, max = 120, value = c(0, 120)),
      selectInput("sex", "Geschlecht:",
                  choices = c("Alle", "M", "F", "UNK")),
      checkboxGroupInput("role_cod", "Rolle des Medikaments:",
                         choices  = c("PS (primär verdächtig)"   = "PS",
                                      "SS (sekundär verdächtig)" = "SS",
                                      "C (begleitend)"           = "C",
                                      "I (interagierend)"        = "I"),
                         selected = c("PS", "SS", "C", "I")),
      actionButton("go", "Analyse starten",
                   class = "btn-primary", style = "width:100%"),
      hr(),
      textOutput("missing_info")
    ),

    # ---- Hauptbereich mit Tabs ----
    mainPanel(
      width = 9,
      tabsetPanel(
        id = "tabs",

        # ---- Tab 1: Übersicht ----
        tabPanel("Übersicht",
          br(),
          fluidRow(
            column(6, plot_with_dl("bar_role",    "dl_bar_role")),
            column(6, plot_with_dl("bar_outcome", "dl_bar_outcome"))
          ),
          fluidRow(
            column(6, plot_with_dl("hist_therapy", "dl_hist_therapy")),
            column(6,
              h5("Co-Medikamente (Top 20)"),
              DT::dataTableOutput("tbl_comed"))
          )
        ),

        # ---- Tab 2: Reaktionen & Indikationen ----
        tabPanel("Reaktionen & Indikationen",
          br(),
          fluidRow(
            column(6, plot_with_dl("top_reactions",   "dl_top_reactions",   "400px")),
            column(6, plot_with_dl("top_indications", "dl_top_indications", "400px"))
          ),
          fluidRow(
            column(12, plot_with_dl("boxplot_age", "dl_boxplot_age", "420px"))
          )
        ),

        # ---- Tab 3: Trends ----
        tabPanel("Trends",
          br(),
          fluidRow(
            column(12, plot_with_dl("line_trend", "dl_line_trend", "420px"))
          )
        ),

        # ---- Tab 4: Benutzeranleitung ----
        tabPanel("Benutzeranleitung",
          br(),
          fluidRow(
            column(10, offset = 1,
              h3("Wie benutze ich FAERS Drug Explorer?"),

              h4("1. Medikament auswählen"),
              p("Tippe den Namen (oder einen Teil davon) ins Suchfeld.
                Die Suche ist case-insensitiv — 'aspirin' findet z.B. auch 'ASPIRIN COMPLEX'."),

              h4("2. Filter setzen"),
              tags$ul(
                tags$li(tags$b("Altersbereich:"),
                        " Schränkt die Auswertung auf Patienten in diesem Alter ein."),
                tags$li(tags$b("Geschlecht:"),
                        " M = männlich, F = weiblich, UNK = unbekannt."),
                tags$li(tags$b("Rolle des Medikaments:"),
                        " PS = primär verdächtig, SS = sekundär verdächtig,
                          C = begleitend, I = interagierend.")
              ),

              h4("3. Analyse starten"),
              p("Klicke auf 'Analyse starten'. Die Sidebar-Filter gelten für alle Tabs —
                Reaktionen, Indikationen und Trends werden alle nach denselben Kriterien
                gefiltert."),

              h4("Was zeigen die Grafiken?"),
              tags$ul(
                tags$li(tags$b("Meldungen nach Quartal & Rolle:"),
                        " Zeitliche Entwicklung, aufgeteilt nach Rolle des Medikaments."),
                tags$li(tags$b("Outcome-Verteilung:"),
                        " Häufigkeit der Outcomes (DE = Tod, HO = Hospitalisierung,
                          LT = lebensbedrohlich, DS = Behinderung,
                          CA = kongenitale Anomalie, RI = andere schwerwiegende Reaktion,
                          OT = sonstiges)."),
                tags$li(tags$b("Therapielänge:"),
                        " Wie viele Tage wurde das Medikament verabreicht?"),
                tags$li(tags$b("Co-Medikamente:"),
                        " Top-20 Begleitmedikamente sortiert nach Häufigkeit."),
                tags$li(tags$b("Top-10-Reaktionen:"),
                        " Häufigste Nebenwirkungen aus den gefilterten Meldungen."),
                tags$li(tags$b("Top-10-Indikationen:"),
                        " Häufigste Anwendungsgebiete aus den gefilterten Meldungen."),
                tags$li(tags$b("Altersverteilung (eigene Statistik 1):"),
                        " Boxplot der Altersverteilung bei den Top-5-Reaktionen.
                          Zeigt ob bestimmte Nebenwirkungen eher jüngere oder ältere
                          Patienten betreffen."),
                tags$li(tags$b("Zeitlicher Trend (eigene Statistik 2):"),
                        " Anzahl Meldungen pro Quartal — wird das Medikament häufiger
                          oder seltener gemeldet?")
              ),

              h4("Grafiken herunterladen"),
              p("Unter jeder Grafik befindet sich ein 'PNG'-Button zum Herunterladen
                als PNG-Datei."),

              h4("Datenquelle"),
              p("FDA Adverse Event Reporting System (FAERS) — ASCII-Daten ab 2024,
                heruntergeladen von der FDA-Webseite.")
            )
          )
        )
      )
    )
  )
)

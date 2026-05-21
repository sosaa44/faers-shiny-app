# Einstiegspunkt der Shiny-App
# Laedt die Hilfsfunktionen und startet die App

library(here)
source(here::here("code", "03_drug_function.R"))
source(here::here("code", "app", "ui.R"))
source(here::here("code", "app", "server.R"))
shinyApp(ui = ui, server = server)

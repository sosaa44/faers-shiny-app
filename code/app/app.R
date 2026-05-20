install.packages(c("data.table", "ggplot2", "stringr", "here", "nanoparquet", "DT"))
library(shiny)
library(here)

source(here("code", "03_drug_function.R"))
source(here("code", "app", "ui.R"))
source(here("code", "app", "server.R"))

shinyApp(ui = ui, server = server)

shiny::runApp()

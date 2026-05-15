# Dieses Script einmal am Anfang ausfuehren um alles einzurichten

# Pakete installieren
install.packages(c(
  "rvest", "stringr", "data.table", "feather",
  "nanoparquet", "shiny", "ggplot2", "dplyr",
  "shinydashboard", "DT", "plotly"
))

# Ordnerstruktur erstellen
dirs <- c(
  "code/app",
  "data/raw",
  "data/extracted",
  "data/processed",
  "docs"
)

for (d in dirs) {
  if (!dir.exists(d)) {
    dir.create(d, recursive = TRUE)
    message("Erstellt: ", d)
  }
}

message("Setup fertig.")

# Dieses Script nur einmal am Anfang ausfuehren um alles vorzubereiten.
# Es installiert die benoetigten Pakete und legt die Ordnerstruktur an.

# Alle Pakete installieren die das Projekt braucht
install.packages(c(
  "rvest", "stringr", "data.table", "feather",
  "nanoparquet", "shiny", "ggplot2", "dplyr",
  "shinydashboard", "DT", "plotly", "here"
))

# Ordner anlegen die spaeter im Code verwendet werden
# Falls ein Ordner schon existiert passiert nichts
dirs <- c(
  "code/app",
  "raw",
  "raw/extracted",
  "raw/processed",
  "docs"
)

for (d in dirs) {
  if (!dir.exists(d)) {
    dir.create(d, recursive = TRUE)
    message("Erstellt: ", d)
  }
}

message("Setup fertig.")

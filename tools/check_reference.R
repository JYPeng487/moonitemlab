# Independent oracle for each item, kept out of the MoonBit runtime.
options(warn = 1)
stopifnot(as.character(packageVersion("CTT")) == "2.3.4")
cat("Reference packages: CTT", as.character(packageVersion("CTT")),
    "psych", as.character(packageVersion("psych")), "\n")
cli <- "_build/js/debug/build/cmd/moonitemlab/moonitemlab.js"
report <- function(name) {
  inputs <- file.path("examples", paste0(name, c(".json", ".csv")))
  out <- system2("node", c(cli, "analyze", inputs), stdout = TRUE)
  stopifnot(is.null(attr(out, "status")))
  jsonlite::fromJSON(paste(out, collapse = "\n"), simplifyVector = FALSE)$forms[[1]]
}
same <- function(actual, expected) {
  stopifnot(isTRUE(all.equal(as.numeric(actual), as.numeric(expected), tolerance = 1e-8)))
}
column <- function(block, field) {
  vapply(block$items, function(item) item[[field]], numeric(1))
}

# Re-score the original labels with an independently specified key.
exam <- read.csv("examples/exam.csv", row.names = 1, stringsAsFactors = FALSE)
points <- as.data.frame(Map(function(x, key) as.numeric(x == key),
                            exam, c("A", "Y", "Y", "Y")))
ref <- CTT::itemAnalysis(points)
observed <- report("exam")$overall
same(observed$reliability$alpha, ref$alpha)
same(observed$reliability$kr20, ref$alpha)
same(column(observed, "facility"), ref$itemReport$itemMean)
same(column(observed, "corrected_r"), ref$itemReport$pBis)
same(column(observed, "alpha_without"), ref$itemReport$alphaIfDeleted)
cat("CTT: exam facilities, pBis, alpha, KR-20 and deleted alphas agree.\n")

# Reverse only the two declared items. No automatic re-keying by psych.
ratings <- na.omit(read.csv("examples/survey.csv", row.names = 1))
ratings$confusing <- 6 - ratings$confusing
ratings$wasteful <- 6 - ratings$wasteful
survey <- report("survey")
check_scale <- function(scores, block) {
  ref <- psych::alpha(scores, check.keys = FALSE, warnings = FALSE)
  same(block$reliability$alpha, ref$total$raw_alpha)
  same(column(block, "corrected_r"), ref$item.stats$r.drop)
  same(column(block, "alpha_without"), ref$alpha.drop$raw_alpha)
}
check_scale(ratings, survey$overall)
check_scale(ratings[, 1:3], survey$sections[[1]])
check_scale(ratings[, 4:6], survey$sections[[2]])
cat("psych: complete cases, reverse-scored survey and both subscales agree.\n")

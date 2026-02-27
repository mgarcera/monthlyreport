long <- read.csv("data/inputs/staffing_log/clean/staffing_long_2026.csv")
library(stringr)

# Check all Dorsey entries in the schedule
dorsey <- long[grepl("dorsey", long$staff_clean, ignore.case = TRUE), ]
cat("Dorsey entries in schedule:\n")
print(dorsey[, c("date", "shift_code", "staff_clean")])

cat("\nUnique Dorsey names:", paste(unique(dorsey$staff_clean), collapse = ", "), "\n")
cat("Dorsey scheduled dates:", paste(sort(unique(dorsey$date)), collapse = ", "), "\n")

# Is 2026-01-22 in the schedule at all?
cat("\nAny staff on 2026-01-22:", sum(long$date == "2026-01-22"), "rows\n")

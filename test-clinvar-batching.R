args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L, utils::packageVersion("aenmd") == "0.4.0")

vcf <- VariantAnnotation::readVcf(
  args[[1L]], param = VariantAnnotation::ScanVcfParam(geno = NA)
)
variants <- SummarizedExperiment::rowRanges(VariantAnnotation::expand(vcf))
colnames(S4Vectors::mcols(variants)) <- janitor::make_clean_names(
  colnames(S4Vectors::mcols(variants))
)
keys <- aenmd:::make_keys(variants)
stopifnot(length(variants) == 1000L, !anyDuplicated(keys))

filtered <- aenmd::process_variants(variants, verbose = FALSE)
annotated <- aenmd::annotate_nmd(filtered, rettype = "gr")
stopifnot(length(filtered) == 70L, length(annotated) == 142L)

annotation_rows <- function(x) {
  fields <- as.data.frame(x$res_aenmd)
  fields <- fields[order(fields$transcript), , drop = FALSE]
  rownames(fields) <- NULL
  fields
}

message("Batch complete. Comparing 1,000 individual variants.")
for (index in seq_along(variants)) {
  key <- keys[[index]]
  single <- aenmd::process_variants(variants[index], verbose = FALSE)
  expected <- filtered[filtered$key == key]
  if (!identical(single$key, expected$key) || !identical(single$type, expected$type)) {
    stop("Filtering differs for ", key, call. = FALSE)
  }
  result <- aenmd::annotate_nmd(single, rettype = "gr")
  if (!identical(annotation_rows(result), annotation_rows(annotated[annotated$key == key]))) {
    stop("Annotations differ for ", key, call. = FALSE)
  }
  if (index %% 100L == 0L) {
    message(index, " / ", length(variants), " variants matched")
  }
}
message("All 1,000 filtering decisions and all 142 variant–transcript annotations matched.")

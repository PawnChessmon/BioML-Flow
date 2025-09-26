process CUSTOM_FILTERING {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-dplyr r-matrixstats"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(normalized_counts)

    output:
    tuple val(meta), path("*.filtered.tsv"), emit: filtered_counts
    path "versions.yml"                    , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(dplyr)
    library(matrixStats)

    # Read normalized data
    normalized_data <- read.table("${normalized_counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Filter low-expressed genes (CPM > 1 in at least 2 samples)
    cpm_threshold <- 1
    min_samples <- 2

    # Convert to CPM for filtering
    cpm_data <- 2^(normalized_data) - 1  # Convert back from log2
    keep_genes <- rowSums(cpm_data > cpm_threshold) >= min_samples

    # Filter data
    filtered_data <- normalized_data[keep_genes, ]

    # Remove genes with zero variance
    gene_variances <- rowVars(as.matrix(filtered_data))
    keep_genes_var <- gene_variances > 0
    filtered_data <- filtered_data[keep_genes_var, ]

    # Write filtered data
    write.table(filtered_data,
                file = "${prefix}.filtered.tsv",
                sep = "\t",
                quote = FALSE,
                col.names = NA)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    dplyr: ", packageVersion("dplyr")),
          paste0("    matrixStats: ", packageVersion("matrixStats"))),
        "versions.yml")
    """
}
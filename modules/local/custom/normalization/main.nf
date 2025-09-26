process CUSTOM_NORMALIZATION {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-dplyr r-tidyr"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(counts)

    output:
    tuple val(meta), path("*.normalized.tsv"), emit: normalized_counts
    path "versions.yml"                      , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(dplyr)
    library(tidyr)

    # Read counts data
    counts_data <- read.table("${counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Perform CPM normalization
    cpm_normalized <- apply(counts_data, 2, function(x) {
        x * 1e6 / sum(x)
    })

    # Apply log2 transformation after adding pseudocount
    log2_cpm <- log2(cpm_normalized + 1)

    # Write normalized data
    write.table(log2_cpm,
                file = "${prefix}.normalized.tsv",
                sep = "\t",
                quote = FALSE,
                col.names = NA)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    dplyr: ", packageVersion("dplyr")),
          paste0("    tidyr: ", packageVersion("tidyr"))),
        "versions.yml")
    """
}
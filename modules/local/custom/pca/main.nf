process CUSTOM_PCA {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-ggplot2 r-factominer r-dplyr"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(filtered_counts)

    output:
    tuple val(meta), path("*.pca_results.tsv"), emit: pca_results
    tuple val(meta), path("*.pca_plot.png")   , emit: pca_plot
    path "versions.yml"                       , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(ggplot2)
    library(FactoMineR)
    library(dplyr)

    # Read filtered data
    data <- read.table("${filtered_counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Transpose for PCA (samples as rows, genes as columns)
    data_t <- t(data)

    # Perform PCA
    pca_result <- PCA(data_t, scale.unit = TRUE, ncp = 5, graph = FALSE)

    # Extract PCA coordinates
    pca_coords <- as.data.frame(pca_result$ind$coord)
    pca_coords$Sample <- rownames(pca_coords)

    # Write PCA results
    write.table(pca_coords,
                file = "${prefix}.pca_results.tsv",
                sep = "\t",
                quote = FALSE,
                row.names = FALSE)

    # Create PCA plot
    pca_plot <- ggplot(pca_coords, aes(x = Dim.1, y = Dim.2, label = Sample)) +
        geom_point(size = 3) +
        geom_text(vjust = -1, hjust = 1) +
        theme_minimal() +
        labs(title = "PCA Plot",
             x = paste0("PC1 (", round(pca_result$eig[1,2], 1), "%)"),
             y = paste0("PC2 (", round(pca_result$eig[2,2], 1), "%)"))

    ggsave("${prefix}.pca_plot.png", pca_plot, width = 8, height = 6, dpi = 300)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    ggplot2: ", packageVersion("ggplot2")),
          paste0("    FactoMineR: ", packageVersion("FactoMineR")),
          paste0("    dplyr: ", packageVersion("dplyr"))),
        "versions.yml")
    """
}
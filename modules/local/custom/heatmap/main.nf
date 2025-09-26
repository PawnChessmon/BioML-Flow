process CUSTOM_HEATMAP {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-pheatmap r-viridis"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(filtered_counts)

    output:
    tuple val(meta), path("*.heatmap.png"), emit: heatmap
    path "versions.yml"                   , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(pheatmap)
    library(viridis)

    # Read filtered data
    data <- read.table("${filtered_counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Select top variable genes for heatmap (top 100)
    gene_vars <- apply(data, 1, var)
    top_genes <- names(sort(gene_vars, decreasing = TRUE))[1:min(100, nrow(data))]

    # Subset data to top variable genes
    heatmap_data <- data[top_genes, ]

    # Scale data by row (genes)
    heatmap_data_scaled <- t(scale(t(heatmap_data)))

    # Create heatmap
    png("${prefix}.heatmap.png", width = 10, height = 8, units = "in", res = 300)
    pheatmap(heatmap_data_scaled,
             color = viridis(100),
             show_rownames = FALSE,
             show_colnames = TRUE,
             main = "Top 100 Variable Genes Heatmap",
             fontsize_col = 8,
             angle_col = 45,
             cluster_rows = TRUE,
             cluster_cols = TRUE)
    dev.off()

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    pheatmap: ", packageVersion("pheatmap")),
          paste0("    viridis: ", packageVersion("viridis"))),
        "versions.yml")
    """
}
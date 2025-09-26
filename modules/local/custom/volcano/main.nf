process CUSTOM_VOLCANO_PLOT {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-ggplot2 r-dplyr"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(filtered_counts)

    output:
    tuple val(meta), path("*.volcano_plot.png"), emit: volcano_plot
    path "versions.yml"                         , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(ggplot2)
    library(dplyr)

    # Read filtered data
    data <- read.table("${filtered_counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Simulate differential expression results for volcano plot
    # In a real scenario, this would come from DESeq2 or similar
    set.seed(42)
    genes <- rownames(data)
    n_genes <- length(genes)

    # Generate simulated log2 fold changes and p-values
    log2fc <- rnorm(n_genes, 0, 2)
    pvalues <- runif(n_genes, 0, 1)

    # Adjust p-values
    padj <- p.adjust(pvalues, method = "BH")

    # Create volcano plot data
    volcano_data <- data.frame(
        gene = genes,
        log2FoldChange = log2fc,
        pvalue = pvalues,
        padj = padj
    )

    # Define significance thresholds
    pvalue_threshold <- 0.05
    log2fc_threshold <- 1

    # Create volcano plot
    volcano_plot <- ggplot(volcano_data, aes(x = log2FoldChange, y = -log10(pvalue))) +
        geom_point(aes(color = (abs(log2FoldChange) > log2fc_threshold & padj < pvalue_threshold)),
                   alpha = 0.6, size = 2) +
        scale_color_manual(values = c("gray", "red"),
                          labels = c("Not significant", "Significant")) +
        theme_minimal() +
        labs(title = "Volcano Plot",
             x = "Log2 Fold Change",
             y = "-Log10 P-value",
             color = "Significance") +
        geom_vline(xintercept = c(-log2fc_threshold, log2fc_threshold),
                   linetype = "dashed", color = "blue") +
        geom_hline(yintercept = -log10(pvalue_threshold),
                   linetype = "dashed", color = "blue") +
        theme(legend.position = "bottom")

    ggsave("${prefix}.volcano_plot.png", volcano_plot, width = 8, height = 6, dpi = 300)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    ggplot2: ", packageVersion("ggplot2")),
          paste0("    dplyr: ", packageVersion("dplyr"))),
        "versions.yml")
    """
}
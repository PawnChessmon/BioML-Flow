process CUSTOM_BOXPLOT {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-ggplot2 r-dplyr r-tidyr"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(filtered_counts)

    output:
    tuple val(meta), path("*.boxplot.png"), emit: boxplot
    path "versions.yml"                    , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env Rscript

    library(ggplot2)
    library(dplyr)
    library(tidyr)

    # Read filtered data
    data <- read.table("${filtered_counts}", header = TRUE, row.names = 1, check.names = FALSE)

    # Select top 20 most variable genes for boxplot
    gene_vars <- apply(data, 1, var)
    top_genes <- names(sort(gene_vars, decreasing = TRUE))[1:20]

    # Subset data to top variable genes
    plot_data <- data[top_genes, ]

    # Convert to long format for plotting
    plot_data_long <- as.data.frame(t(plot_data))
    plot_data_long$sample <- rownames(plot_data_long)
    plot_data_long <- pivot_longer(plot_data_long,
                                   cols = -sample,
                                   names_to = "gene",
                                   values_to = "expression")

    # Create boxplot
    boxplot <- ggplot(plot_data_long, aes(x = gene, y = expression, fill = gene)) +
        geom_boxplot() +
        theme_minimal() +
        labs(title = "Expression Distribution of Top 20 Variable Genes",
             x = "Gene",
             y = "Normalized Expression") +
        theme(axis.text.x = element_text(angle = 45, hjust = 1),
              legend.position = "none") +
        scale_fill_viridis_d()

    ggsave("${prefix}.boxplot.png", boxplot, width = 12, height = 8, dpi = 300)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    ggplot2: ", packageVersion("ggplot2")),
          paste0("    dplyr: ", packageVersion("dplyr")),
          paste0("    tidyr: ", packageVersion("tidyr"))),
        "versions.yml")
    """
}
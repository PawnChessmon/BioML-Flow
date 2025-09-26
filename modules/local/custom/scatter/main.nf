process CUSTOM_SCATTER_PLOT {
    tag "$meta.id"
    label 'process_medium'

    conda "r-base=4.1.0 r-ggplot2 r-dplyr"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/r-base:4.1.0' :
        'biocontainers/r-base:4.1.0' }"

    input:
    tuple val(meta), path(pca_results)
    tuple val(meta), path(predictions)

    output:
    tuple val(meta), path("*.scatter_plot.png"), emit: scatter_plot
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

    # Read PCA results
    pca_data <- read.table("${pca_results}", header = TRUE, sep = "\t", check.names = FALSE)

    # Read predictions
    pred_data <- read.table("${predictions}", header = TRUE, sep = "\t", check.names = FALSE)

    # Merge data
    merged_data <- merge(pca_data, pred_data, by.x = "Sample", by.y = "sample")

    # Create scatter plot of PCA coordinates colored by predictions
    scatter_plot <- ggplot(merged_data, aes(x = Dim.1, y = Dim.2, color = factor(predicted_class))) +
        geom_point(size = 3, alpha = 0.7) +
        theme_minimal() +
        labs(title = "PCA Plot Colored by Predictions",
             x = "Principal Component 1",
             y = "Principal Component 2",
             color = "Predicted Class") +
        scale_color_viridis_d() +
        theme(legend.position = "bottom")

    ggsave("${prefix}.scatter_plot.png", scatter_plot, width = 8, height = 6, dpi = 300)

    # Create confidence vs PCA plot
    confidence_plot <- ggplot(merged_data, aes(x = Dim.1, y = confidence, color = factor(predicted_class))) +
        geom_point(size = 3, alpha = 0.7) +
        theme_minimal() +
        labs(title = "Prediction Confidence vs PC1",
             x = "Principal Component 1",
             y = "Prediction Confidence",
             color = "Predicted Class") +
        scale_color_viridis_d() +
        theme(legend.position = "bottom")

    ggsave("${prefix}.confidence_plot.png", confidence_plot, width = 8, height = 6, dpi = 300)

    # Version information
    writeLines(
        c("\\"${task.process}\\":",
          paste0("    R: ", paste0(R.Version()[c("major", "minor")], collapse = ".")),
          paste0("    ggplot2: ", packageVersion("ggplot2")),
          paste0("    dplyr: ", packageVersion("dplyr"))),
        "versions.yml")
    """
}
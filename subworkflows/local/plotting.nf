/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { CUSTOM_VOLCANO_PLOT    } from '../../modules/local/custom/volcano/main'
include { CUSTOM_BOXPLOT         } from '../../modules/local/custom/boxplot/main'
include { CUSTOM_SCATTER_PLOT    } from '../../modules/local/custom/scatter/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PLOTTING {

    take:
    ch_filtered_counts  // channel: filtered and normalized counts from preprocessing
    ch_pca_results      // channel: PCA results from dimensionality reduction
    ch_predictions      // channel: predictions from deep learning

    main:

    ch_versions = Channel.empty()

    //
    // Create volcano plot from differential expression
    //
    CUSTOM_VOLCANO_PLOT (
        ch_filtered_counts
    )
    ch_versions = ch_versions.mix(CUSTOM_VOLCANO_PLOT.out.versions.first())

    //
    // Create box plots for gene expression
    //
    CUSTOM_BOXPLOT (
        ch_filtered_counts
    )
    ch_versions = ch_versions.mix(CUSTOM_BOXPLOT.out.versions.first())

    //
    // Create scatter plots for predictions vs actual
    //
    CUSTOM_SCATTER_PLOT (
        ch_pca_results,
        ch_predictions
    )
    ch_versions = ch_versions.mix(CUSTOM_SCATTER_PLOT.out.versions.first())

    emit:
    volcano_plot    = CUSTOM_VOLCANO_PLOT.out.volcano_plot    // channel: volcano plot
    boxplot         = CUSTOM_BOXPLOT.out.boxplot              // channel: box plots
    scatter_plot    = CUSTOM_SCATTER_PLOT.out.scatter_plot    // channel: scatter plots
    versions        = ch_versions                             // channel: software versions
}
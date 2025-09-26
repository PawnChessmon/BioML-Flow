/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { CUSTOM_PCA             } from '../../modules/local/custom/pca/main'
include { CUSTOM_HEATMAP         } from '../../modules/local/custom/heatmap/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow DIMENSIONALITY_REDUCTION {

    take:
    ch_filtered_counts  // channel: filtered and normalized counts from preprocessing

    main:

    ch_versions = Channel.empty()

    //
    // Perform PCA analysis
    //
    CUSTOM_PCA (
        ch_filtered_counts
    )
    ch_versions = ch_versions.mix(CUSTOM_PCA.out.versions.first())

    //
    // Generate heatmap
    //
    CUSTOM_HEATMAP (
        ch_filtered_counts
    )
    ch_versions = ch_versions.mix(CUSTOM_HEATMAP.out.versions.first())

    emit:
    pca_results = CUSTOM_PCA.out.pca_results        // channel: PCA results
    pca_plot    = CUSTOM_PCA.out.pca_plot          // channel: PCA plot
    heatmap     = CUSTOM_HEATMAP.out.heatmap        // channel: heatmap plot
    versions    = ch_versions                       // channel: software versions
}
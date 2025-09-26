/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { RSEM_PREPREFERENCE     } from '../../modules/nf-core/rsem/preparereference/main'
include { RSEM_CALCULATEEXPRESSION } from '../../modules/nf-core/rsem/calculateexpression/main'
include { DESEQ2_DIFFERENTIAL    } from '../../modules/nf-core/deseq2/differential/main'
include { CUSTOM_NORMALIZATION   } from '../../modules/local/custom/normalization/main'
include { CUSTOM_FILTERING       } from '../../modules/local/custom/filtering/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PREPROCESSING {

    take:
    ch_samplesheet  // channel: samplesheet read in from --input
    ch_fasta        // channel: reference genome FASTA
    ch_gtf          // channel: reference genome GTF

    main:

    ch_versions = Channel.empty()

    //
    // Prepare reference for RSEM
    //
    RSEM_PREPREFERENCE (
        ch_fasta,
        ch_gtf
    )
    ch_versions = ch_versions.mix(RSEM_PREPREFERENCE.out.versions.first())

    //
    // Calculate expression using RSEM
    //
    RSEM_CALCULATEEXPRESSION (
        ch_samplesheet,
        RSEM_PREPREFERENCE.out.index
    )
    ch_versions = ch_versions.mix(RSEM_CALCULATEEXPRESSION.out.versions.first())

    //
    // Perform differential expression analysis
    //
    DESEQ2_DIFFERENTIAL (
        RSEM_CALCULATEEXPRESSION.out.counts,
        []
    )
    ch_versions = ch_versions.mix(DESEQ2_DIFFERENTIAL.out.versions.first())

    //
    // Apply custom normalization
    //
    CUSTOM_NORMALIZATION (
        DESEQ2_DIFFERENTIAL.out.results
    )
    ch_versions = ch_versions.mix(CUSTOM_NORMALIZATION.out.versions.first())

    //
    // Apply filtering
    //
    CUSTOM_FILTERING (
        CUSTOM_NORMALIZATION.out.normalized_counts
    )
    ch_versions = ch_versions.mix(CUSTOM_FILTERING.out.versions.first())

    emit:
    filtered_counts = CUSTOM_FILTERING.out.filtered_counts  // channel: filtered and normalized counts
    versions = ch_versions                                  // channel: software versions
}
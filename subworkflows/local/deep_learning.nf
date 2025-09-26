/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { PYTORCH_TRAIN          } from '../../modules/local/pytorch/train/main'
include { PYTORCH_EVALUATE       } from '../../modules/local/pytorch/evaluate/main'
include { PYTORCH_PREDICT         } from '../../modules/local/pytorch/predict/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow DEEP_LEARNING {

    take:
    ch_filtered_counts  // channel: filtered and normalized counts from preprocessing
    ch_labels           // channel: sample labels for supervised learning

    main:

    ch_versions = Channel.empty()

    //
    // Train PyTorch model
    //
    PYTORCH_TRAIN (
        ch_filtered_counts,
        ch_labels
    )
    ch_versions = ch_versions.mix(PYTORCH_TRAIN.out.versions.first())

    //
    // Evaluate model performance
    //
    PYTORCH_EVALUATE (
        PYTORCH_TRAIN.out.model,
        ch_filtered_counts,
        ch_labels
    )
    ch_versions = ch_versions.mix(PYTORCH_EVALUATE.out.versions.first())

    //
    // Make predictions
    //
    PYTORCH_PREDICT (
        PYTORCH_TRAIN.out.model,
        ch_filtered_counts
    )
    ch_versions = ch_versions.mix(PYTORCH_PREDICT.out.versions.first())

    emit:
    model           = PYTORCH_TRAIN.out.model           // channel: trained model
    training_history = PYTORCH_TRAIN.out.history        // channel: training metrics
    evaluation_results = PYTORCH_EVALUATE.out.results   // channel: evaluation metrics
    predictions     = PYTORCH_PREDICT.out.predictions   // channel: model predictions
    versions        = ch_versions                       // channel: software versions
}
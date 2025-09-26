process PYTORCH_EVALUATE {
    tag "$meta.id"
    label 'process_medium'

    conda "pytorch=1.12.0 python=3.9 numpy pandas scikit-learn matplotlib seaborn"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/pytorch:1.12.0' :
        'biocontainers/pytorch:1.12.0' }"

    input:
    tuple val(meta), path(model)
    tuple val(meta), path(test_counts)
    tuple val(meta), path(test_labels)

    output:
    tuple val(meta), path("*.evaluation.tsv"), emit: results
    tuple val(meta), path("*.confusion_matrix.png"), emit: confusion_matrix
    path "versions.yml"                        , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env python3

    import torch
    import torch.nn as nn
    import pandas as pd
    import numpy as np
    from sklearn.metrics import (
        accuracy_score, precision_recall_fscore_support,
        confusion_matrix, classification_report, roc_auc_score
    )
    from sklearn.preprocessing import LabelEncoder, label_binarize
    import matplotlib.pyplot as plt
    import seaborn as sns
    import os

    # Set random seed for reproducibility
    torch.manual_seed(42)

    # Read data
    test_counts_df = pd.read_csv("${test_counts}", sep="\t", index_col=0)
    test_labels_df = pd.read_csv("${test_labels}", sep="\t", index_col=0)

    # Prepare data
    X_test = test_counts_df.T.values.astype(np.float32)
    y_test = test_labels_df.iloc[:, 0].values

    # Encode labels
    label_encoder = LabelEncoder()
    y_test_encoded = label_encoder.fit_transform(y_test)

    # Convert to tensors
    X_test_tensor = torch.tensor(X_test)
    y_test_tensor = torch.tensor(y_test_encoded, dtype=torch.long)

    # Load model
    input_dim = X_test.shape[1]
    num_classes = len(np.unique(y_test_encoded))

    class GeneExpressionClassifier(nn.Module):
        def __init__(self, input_dim, hidden_dim=128, num_classes=num_classes):
            super(GeneExpressionClassifier, self).__init__()
            self.network = nn.Sequential(
                nn.Linear(input_dim, hidden_dim),
                nn.ReLU(),
                nn.Dropout(0.3),
                nn.Linear(hidden_dim, hidden_dim // 2),
                nn.ReLU(),
                nn.Dropout(0.2),
                nn.Linear(hidden_dim // 2, num_classes)
            )

        def forward(self, x):
            return self.network(x)

    model = GeneExpressionClassifier(input_dim)
    model.load_state_dict(torch.load("${model}"))
    model.eval()

    # Make predictions
    with torch.no_grad():
        test_outputs = model(X_test_tensor)
        test_probabilities = torch.softmax(test_outputs, dim=1)
        test_predictions = torch.argmax(test_outputs, dim=1)

    # Calculate metrics
    accuracy = accuracy_score(y_test_encoded, test_predictions.numpy())
    precision, recall, f1, _ = precision_recall_fscore_support(
        y_test_encoded, test_predictions.numpy(), average='weighted'
    )

    # Try to calculate AUC if binary classification
    try:
        if num_classes == 2:
            auc = roc_auc_score(y_test_encoded, test_probabilities[:, 1].numpy())
        else:
            auc = roc_auc_score(
                label_binarize(y_test_encoded, classes=range(num_classes)),
                test_probabilities.numpy(),
                multi_class='ovr'
            )
    except:
        auc = None

    # Create evaluation results
    evaluation_results = {
        'accuracy': accuracy,
        'precision': precision,
        'recall': recall,
        'f1_score': f1,
        'auc': auc if auc is not None else 'N/A'
    }

    # Save evaluation results
    results_df = pd.DataFrame([evaluation_results])
    results_df.to_csv("${prefix}.evaluation.tsv", sep="\t", index=False)

    # Create confusion matrix plot
    plt.figure(figsize=(10, 8))
    cm = confusion_matrix(y_test_encoded, test_predictions.numpy())
    sns.heatmap(cm, annot=True, fmt='d', cmap='Blues',
                xticklabels=label_encoder.classes_,
                yticklabels=label_encoder.classes_)
    plt.title('Confusion Matrix')
    plt.ylabel('True Label')
    plt.xlabel('Predicted Label')
    plt.tight_layout()
    plt.savefig("${prefix}.confusion_matrix.png", dpi=300, bbox_inches='tight')
    plt.close()

    # Version information
    with open("versions.yml", "w") as f:
        f.write('\\"${task.process}\\":\\n')
        f.write(f'    python: {os.sys.version.split()[0]}\\n')
        f.write(f'    pytorch: {torch.__version__}\\n')
        f.write(f'    numpy: {np.__version__}\\n')
        f.write(f'    pandas: {pd.__version__}\\n')
        f.write(f'    scikit-learn: {sklearn.__version__}\\n')
        f.write(f'    matplotlib: {matplotlib.__version__}\\n')
        f.write(f'    seaborn: {sns.__version__}\\n')
    """
}
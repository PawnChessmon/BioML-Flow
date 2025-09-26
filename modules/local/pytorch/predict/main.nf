process PYTORCH_PREDICT {
    tag "$meta.id"
    label 'process_medium'

    conda "pytorch=1.12.0 python=3.9 numpy pandas"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/pytorch:1.12.0' :
        'biocontainers/pytorch:1.12.0' }"

    input:
    tuple val(meta), path(model)
    tuple val(meta), path(test_counts)

    output:
    tuple val(meta), path("*.predictions.tsv"), emit: predictions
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
    from sklearn.preprocessing import LabelEncoder
    import os

    # Set random seed for reproducibility
    torch.manual_seed(42)

    # Read test data
    test_counts_df = pd.read_csv("${test_counts}", sep="\t", index_col=0)

    # Prepare data
    X_test = test_counts_df.T.values.astype(np.float32)

    # Convert to tensor
    X_test_tensor = torch.tensor(X_test)

    # Load model
    input_dim = X_test.shape[1]

    class GeneExpressionClassifier(nn.Module):
        def __init__(self, input_dim, hidden_dim=128, num_classes=2):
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

    # Try to load model with different numbers of classes
    model_loaded = False
    for num_classes in [2, 3, 4, 5]:
        try:
            model = GeneExpressionClassifier(input_dim, num_classes=num_classes)
            model.load_state_dict(torch.load("${model}"))
            model_loaded = True
            break
        except:
            continue

    if not model_loaded:
        # Fallback: create model and load state dict
        model = GeneExpressionClassifier(input_dim)
        model.load_state_dict(torch.load("${model}"))

    model.eval()

    # Make predictions
    with torch.no_grad():
        test_outputs = model(X_test_tensor)
        test_probabilities = torch.softmax(test_outputs, dim=1)
        test_predictions = torch.argmax(test_outputs, dim=1)

    # Create predictions dataframe
    sample_names = test_counts_df.columns
    predictions_df = pd.DataFrame({
        'sample': sample_names,
        'predicted_class': test_predictions.numpy(),
        'confidence': torch.max(test_probabilities, dim=1)[0].numpy()
    })

    # Add probability columns for each class
    for i in range(test_probabilities.shape[1]):
        predictions_df[f'prob_class_{i}'] = test_probabilities[:, i].numpy()

    # Save predictions
    predictions_df.to_csv("${prefix}.predictions.tsv", sep="\t", index=False)

    # Version information
    with open("versions.yml", "w") as f:
        f.write('\\"${task.process}\\":\\n')
        f.write(f'    python: {os.sys.version.split()[0]}\\n')
        f.write(f'    pytorch: {torch.__version__}\\n')
        f.write(f'    numpy: {np.__version__}\\n')
        f.write(f'    pandas: {pd.__version__}\\n')
    """
}
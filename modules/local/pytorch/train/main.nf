process PYTORCH_TRAIN {
    tag "$meta.id"
    label 'process_high'

    conda "pytorch=1.12.0 python=3.9 numpy pandas scikit-learn"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/pytorch:1.12.0' :
        'biocontainers/pytorch:1.12.0' }"

    input:
    tuple val(meta), path(filtered_counts)
    tuple val(meta), path(labels)

    output:
    tuple val(meta), path("*.model.pt")     , emit: model
    tuple val(meta), path("*.history.tsv")  , emit: history
    path "versions.yml"                     , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env python3

    import torch
    import torch.nn as nn
    import torch.optim as optim
    import pandas as pd
    import numpy as np
    from sklearn.preprocessing import LabelEncoder
    from sklearn.model_selection import train_test_split
    from sklearn.metrics import accuracy_score, precision_recall_fscore_support
    import os

    # Set random seed for reproducibility
    torch.manual_seed(42)

    # Read data
    counts_df = pd.read_csv("${filtered_counts}", sep="\t", index_col=0)
    labels_df = pd.read_csv("${labels}", sep="\t", index_col=0)

    # Prepare data
    X = counts_df.T.values.astype(np.float32)  # Transpose to have samples as rows
    y = labels_df.iloc[:, 0].values  # Assuming first column contains labels

    # Encode labels
    label_encoder = LabelEncoder()
    y_encoded = label_encoder.fit_transform(y)

    # Split data
    X_train, X_val, y_train, y_val = train_test_split(
        X, y_encoded, test_size=0.2, random_state=42, stratify=y_encoded
    )

    # Convert to tensors
    X_train_tensor = torch.tensor(X_train)
    y_train_tensor = torch.tensor(y_train, dtype=torch.long)
    X_val_tensor = torch.tensor(X_val)
    y_val_tensor = torch.tensor(y_val, dtype=torch.long)

    # Define neural network
    class GeneExpressionClassifier(nn.Module):
        def __init__(self, input_dim, hidden_dim=128, num_classes=len(np.unique(y_encoded))):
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

    # Initialize model
    input_dim = X.shape[1]
    model = GeneExpressionClassifier(input_dim)
    criterion = nn.CrossEntropyLoss()
    optimizer = optim.Adam(model.parameters(), lr=0.001)

    # Training loop
    num_epochs = 100
    best_val_loss = float('inf')
    patience = 10
    patience_counter = 0

    training_history = []

    for epoch in range(num_epochs):
        model.train()
        optimizer.zero_grad()

        # Forward pass
        outputs = model(X_train_tensor)
        loss = criterion(outputs, y_train_tensor)

        # Backward pass
        loss.backward()
        optimizer.step()

        # Validation
        model.eval()
        with torch.no_grad():
            val_outputs = model(X_val_tensor)
            val_loss = criterion(val_outputs, y_val_tensor)
            val_predictions = torch.argmax(val_outputs, dim=1)
            val_accuracy = accuracy_score(y_val, val_predictions.numpy())

        # Early stopping
        if val_loss < best_val_loss:
            best_val_loss = val_loss
            patience_counter = 0
            torch.save(model.state_dict(), "${prefix}.best_model.pt")
        else:
            patience_counter += 1

        if patience_counter >= patience:
            print(f"Early stopping at epoch {epoch}")
            break

        # Record history
        training_history.append({
            'epoch': epoch + 1,
            'train_loss': loss.item(),
            'val_loss': val_loss.item(),
            'val_accuracy': val_accuracy
        })

        if (epoch + 1) % 10 == 0:
            print(f"Epoch {epoch+1}/{num_epochs}, Train Loss: {loss.item():.4f}, Val Loss: {val_loss.item():.4f}")

    # Save final model
    torch.save(model.state_dict(), "${prefix}.model.pt")

    # Save training history
    history_df = pd.DataFrame(training_history)
    history_df.to_csv("${prefix}.history.tsv", sep="\t", index=False)

    # Version information
    with open("versions.yml", "w") as f:
        f.write('\\"${task.process}\\":\\n')
        f.write(f'    python: {os.sys.version.split()[0]}\\n')
        f.write(f'    pytorch: {torch.__version__}\\n')
        f.write(f'    numpy: {np.__version__}\\n')
        f.write(f'    pandas: {pd.__version__}\\n')
        f.write(f'    scikit-learn: {sklearn.__version__}\\n')
    """
}
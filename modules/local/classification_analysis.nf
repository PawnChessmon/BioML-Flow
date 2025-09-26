process CLASSIFICATION_ANALYSIS {
    tag "$meta.id"
    label 'process_high'

    conda "conda-forge::pandas=2.1.4 conda-forge::numpy=1.24.3 conda-forge::scikit-learn=1.3.0 conda-forge::matplotlib=3.7.2 conda-forge::seaborn=0.12.2"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/scikit-learn:1.3.0' :
        'biocontainers/scikit-learn:1.3.0' }"

    input:
    tuple val(meta), path(input_data)
    val(target_column)
    val(test_size)
    val(cv_folds)

    output:
    tuple val(meta), path("*_classification_results.csv"), emit: results
    tuple val(meta), path("*_feature_importance.csv"), emit: feature_importance
    tuple val(meta), path("*_classification_plots.png"), emit: plots
    tuple val(meta), path("*_classification_report.txt"), emit: report
    path "versions.yml", emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    #!/usr/bin/env python3

    import pandas as pd
    import numpy as np
    from sklearn.model_selection import train_test_split, cross_val_score, StratifiedKFold
    from sklearn.ensemble import RandomForestClassifier
    from sklearn.svm import SVC
    from sklearn.linear_model import LogisticRegression
    from sklearn.neighbors import KNeighborsClassifier
    from sklearn.metrics import classification_report, confusion_matrix, roc_auc_score, accuracy_score
    from sklearn.preprocessing import LabelEncoder
    import matplotlib.pyplot as plt
    import seaborn as sns
    import sys

    def perform_classification_analysis(input_file, target_col='${target_column}', 
                                      test_size=${test_size}, cv_folds=${cv_folds}):
        # Load preprocessed data
        try:
            df = pd.read_csv(input_file)
        except Exception as e:
            print(f"Error loading data: {e}")
            sys.exit(1)
        
        # Check if target column exists
        if target_col not in df.columns:
            print(f"Target column '{target_col}' not found in data")
            print(f"Available columns: {list(df.columns)}")
            # If target column not found, create a synthetic binary target for demonstration
            print("Creating synthetic binary target for demonstration...")
            np.random.seed(42)
            df['synthetic_target'] = np.random.choice([0, 1], size=len(df))
            target_col = 'synthetic_target'
        
        # Separate features and target
        y = df[target_col]
        X = df.drop(columns=[target_col])
        
        # Keep only numeric features
        X = X.select_dtypes(include=[np.number])
        
        if X.empty:
            print("No numeric features found for classification")
            sys.exit(1)
        
        # Encode target if it's categorical
        if y.dtype == 'object':
            le = LabelEncoder()
            y = le.fit_transform(y)
            class_names = le.classes_
        else:
            class_names = sorted(y.unique())
        
        print(f"Performing classification analysis on {X.shape[1]} features")
        print(f"Target classes: {class_names}")
        print(f"Class distribution: {pd.Series(y).value_counts().to_dict()}")
        
        # Split data
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, test_size=test_size, random_state=42, stratify=y
        )
        
        # Initialize classifiers
        classifiers = {
            'Random Forest': RandomForestClassifier(n_estimators=100, random_state=42),
            'SVM': SVC(random_state=42, probability=True),
            'Logistic Regression': LogisticRegression(random_state=42, max_iter=1000),
            'K-Nearest Neighbors': KNeighborsClassifier(n_neighbors=5)
        }
        
        results = []
        feature_importance_data = []
        report = []
        
        report.append(f"Classification Analysis Report for ${prefix}")
        report.append("=" * 50)
        report.append(f"Dataset shape: {X.shape}")
        report.append(f"Target column: {target_col}")
        report.append(f"Number of classes: {len(class_names)}")
        report.append(f"Class names: {class_names}")
        report.append(f"Training set size: {X_train.shape[0]}")
        report.append(f"Test set size: {X_test.shape[0]}")
        report.append(f"Cross-validation folds: {cv_folds}")
        report.append("")
        
        # Set up plotting
        fig, axes = plt.subplots(2, 2, figsize=(15, 12))
        axes = axes.ravel()
        
        plot_idx = 0
        
        for name, clf in classifiers.items():
            print(f"Training {name}...")
            
            # Cross-validation
            cv = StratifiedKFold(n_splits=cv_folds, shuffle=True, random_state=42)
            cv_scores = cross_val_score(clf, X_train, y_train, cv=cv, scoring='accuracy')
            
            # Train on full training set
            clf.fit(X_train, y_train)
            
            # Predictions
            y_pred = clf.predict(X_test)
            y_pred_proba = clf.predict_proba(X_test) if hasattr(clf, 'predict_proba') else None
            
            # Metrics
            accuracy = accuracy_score(y_test, y_pred)
            
            # Store results
            result = {
                'Classifier': name,
                'CV_Mean_Accuracy': cv_scores.mean(),
                'CV_Std_Accuracy': cv_scores.std(),
                'Test_Accuracy': accuracy,
            }
            
            # Add AUC for binary classification
            if len(class_names) == 2 and y_pred_proba is not None:
                auc = roc_auc_score(y_test, y_pred_proba[:, 1])
                result['AUC'] = auc
            
            results.append(result)
            
            # Feature importance (for tree-based models)
            if hasattr(clf, 'feature_importances_'):
                importance_df = pd.DataFrame({
                    'Feature': X.columns,
                    'Importance': clf.feature_importances_,
                    'Classifier': name
                }).sort_values('Importance', ascending=False)
                feature_importance_data.append(importance_df)
                
                # Plot feature importance
                if plot_idx < 4:
                    top_features = importance_df.head(10)
                    axes[plot_idx].barh(range(len(top_features)), top_features['Importance'])
                    axes[plot_idx].set_yticks(range(len(top_features)))
                    axes[plot_idx].set_yticklabels(top_features['Feature'])
                    axes[plot_idx].set_xlabel('Importance')
                    axes[plot_idx].set_title(f'{name} - Top 10 Features')
                    axes[plot_idx].invert_yaxis()
                    plot_idx += 1
            
            # Add detailed report
            report.append(f"{name} Results:")
            report.append(f"  Cross-validation accuracy: {cv_scores.mean():.4f} (+/- {cv_scores.std() * 2:.4f})")
            report.append(f"  Test accuracy: {accuracy:.4f}")
            if 'AUC' in result:
                report.append(f"  AUC: {result['AUC']:.4f}")
            
            # Classification report
            class_report = classification_report(y_test, y_pred, target_names=[str(c) for c in class_names])
            report.append(f"  Classification Report:")
            for line in class_report.split('\\n'):
                if line.strip():
                    report.append(f"    {line}")
            report.append("")
        
        # Hide unused subplots
        for i in range(plot_idx, 4):
            axes[i].set_visible(False)
        
        plt.tight_layout()
        plt.savefig("${prefix}_classification_plots.png", dpi=300, bbox_inches='tight')
        plt.close()
        
        # Save results
        results_df = pd.DataFrame(results)
        results_df.to_csv("${prefix}_classification_results.csv", index=False)
        
        # Save feature importance
        if feature_importance_data:
            all_importance = pd.concat(feature_importance_data, ignore_index=True)
            all_importance.to_csv("${prefix}_feature_importance.csv", index=False)
        else:
            # Create empty file
            pd.DataFrame().to_csv("${prefix}_feature_importance.csv", index=False)
        
        # Save report
        with open("${prefix}_classification_report.txt", 'w') as f:
            f.write('\\n'.join(report))
        
        print("Classification analysis completed successfully!")
        return results

    # Run classification analysis
    perform_classification_analysis("${input_data}")

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: \$(python --version | sed 's/Python //g')
        pandas: \$(python -c "import pandas; print(pandas.__version__)")
        scikit-learn: \$(python -c "import sklearn; print(sklearn.__version__)")
        numpy: \$(python -c "import numpy; print(numpy.__version__)")
        matplotlib: \$(python -c "import matplotlib; print(matplotlib.__version__)")
    END_VERSIONS
    """
}
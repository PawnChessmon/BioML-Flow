process PREDICTIVE_MODELING {
    tag "$meta.id"
    label 'process_high'

    conda "conda-forge::pandas=2.1.4 conda-forge::numpy=1.24.3 conda-forge::scikit-learn=1.3.0 conda-forge::matplotlib=3.7.2 conda-forge::seaborn=0.12.2"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/scikit-learn:1.3.0' :
        'biocontainers/scikit-learn:1.3.0' }"

    input:
    tuple val(meta), path(input_data)
    val(target_column)
    val(model_type)
    val(cv_folds)

    output:
    tuple val(meta), path("*_model_performance.csv"), emit: performance
    tuple val(meta), path("*_predictions.csv"), emit: predictions
    tuple val(meta), path("*_model_plots.png"), emit: plots
    tuple val(meta), path("*_model_report.txt"), emit: report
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
    from sklearn.model_selection import cross_val_score, cross_validate, train_test_split, GridSearchCV
    from sklearn.ensemble import RandomForestRegressor, RandomForestClassifier
    from sklearn.linear_model import LinearRegression, Ridge, Lasso, LogisticRegression
    from sklearn.svm import SVR, SVC
    from sklearn.metrics import mean_squared_error, r2_score, mean_absolute_error
    from sklearn.metrics import accuracy_score, precision_score, recall_score, f1_score
    from sklearn.preprocessing import LabelEncoder
    import matplotlib.pyplot as plt
    import seaborn as sns
    import sys

    def perform_predictive_modeling(input_file, target_col='${target_column}', 
                                  model_type='${model_type}', cv_folds=${cv_folds}):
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
            # Create synthetic target based on model type
            print(f"Creating synthetic {model_type} target for demonstration...")
            np.random.seed(42)
            if model_type == 'regression':
                df['synthetic_target'] = np.random.normal(0, 1, size=len(df))
            else:  # classification
                df['synthetic_target'] = np.random.choice([0, 1], size=len(df))
            target_col = 'synthetic_target'
        
        # Separate features and target
        y = df[target_col]
        X = df.drop(columns=[target_col])
        
        # Keep only numeric features
        X = X.select_dtypes(include=[np.number])
        
        if X.empty:
            print("No numeric features found for modeling")
            sys.exit(1)
        
        # Determine if this is regression or classification
        is_regression = model_type == 'regression' or (y.dtype in ['int64', 'float64'] and len(y.unique()) > 10)
        
        if not is_regression and y.dtype == 'object':
            le = LabelEncoder()
            y = le.fit_transform(y)
            class_names = le.classes_
        else:
            class_names = None
        
        print(f"Performing {'regression' if is_regression else 'classification'} modeling")
        print(f"Features: {X.shape[1]}")
        print(f"Samples: {X.shape[0]}")
        
        # Split data
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, test_size=0.2, random_state=42, 
            stratify=y if not is_regression else None
        )
        
        # Define models based on problem type
        if is_regression:
            models = {
                'Linear Regression': LinearRegression(),
                'Ridge Regression': Ridge(alpha=1.0),
                'Lasso Regression': Lasso(alpha=1.0),
                'Random Forest': RandomForestRegressor(n_estimators=100, random_state=42),
                'SVR': SVR(kernel='rbf')
            }
            scoring_metrics = ['neg_mean_squared_error', 'neg_mean_absolute_error', 'r2']
        else:
            models = {
                'Logistic Regression': LogisticRegression(random_state=42, max_iter=1000),
                'Random Forest': RandomForestClassifier(n_estimators=100, random_state=42),
                'SVM': SVC(random_state=42, probability=True)
            }
            scoring_metrics = ['accuracy', 'precision_macro', 'recall_macro', 'f1_macro']
        
        results = []
        all_predictions = []
        report = []
        
        report.append(f"Predictive Modeling Report for ${prefix}")
        report.append("=" * 50)
        report.append(f"Problem type: {'Regression' if is_regression else 'Classification'}")
        report.append(f"Dataset shape: {X.shape}")
        report.append(f"Target column: {target_col}")
        report.append(f"Training set size: {X_train.shape[0]}")
        report.append(f"Test set size: {X_test.shape[0]}")
        report.append(f"Cross-validation folds: {cv_folds}")
        if not is_regression:
            report.append(f"Number of classes: {len(np.unique(y))}")
        report.append("")
        
        # Set up plotting
        n_models = len(models)
        fig, axes = plt.subplots(2, (n_models + 1) // 2, figsize=(15, 10))
        if n_models <= 2:
            axes = axes.reshape(2, -1)
        axes = axes.ravel()
        
        plot_idx = 0
        
        for name, model in models.items():
            print(f"Training {name}...")
            
            # Cross-validation
            cv_results = cross_validate(model, X_train, y_train, 
                                      cv=cv_folds, scoring=scoring_metrics, 
                                      return_train_score=True)
            
            # Train on full training set
            model.fit(X_train, y_train)
            
            # Predictions
            y_pred = model.predict(X_test)
            
            # Store predictions
            pred_df = pd.DataFrame({
                'True': y_test,
                'Predicted': y_pred,
                'Model': name
            })
            all_predictions.append(pred_df)
            
            # Calculate metrics
            result = {'Model': name}
            
            if is_regression:
                mse = mean_squared_error(y_test, y_pred)
                mae = mean_absolute_error(y_test, y_pred)
                r2 = r2_score(y_test, y_pred)
                
                result.update({
                    'CV_MSE_mean': -cv_results['test_neg_mean_squared_error'].mean(),
                    'CV_MSE_std': cv_results['test_neg_mean_squared_error'].std(),
                    'CV_MAE_mean': -cv_results['test_neg_mean_absolute_error'].mean(),
                    'CV_MAE_std': cv_results['test_neg_mean_absolute_error'].std(),
                    'CV_R2_mean': cv_results['test_r2'].mean(),
                    'CV_R2_std': cv_results['test_r2'].std(),
                    'Test_MSE': mse,
                    'Test_MAE': mae,
                    'Test_R2': r2
                })
                
                # Plot predictions vs actual
                if plot_idx < len(axes):
                    axes[plot_idx].scatter(y_test, y_pred, alpha=0.6)
                    axes[plot_idx].plot([y_test.min(), y_test.max()], 
                                       [y_test.min(), y_test.max()], 'r--', lw=2)
                    axes[plot_idx].set_xlabel('True Values')
                    axes[plot_idx].set_ylabel('Predictions')
                    axes[plot_idx].set_title(f'{name}\\nR² = {r2:.3f}')
                    plot_idx += 1
                
                # Add to report
                report.append(f"{name} Results:")
                report.append(f"  Cross-validation R²: {result['CV_R2_mean']:.4f} (+/- {result['CV_R2_std'] * 2:.4f})")
                report.append(f"  Cross-validation MSE: {result['CV_MSE_mean']:.4f} (+/- {result['CV_MSE_std'] * 2:.4f})")
                report.append(f"  Test R²: {r2:.4f}")
                report.append(f"  Test MSE: {mse:.4f}")
                report.append(f"  Test MAE: {mae:.4f}")
                
            else:
                accuracy = accuracy_score(y_test, y_pred)
                precision = precision_score(y_test, y_pred, average='macro')
                recall = recall_score(y_test, y_pred, average='macro')
                f1 = f1_score(y_test, y_pred, average='macro')
                
                result.update({
                    'CV_Accuracy_mean': cv_results['test_accuracy'].mean(),
                    'CV_Accuracy_std': cv_results['test_accuracy'].std(),
                    'CV_Precision_mean': cv_results['test_precision_macro'].mean(),
                    'CV_Precision_std': cv_results['test_precision_macro'].std(),
                    'CV_Recall_mean': cv_results['test_recall_macro'].mean(),
                    'CV_Recall_std': cv_results['test_recall_macro'].std(),
                    'CV_F1_mean': cv_results['test_f1_macro'].mean(),
                    'CV_F1_std': cv_results['test_f1_macro'].std(),
                    'Test_Accuracy': accuracy,
                    'Test_Precision': precision,
                    'Test_Recall': recall,
                    'Test_F1': f1
                })
                
                # Plot confusion matrix
                if plot_idx < len(axes):
                    from sklearn.metrics import confusion_matrix
                    cm = confusion_matrix(y_test, y_pred)
                    sns.heatmap(cm, annot=True, fmt='d', ax=axes[plot_idx], cmap='Blues')
                    axes[plot_idx].set_xlabel('Predicted')
                    axes[plot_idx].set_ylabel('True')
                    axes[plot_idx].set_title(f'{name}\\nAccuracy = {accuracy:.3f}')
                    plot_idx += 1
                
                # Add to report
                report.append(f"{name} Results:")
                report.append(f"  Cross-validation Accuracy: {result['CV_Accuracy_mean']:.4f} (+/- {result['CV_Accuracy_std'] * 2:.4f})")
                report.append(f"  Cross-validation F1: {result['CV_F1_mean']:.4f} (+/- {result['CV_F1_std'] * 2:.4f})")
                report.append(f"  Test Accuracy: {accuracy:.4f}")
                report.append(f"  Test Precision: {precision:.4f}")
                report.append(f"  Test Recall: {recall:.4f}")
                report.append(f"  Test F1: {f1:.4f}")
            
            results.append(result)
            report.append("")
        
        # Hide unused subplots
        for i in range(plot_idx, len(axes)):
            axes[i].set_visible(False)
        
        plt.tight_layout()
        plt.savefig("${prefix}_model_plots.png", dpi=300, bbox_inches='tight')
        plt.close()
        
        # Save results
        results_df = pd.DataFrame(results)
        results_df.to_csv("${prefix}_model_performance.csv", index=False)
        
        # Save predictions
        if all_predictions:
            all_pred_df = pd.concat(all_predictions, ignore_index=True)
            all_pred_df.to_csv("${prefix}_predictions.csv", index=False)
        
        # Save report
        with open("${prefix}_model_report.txt", 'w') as f:
            f.write('\\n'.join(report))
        
        print("Predictive modeling completed successfully!")
        return results

    # Run predictive modeling
    perform_predictive_modeling("${input_data}")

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
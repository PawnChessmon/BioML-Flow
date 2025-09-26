process DATA_PREPROCESSING {
    tag "$meta.id"
    label 'process_medium'

    conda "conda-forge::pandas=2.1.4 conda-forge::numpy=1.24.3 conda-forge::scikit-learn=1.3.0"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/pandas:2.1.4' :
        'biocontainers/pandas:2.1.4' }"

    input:
    tuple val(meta), path(input_data)
    val(missing_strategy)
    val(scaling_method)

    output:
    tuple val(meta), path("*_preprocessed.csv"), emit: preprocessed_data
    tuple val(meta), path("*_preprocessing_report.txt"), emit: report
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
    from sklearn.preprocessing import StandardScaler, MinMaxScaler, RobustScaler
    from sklearn.impute import SimpleImputer, KNNImputer
    import sys

    def preprocess_data(input_file, missing_strategy='${missing_strategy}', scaling_method='${scaling_method}'):
        # Load data
        try:
            if input_file.endswith('.csv'):
                df = pd.read_csv(input_file)
            elif input_file.endswith('.tsv') or input_file.endswith('.txt'):
                df = pd.read_csv(input_file, sep='\\t')
            else:
                df = pd.read_csv(input_file)
        except Exception as e:
            print(f"Error loading data: {e}")
            sys.exit(1)
        
        print(f"Original data shape: {df.shape}")
        
        # Separate numeric and categorical columns
        numeric_cols = df.select_dtypes(include=[np.number]).columns.tolist()
        categorical_cols = df.select_dtypes(include=['object']).columns.tolist()
        
        report = []
        report.append(f"Data Preprocessing Report for ${prefix}")
        report.append("=" * 50)
        report.append(f"Original shape: {df.shape}")
        report.append(f"Numeric columns: {len(numeric_cols)}")
        report.append(f"Categorical columns: {len(categorical_cols)}")
        report.append(f"Missing values before preprocessing: {df.isnull().sum().sum()}")
        
        # Handle missing values for numeric data
        if len(numeric_cols) > 0 and df[numeric_cols].isnull().any().any():
            if missing_strategy == 'mean':
                imputer = SimpleImputer(strategy='mean')
            elif missing_strategy == 'median':
                imputer = SimpleImputer(strategy='median')
            elif missing_strategy == 'knn':
                imputer = KNNImputer(n_neighbors=5)
            else:
                imputer = SimpleImputer(strategy='mean')
            
            df[numeric_cols] = imputer.fit_transform(df[numeric_cols])
            report.append(f"Missing value imputation: {missing_strategy}")
        
        # Handle categorical missing values
        if len(categorical_cols) > 0 and df[categorical_cols].isnull().any().any():
            df[categorical_cols] = df[categorical_cols].fillna('Unknown')
        
        # Scale numeric features
        if len(numeric_cols) > 0:
            if scaling_method == 'standard':
                scaler = StandardScaler()
            elif scaling_method == 'minmax':
                scaler = MinMaxScaler()
            elif scaling_method == 'robust':
                scaler = RobustScaler()
            else:
                scaler = StandardScaler()
            
            df[numeric_cols] = scaler.fit_transform(df[numeric_cols])
            report.append(f"Scaling method: {scaling_method}")
        
        report.append(f"Final shape: {df.shape}")
        report.append(f"Missing values after preprocessing: {df.isnull().sum().sum()}")
        
        # Save preprocessed data
        output_file = "${prefix}_preprocessed.csv"
        df.to_csv(output_file, index=False)
        
        # Save report
        report_file = "${prefix}_preprocessing_report.txt"
        with open(report_file, 'w') as f:
            f.write('\\n'.join(report))
        
        print("Preprocessing completed successfully!")
        return df

    # Run preprocessing
    preprocess_data("${input_data}")

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: \$(python --version | sed 's/Python //g')
        pandas: \$(python -c "import pandas; print(pandas.__version__)")
        scikit-learn: \$(python -c "import sklearn; print(sklearn.__version__)")
        numpy: \$(python -c "import numpy; print(numpy.__version__)")
    END_VERSIONS
    """
}
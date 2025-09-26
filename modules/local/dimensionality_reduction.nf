process DIMENSIONALITY_REDUCTION {
    tag "$meta.id"
    label 'process_medium'

    conda "conda-forge::pandas=2.1.4 conda-forge::numpy=1.24.3 conda-forge::scikit-learn=1.3.0 conda-forge::matplotlib=3.7.2 conda-forge::seaborn=0.12.2 conda-forge::umap-learn=0.5.4"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/scikit-learn:1.3.0' :
        'biocontainers/scikit-learn:1.3.0' }"

    input:
    tuple val(meta), path(input_data)
    val(methods)
    val(n_components)

    output:
    tuple val(meta), path("*_pca_results.csv"), optional: true, emit: pca_results
    tuple val(meta), path("*_tsne_results.csv"), optional: true, emit: tsne_results
    tuple val(meta), path("*_umap_results.csv"), optional: true, emit: umap_results
    tuple val(meta), path("*_dimred_plots.png"), emit: plots
    tuple val(meta), path("*_dimred_report.txt"), emit: report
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
    from sklearn.decomposition import PCA
    from sklearn.manifold import TSNE
    import matplotlib.pyplot as plt
    import seaborn as sns
    import sys

    # Try to import UMAP, handle if not available
    try:
        import umap
        UMAP_AVAILABLE = True
    except ImportError:
        UMAP_AVAILABLE = False
        print("UMAP not available, skipping UMAP analysis")

    def perform_dimensionality_reduction(input_file, methods='${methods}', n_components=${n_components}):
        # Load preprocessed data
        try:
            df = pd.read_csv(input_file)
        except Exception as e:
            print(f"Error loading data: {e}")
            sys.exit(1)
        
        # Remove non-numeric columns for dimensionality reduction
        numeric_df = df.select_dtypes(include=[np.number])
        
        if numeric_df.empty:
            print("No numeric columns found for dimensionality reduction")
            sys.exit(1)
        
        print(f"Performing dimensionality reduction on {numeric_df.shape[1]} features")
        
        methods_list = methods.split(',')
        results = {}
        report = []
        
        report.append(f"Dimensionality Reduction Report for ${prefix}")
        report.append("=" * 50)
        report.append(f"Input shape: {numeric_df.shape}")
        report.append(f"Target components: {n_components}")
        report.append(f"Methods: {', '.join(methods_list)}")
        report.append("")
        
        # Set up plotting
        n_methods = len([m for m in methods_list if m == 'umap' and UMAP_AVAILABLE or m != 'umap'])
        fig, axes = plt.subplots(1, n_methods, figsize=(5*n_methods, 5))
        if n_methods == 1:
            axes = [axes]
        
        plot_idx = 0
        
        # PCA
        if 'pca' in methods_list:
            print("Performing PCA...")
            pca = PCA(n_components=n_components)
            pca_results = pca.fit_transform(numeric_df)
            
            # Create results dataframe
            pca_df = pd.DataFrame(pca_results, 
                                columns=[f'PC{i+1}' for i in range(n_components)])
            pca_df.to_csv("${prefix}_pca_results.csv", index=False)
            results['pca'] = pca_results
            
            # Add to report
            explained_var = pca.explained_variance_ratio_
            report.append(f"PCA Results:")
            report.append(f"  Explained variance ratio: {explained_var}")
            report.append(f"  Cumulative explained variance: {np.cumsum(explained_var)}")
            report.append("")
            
            # Plot
            if n_components >= 2:
                axes[plot_idx].scatter(pca_results[:, 0], pca_results[:, 1], alpha=0.6)
                axes[plot_idx].set_xlabel(f'PC1 ({explained_var[0]:.2%} variance)')
                axes[plot_idx].set_ylabel(f'PC2 ({explained_var[1]:.2%} variance)')
                axes[plot_idx].set_title('PCA')
                plot_idx += 1
        
        # t-SNE
        if 'tsne' in methods_list:
            print("Performing t-SNE...")
            tsne = TSNE(n_components=min(n_components, 3), random_state=42, perplexity=min(30, numeric_df.shape[0]-1))
            tsne_results = tsne.fit_transform(numeric_df)
            
            # Create results dataframe
            tsne_df = pd.DataFrame(tsne_results, 
                                 columns=[f'tSNE{i+1}' for i in range(tsne_results.shape[1])])
            tsne_df.to_csv("${prefix}_tsne_results.csv", index=False)
            results['tsne'] = tsne_results
            
            report.append(f"t-SNE Results:")
            report.append(f"  Final components: {tsne_results.shape[1]}")
            report.append("")
            
            # Plot
            if tsne_results.shape[1] >= 2:
                axes[plot_idx].scatter(tsne_results[:, 0], tsne_results[:, 1], alpha=0.6)
                axes[plot_idx].set_xlabel('t-SNE 1')
                axes[plot_idx].set_ylabel('t-SNE 2')
                axes[plot_idx].set_title('t-SNE')
                plot_idx += 1
        
        # UMAP
        if 'umap' in methods_list and UMAP_AVAILABLE:
            print("Performing UMAP...")
            umap_reducer = umap.UMAP(n_components=min(n_components, 3), random_state=42)
            umap_results = umap_reducer.fit_transform(numeric_df)
            
            # Create results dataframe
            umap_df = pd.DataFrame(umap_results, 
                                 columns=[f'UMAP{i+1}' for i in range(umap_results.shape[1])])
            umap_df.to_csv("${prefix}_umap_results.csv", index=False)
            results['umap'] = umap_results
            
            report.append(f"UMAP Results:")
            report.append(f"  Final components: {umap_results.shape[1]}")
            report.append("")
            
            # Plot
            if umap_results.shape[1] >= 2:
                axes[plot_idx].scatter(umap_results[:, 0], umap_results[:, 1], alpha=0.6)
                axes[plot_idx].set_xlabel('UMAP 1')
                axes[plot_idx].set_ylabel('UMAP 2')
                axes[plot_idx].set_title('UMAP')
                plot_idx += 1
        
        plt.tight_layout()
        plt.savefig("${prefix}_dimred_plots.png", dpi=300, bbox_inches='tight')
        plt.close()
        
        # Save report
        with open("${prefix}_dimred_report.txt", 'w') as f:
            f.write('\\n'.join(report))
        
        print("Dimensionality reduction completed successfully!")
        return results

    # Run dimensionality reduction
    perform_dimensionality_reduction("${input_data}")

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
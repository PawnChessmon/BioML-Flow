process CLUSTERING_ANALYSIS {
    tag "$meta.id"
    label 'process_medium'

    conda "conda-forge::pandas=2.1.4 conda-forge::numpy=1.24.3 conda-forge::scikit-learn=1.3.0 conda-forge::matplotlib=3.7.2 conda-forge::seaborn=0.12.2"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/scikit-learn:1.3.0' :
        'biocontainers/scikit-learn:1.3.0' }"

    input:
    tuple val(meta), path(input_data)
    val(methods)
    val(n_clusters)

    output:
    tuple val(meta), path("*_clustering_results.csv"), emit: results
    tuple val(meta), path("*_clustering_plots.png"), emit: plots
    tuple val(meta), path("*_clustering_report.txt"), emit: report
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
    from sklearn.cluster import KMeans, AgglomerativeClustering, DBSCAN
    from sklearn.metrics import silhouette_score, adjusted_rand_score, calinski_harabasz_score
    from sklearn.decomposition import PCA
    import matplotlib.pyplot as plt
    import seaborn as sns
    import sys

    def perform_clustering_analysis(input_file, methods='${methods}', n_clusters=${n_clusters}):
        # Load preprocessed data
        try:
            df = pd.read_csv(input_file)
        except Exception as e:
            print(f"Error loading data: {e}")
            sys.exit(1)
        
        # Remove non-numeric columns for clustering
        numeric_df = df.select_dtypes(include=[np.number])
        
        if numeric_df.empty:
            print("No numeric columns found for clustering")
            sys.exit(1)
        
        print(f"Performing clustering analysis on {numeric_df.shape[1]} features")
        
        methods_list = methods.split(',')
        results_dict = {}
        report = []
        
        report.append(f"Clustering Analysis Report for ${prefix}")
        report.append("=" * 50)
        report.append(f"Input shape: {numeric_df.shape}")
        report.append(f"Target clusters: {n_clusters}")
        report.append(f"Methods: {', '.join(methods_list)}")
        report.append("")
        
        # Prepare for visualization - use PCA for 2D plotting
        pca = PCA(n_components=2)
        data_2d = pca.fit_transform(numeric_df)
        
        # Set up plotting
        n_methods = len(methods_list)
        fig, axes = plt.subplots(2, n_methods, figsize=(5*n_methods, 10))
        if n_methods == 1:
            axes = axes.reshape(-1, 1)
        
        plot_col = 0
        
        # K-Means Clustering
        if 'kmeans' in methods_list:
            print("Performing K-Means clustering...")
            
            # Find optimal number of clusters using elbow method
            inertias = []
            silhouette_scores = []
            k_range = range(2, min(11, numeric_df.shape[0]))
            
            for k in k_range:
                kmeans = KMeans(n_clusters=k, random_state=42, n_init=10)
                cluster_labels = kmeans.fit_predict(numeric_df)
                inertias.append(kmeans.inertia_)
                silhouette_scores.append(silhouette_score(numeric_df, cluster_labels))
            
            # Use specified n_clusters for final clustering
            kmeans = KMeans(n_clusters=n_clusters, random_state=42, n_init=10)
            kmeans_labels = kmeans.fit_predict(numeric_df)
            
            results_dict['kmeans_labels'] = kmeans_labels
            
            # Calculate metrics
            silhouette_avg = silhouette_score(numeric_df, kmeans_labels)
            calinski_harabasz = calinski_harabasz_score(numeric_df, kmeans_labels)
            
            report.append(f"K-Means Results:")
            report.append(f"  Silhouette Score: {silhouette_avg:.4f}")
            report.append(f"  Calinski-Harabasz Score: {calinski_harabasz:.4f}")
            report.append(f"  Inertia: {kmeans.inertia_:.4f}")
            report.append("")
            
            # Plot elbow curve
            axes[0, plot_col].plot(k_range, inertias, 'bo-')
            axes[0, plot_col].set_xlabel('Number of Clusters')
            axes[0, plot_col].set_ylabel('Inertia')
            axes[0, plot_col].set_title('K-Means Elbow Method')
            axes[0, plot_col].grid(True)
            
            # Plot clusters in 2D
            scatter = axes[1, plot_col].scatter(data_2d[:, 0], data_2d[:, 1], 
                                              c=kmeans_labels, cmap='viridis', alpha=0.6)
            axes[1, plot_col].set_xlabel(f'PC1 ({pca.explained_variance_ratio_[0]:.2%})')
            axes[1, plot_col].set_ylabel(f'PC2 ({pca.explained_variance_ratio_[1]:.2%})')
            axes[1, plot_col].set_title(f'K-Means Clusters (k={n_clusters})')
            plt.colorbar(scatter, ax=axes[1, plot_col])
            
            plot_col += 1
        
        # Hierarchical Clustering
        if 'hierarchical' in methods_list:
            print("Performing Hierarchical clustering...")
            
            hierarchical = AgglomerativeClustering(n_clusters=n_clusters, linkage='ward')
            hierarchical_labels = hierarchical.fit_predict(numeric_df)
            
            results_dict['hierarchical_labels'] = hierarchical_labels
            
            # Calculate metrics
            silhouette_avg = silhouette_score(numeric_df, hierarchical_labels)
            calinski_harabasz = calinski_harabasz_score(numeric_df, hierarchical_labels)
            
            report.append(f"Hierarchical Clustering Results:")
            report.append(f"  Silhouette Score: {silhouette_avg:.4f}")
            report.append(f"  Calinski-Harabasz Score: {calinski_harabasz:.4f}")
            report.append("")
            
            # Plot dendrogram (simplified)
            axes[0, plot_col].text(0.5, 0.5, 'Hierarchical\\nClustering\\nDendrogram\\n(See report)', 
                                  ha='center', va='center', transform=axes[0, plot_col].transAxes)
            axes[0, plot_col].set_title('Hierarchical Clustering')
            
            # Plot clusters in 2D
            scatter = axes[1, plot_col].scatter(data_2d[:, 0], data_2d[:, 1], 
                                              c=hierarchical_labels, cmap='viridis', alpha=0.6)
            axes[1, plot_col].set_xlabel(f'PC1 ({pca.explained_variance_ratio_[0]:.2%})')
            axes[1, plot_col].set_ylabel(f'PC2 ({pca.explained_variance_ratio_[1]:.2%})')
            axes[1, plot_col].set_title(f'Hierarchical Clusters (k={n_clusters})')
            plt.colorbar(scatter, ax=axes[1, plot_col])
            
            plot_col += 1
        
        # DBSCAN Clustering
        if 'dbscan' in methods_list:
            print("Performing DBSCAN clustering...")
            
            # Try different eps values to find reasonable clustering
            eps_values = [0.1, 0.3, 0.5, 0.7, 1.0]
            best_eps = 0.5
            best_score = -1
            
            for eps in eps_values:
                dbscan = DBSCAN(eps=eps, min_samples=5)
                dbscan_labels = dbscan.fit_predict(numeric_df)
                
                if len(set(dbscan_labels)) > 1:  # More than just noise
                    try:
                        score = silhouette_score(numeric_df, dbscan_labels)
                        if score > best_score:
                            best_score = score
                            best_eps = eps
                    except:
                        continue
            
            # Final DBSCAN with best eps
            dbscan = DBSCAN(eps=best_eps, min_samples=5)
            dbscan_labels = dbscan.fit_predict(numeric_df)
            
            results_dict['dbscan_labels'] = dbscan_labels
            
            n_clusters_dbscan = len(set(dbscan_labels)) - (1 if -1 in dbscan_labels else 0)
            n_noise = list(dbscan_labels).count(-1)
            
            report.append(f"DBSCAN Results:")
            report.append(f"  Optimal eps: {best_eps}")
            report.append(f"  Number of clusters: {n_clusters_dbscan}")
            report.append(f"  Number of noise points: {n_noise}")
            if len(set(dbscan_labels)) > 1:
                silhouette_avg = silhouette_score(numeric_df, dbscan_labels)
                report.append(f"  Silhouette Score: {silhouette_avg:.4f}")
            report.append("")
            
            # Plot parameter search
            axes[0, plot_col].text(0.5, 0.5, f'DBSCAN\\nOptimal eps: {best_eps}\\nClusters: {n_clusters_dbscan}', 
                                  ha='center', va='center', transform=axes[0, plot_col].transAxes)
            axes[0, plot_col].set_title('DBSCAN Parameters')
            
            # Plot clusters in 2D
            scatter = axes[1, plot_col].scatter(data_2d[:, 0], data_2d[:, 1], 
                                              c=dbscan_labels, cmap='viridis', alpha=0.6)
            axes[1, plot_col].set_xlabel(f'PC1 ({pca.explained_variance_ratio_[0]:.2%})')
            axes[1, plot_col].set_ylabel(f'PC2 ({pca.explained_variance_ratio_[1]:.2%})')
            axes[1, plot_col].set_title(f'DBSCAN Clusters (eps={best_eps})')
            plt.colorbar(scatter, ax=axes[1, plot_col])
            
            plot_col += 1
        
        plt.tight_layout()
        plt.savefig("${prefix}_clustering_plots.png", dpi=300, bbox_inches='tight')
        plt.close()
        
        # Create results dataframe
        results_df = pd.DataFrame(results_dict)
        results_df.to_csv("${prefix}_clustering_results.csv", index=False)
        
        # Save report
        with open("${prefix}_clustering_report.txt", 'w') as f:
            f.write('\\n'.join(report))
        
        print("Clustering analysis completed successfully!")
        return results_dict

    # Run clustering analysis
    perform_clustering_analysis("${input_data}")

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
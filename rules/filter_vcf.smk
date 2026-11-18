# =============================================================================
# Stage 7: VCF Filtering + Normalisation
#
# Hard-filter path (default; correct for small cohorts ≤10 WGS samples):
#   SelectVariants (SNPs) → VariantFiltration
#   SelectVariants (INDELs) → VariantFiltration
#   MergeVcfs → bcftools norm (left-align + split multiallelic)
#
# VQSR path: set filtering.method: "vqsr" in config.yaml.
# Requires VQSR training resources and a cohort large enough to train on.
# =============================================================================

FILTER_METHOD = config["filtering"]["method"]


# ---------------------------------------------------------------------------
# Hard filter
# ---------------------------------------------------------------------------
if FILTER_METHOD == "hard":

    # Helper expressions sourced from rules/common.smk
    _SNP_FILTER   = snp_filter_expr(config)
    _INDEL_FILTER = indel_filter_expr(config)

    rule select_snps:
        """Extract SNPs from the joint-genotyped VCF."""
        input:
            vcf="results/vcf/joint/joint_genotyped.vcf.gz",
            tbi="results/vcf/joint/joint_genotyped.vcf.gz.tbi",
            ref=REF,
        output:
            vcf="results/vcf/filtered/snps_raw.vcf.gz",
            tbi="results/vcf/filtered/snps_raw.vcf.gz.tbi",
        params:
            java_opts=config["params"]["gatk_java_opts"],
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/select_snps.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' SelectVariants \
                -R {input.ref} \
                -V {input.vcf} \
                --select-type-to-include SNP \
                -O {output.vcf} \
                2>{log}
            """

    rule filter_snps:
        """Apply GATK hard filters to SNPs (GATK best-practices thresholds)."""
        input:
            vcf="results/vcf/filtered/snps_raw.vcf.gz",
            tbi="results/vcf/filtered/snps_raw.vcf.gz.tbi",
            ref=REF,
        output:
            vcf="results/vcf/filtered/snps_filtered.vcf.gz",
            tbi="results/vcf/filtered/snps_filtered.vcf.gz.tbi",
        params:
            java_opts=config["params"]["gatk_java_opts"],
            filter_expr=_SNP_FILTER,
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/filter_snps.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' VariantFiltration \
                -R {input.ref} \
                -V {input.vcf} \
                --filter-expression "{params.filter_expr}" \
                --filter-name "SNP_HARD_FILTER" \
                -O {output.vcf} \
                2>{log}
            """

    rule select_indels:
        """Extract INDELs from the joint-genotyped VCF."""
        input:
            vcf="results/vcf/joint/joint_genotyped.vcf.gz",
            tbi="results/vcf/joint/joint_genotyped.vcf.gz.tbi",
            ref=REF,
        output:
            vcf="results/vcf/filtered/indels_raw.vcf.gz",
            tbi="results/vcf/filtered/indels_raw.vcf.gz.tbi",
        params:
            java_opts=config["params"]["gatk_java_opts"],
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/select_indels.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' SelectVariants \
                -R {input.ref} \
                -V {input.vcf} \
                --select-type-to-include INDEL \
                -O {output.vcf} \
                2>{log}
            """

    rule filter_indels:
        """Apply GATK hard filters to INDELs."""
        input:
            vcf="results/vcf/filtered/indels_raw.vcf.gz",
            tbi="results/vcf/filtered/indels_raw.vcf.gz.tbi",
            ref=REF,
        output:
            vcf="results/vcf/filtered/indels_filtered.vcf.gz",
            tbi="results/vcf/filtered/indels_filtered.vcf.gz.tbi",
        params:
            java_opts=config["params"]["gatk_java_opts"],
            filter_expr=_INDEL_FILTER,
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/filter_indels.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' VariantFiltration \
                -R {input.ref} \
                -V {input.vcf} \
                --filter-expression "{params.filter_expr}" \
                --filter-name "INDEL_HARD_FILTER" \
                -O {output.vcf} \
                2>{log}
            """

    rule merge_filtered_vcfs:
        """GATK MergeVcfs — merge SNP-filtered and INDEL-filtered VCFs."""
        input:
            snps="results/vcf/filtered/snps_filtered.vcf.gz",
            snps_tbi="results/vcf/filtered/snps_filtered.vcf.gz.tbi",
            indels="results/vcf/filtered/indels_filtered.vcf.gz",
            indels_tbi="results/vcf/filtered/indels_filtered.vcf.gz.tbi",
        output:
            vcf="results/vcf/filtered/merged_filtered.vcf.gz",
        params:
            java_opts=config["params"]["gatk_java_opts"],
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/merge_filtered.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' MergeVcfs \
                -I {input.snps} \
                -I {input.indels} \
                -O {output.vcf} \
                2>{log}
            """

    rule bcftools_norm:
        """
        bcftools norm — left-align indels and split multi-allelic sites.
        This produces the final, analysis-ready VCF.
        """
        input:
            vcf="results/vcf/filtered/merged_filtered.vcf.gz",
            ref=REF,
        output:
            vcf="results/vcf/filtered/joint_filtered.vcf.gz",
            tbi="results/vcf/filtered/joint_filtered.vcf.gz.tbi",
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/bcftools_norm.log",
        shell:
            """
            bcftools norm \
                --multiallelics -both \
                --fasta-ref {input.ref} \
                --output-type z \
                --output {output.vcf} \
                {input.vcf} \
                2>{log}

            bcftools index --tbi {output.vcf} 2>>{log}
            """


# ---------------------------------------------------------------------------
# VQSR filter (placeholder — requires large cohort and training resources)
# ---------------------------------------------------------------------------
elif FILTER_METHOD == "vqsr":

    rule vqsr_snp_recal:
        """GATK VariantRecalibrator for SNPs (requires HapMap, Omni, 1000G, dbSNP)."""
        input:
            vcf="results/vcf/joint/joint_genotyped.vcf.gz",
            tbi="results/vcf/joint/joint_genotyped.vcf.gz.tbi",
            ref=REF,
        output:
            recal="results/vcf/vqsr/snp.recal",
            tranches="results/vcf/vqsr/snp.tranches",
            rscript="results/vcf/vqsr/snp.plots.R",
        params:
            java_opts=config["params"]["gatk_java_opts"],
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/filter/vqsr_snp_recal.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' VariantRecalibrator \
                -R {input.ref} \
                -V {input.vcf} \
                --resource:hapmap,known=false,training=true,truth=true,prior=15.0 \
                    resources/known_sites/hapmap_3.3.hg38.vcf.gz \
                --resource:omni,known=false,training=true,truth=false,prior=12.0 \
                    resources/known_sites/1000G_omni2.5.hg38.vcf.gz \
                --resource:1000G,known=false,training=true,truth=false,prior=10.0 \
                    resources/known_sites/1000G_phase1.snps.high_confidence.hg38.vcf.gz \
                --resource:dbsnp,known=true,training=false,truth=false,prior=2.0 \
                    {input.ref.replace('.fasta','.dbsnp138.vcf.gz')} \
                -an QD -an MQ -an MQRankSum -an ReadPosRankSum -an FS -an SOR \
                -mode SNP \
                -O {output.recal} \
                --tranches-file {output.tranches} \
                --rscript-file {output.rscript} \
                2>{log}
            """

    # NOTE: ApplyVQSR for SNPs + INDELs + bcftools norm would follow here.
    # Stubbed because VQSR is not recommended for 3-sample cohorts.
    raise NotImplementedError(
        "VQSR is not recommended for cohorts < 10 WGS samples. "
        "Set filtering.method: 'hard' in config.yaml."
    )

else:
    raise ValueError(
        f"Unknown filtering.method '{FILTER_METHOD}'. Use 'hard' or 'vqsr'."
    )

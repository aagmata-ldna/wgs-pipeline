# =============================================================================
# Stage 5: Variant Calling — HaplotypeCaller in GVCF mode
#
# Scatter-gather by chromosome:
#   results/gvcf/{sample}/{chrom}.g.vcf.gz  (per sample, per chromosome)
#
# DeepVariant stub — set params.caller: "deepvariant" in config.yaml
# and ensure deepvariant is installed (see envs/deepvariant.yaml).
# Helper constants (REF_FAI, REF_DICT) come from rules/common.smk
# =============================================================================


if CALLER == "gatk":

    rule haplotypecaller:
        """
        GATK HaplotypeCaller — per sample, per chromosome (GVCF mode).
        Running per-chrom reduces wall-clock time significantly for WGS.
        """
        input:
            bam="results/bam/{sample}.markdup.bqsr.bam",
            bai="results/bam/{sample}.markdup.bqsr.bam.bai",
            ref=REF,
            fai=REF_FAI,
            ref_dict=REF_DICT,
        output:
            gvcf="results/gvcf/{sample}/{chrom}.g.vcf.gz",
            tbi="results/gvcf/{sample}/{chrom}.g.vcf.gz.tbi",
        threads: 4
        params:
            java_opts=config["params"]["gatk_java_opts"],
        conda:
            "../envs/gatk.yaml"
        log:
            "logs/haplotypecaller/{sample}/{chrom}.log",
        shell:
            """
            gatk --java-options '{params.java_opts}' HaplotypeCaller \
                -R {input.ref} \
                -I {input.bam} \
                -O {output.gvcf} \
                -L {wildcards.chrom} \
                -ERC GVCF \
                --sample-name {wildcards.sample} \
                2>{log}
            """


elif CALLER == "deepvariant":

    rule deepvariant:
        """
        DeepVariant — ML-based variant caller (better accuracy at low coverage).
        Requires deepvariant binary or Docker image (see envs/deepvariant.yaml).
        Run with:  snakemake --use-singularity  or  --use-conda
        """
        input:
            bam="results/bam/{sample}.markdup.bqsr.bam",
            bai="results/bam/{sample}.markdup.bqsr.bam.bai",
            ref=REF,
            fai=REF_FAI,
        output:
            vcf="results/deepvariant/{sample}/{chrom}.vcf.gz",
            gvcf="results/deepvariant/{sample}/{chrom}.g.vcf.gz",
        threads: config["params"]["threads"]
        params:
            model_type="WGS",
        conda:
            "../envs/deepvariant.yaml"
        log:
            "logs/deepvariant/{sample}/{chrom}.log",
        shell:
            """
            run_deepvariant \
                --model_type={params.model_type} \
                --ref={input.ref} \
                --reads={input.bam} \
                --regions={wildcards.chrom} \
                --output_vcf={output.vcf} \
                --output_gvcf={output.gvcf} \
                --num_shards={threads} \
                2>{log}
            """

else:
    raise ValueError(
        f"Unknown caller '{CALLER}'. Set params.caller to 'gatk' or 'deepvariant'."
    )

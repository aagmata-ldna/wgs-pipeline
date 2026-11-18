# =============================================================================
# WGS Low-Pass Genotyping Pipeline — Main Snakefile
#
# Usage (run from pipeline root with conda env active):
#
#   # Full pipeline
#   snakemake --sdm conda --cores 16
#
#   # Individual stages (inspect each step):
#   snakemake --sdm conda --cores 16 stage_qc
#   snakemake --sdm conda --cores 16 stage_preprocess
#   snakemake --sdm conda --cores 16 stage_multiqc
#   snakemake --sdm conda --cores 16 stage_align
#   snakemake --sdm conda --cores 16 stage_bam_process
#   snakemake --sdm conda --cores 16 stage_call_variants
#   snakemake --sdm conda --cores 16 stage_joint_genotype
#   snakemake --sdm conda --cores 16 stage_filter
#
#   # Dry-run (validate DAG without executing):
#   snakemake --sdm conda --cores 16 -n
#
#   # Visualise DAG (requires graphviz):
#   snakemake --dag | dot -Tpng > dag.png
# =============================================================================

configfile: "config.yaml"

# ---------------------------------------------------------------------------
# Global constants derived from config
# ---------------------------------------------------------------------------
SAMPLES = list(config["samples"].keys())
CHROMS  = config["chromosomes"]
CALLER  = config["params"]["caller"]   # "gatk" | "deepvariant"
REF     = config["reference"]["fasta"]

# ---------------------------------------------------------------------------
# Include rule modules (common first — defines shared helpers + constants)
# ---------------------------------------------------------------------------
include: "rules/common.smk"
include: "rules/reference.smk"
include: "rules/qc.smk"
include: "rules/preprocess.smk"
include: "rules/align.smk"
include: "rules/bam_process.smk"
include: "rules/call_variants.smk"
include: "rules/joint_genotype.smk"
include: "rules/filter_vcf.smk"

# ---------------------------------------------------------------------------
# Default target — full pipeline end-to-end
# ---------------------------------------------------------------------------
rule all:
    input:
        # Stage 1: Raw QC
        expand(
            "results/qc/fastqc/{sample}_{read}_fastqc.html",
            sample=SAMPLES, read=["R1", "R2"]
        ),
        # Stage 2: Preprocessed reads
        expand("results/trimmed/{sample}_R1.fastq.gz", sample=SAMPLES),
        # Stage QC aggregate (FastQC + fastp together)
        "results/qc/multiqc/multiqc_report.html",
        # Stage 3–4: Analysis-ready BAMs
        expand("results/bam/{sample}.markdup.bqsr.bam", sample=SAMPLES),
        expand("results/bam/{sample}.markdup.bqsr.bam.bai", sample=SAMPLES),
        expand("results/qc/flagstat/{sample}.flagstat", sample=SAMPLES),
        # Stage 5: Per-sample GVCFs (scatter across chromosomes)
        expand(
            "results/gvcf/{sample}/{chrom}.g.vcf.gz",
            sample=SAMPLES, chrom=CHROMS
        ),
        # Stage 6: Joint-genotyped VCF
        "results/vcf/joint/joint_genotyped.vcf.gz",
        # Stage 7: Filtered + normalised VCF
        "results/vcf/filtered/joint_filtered.vcf.gz",


# ===========================================================================
# Stage-level phony targets
# Run any of these independently to inspect intermediate results:
#   snakemake --sdm conda --cores 16 stage_qc
# ===========================================================================

rule stage_qc:
    """Stage 1 — FastQC on all raw reads."""
    input:
        expand(
            "results/qc/fastqc/{sample}_{read}_fastqc.html",
            sample=SAMPLES, read=["R1", "R2"]
        ),
        expand(
            "results/qc/fastqc/{sample}_{read}_fastqc.zip",
            sample=SAMPLES, read=["R1", "R2"]
        ),


rule stage_preprocess:
    """Stage 2 — fastp adapter trimming and quality filtering."""
    input:
        expand("results/trimmed/{sample}_R1.fastq.gz", sample=SAMPLES),
        expand("results/trimmed/{sample}_R2.fastq.gz", sample=SAMPLES),
        expand("results/qc/fastp/{sample}_fastp.json", sample=SAMPLES),
        expand("results/qc/fastp/{sample}_fastp.html", sample=SAMPLES),


rule stage_multiqc:
    """Stage QC aggregate — MultiQC report covering FastQC + fastp."""
    input:
        "results/qc/multiqc/multiqc_report.html",


rule stage_align:
    """Stage 3 — BWA-MEM2 alignment → coordinate-sorted BAM + index."""
    input:
        expand("results/bam/{sample}.sorted.bam", sample=SAMPLES),
        expand("results/bam/{sample}.sorted.bam.bai", sample=SAMPLES),


rule stage_bam_process:
    """Stage 4 — MarkDuplicates + BQSR → analysis-ready BAMs."""
    input:
        expand("results/bam/{sample}.markdup.bqsr.bam", sample=SAMPLES),
        expand("results/bam/{sample}.markdup.bqsr.bam.bai", sample=SAMPLES),
        expand("results/qc/markdup/{sample}.metrics.txt", sample=SAMPLES),
        expand("results/qc/flagstat/{sample}.flagstat", sample=SAMPLES),


rule stage_call_variants:
    """Stage 5 — HaplotypeCaller per sample per chromosome (GVCF mode)."""
    input:
        expand(
            "results/gvcf/{sample}/{chrom}.g.vcf.gz",
            sample=SAMPLES, chrom=CHROMS
        ),
        expand(
            "results/gvcf/{sample}/{chrom}.g.vcf.gz.tbi",
            sample=SAMPLES, chrom=CHROMS
        ),


rule stage_joint_genotype:
    """Stage 6 — GenomicsDBImport + GenotypeGVCFs → joint multi-sample VCF."""
    input:
        "results/vcf/joint/joint_genotyped.vcf.gz",
        "results/vcf/joint/joint_genotyped.vcf.gz.tbi",


rule stage_filter:
    """Stage 7 — Hard-filter SNPs/INDELs + bcftools norm."""
    input:
        "results/vcf/filtered/joint_filtered.vcf.gz",
        "results/vcf/filtered/joint_filtered.vcf.gz.tbi",

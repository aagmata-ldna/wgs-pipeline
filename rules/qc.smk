# =============================================================================
# Stage 1: Quality Control — FastQC on raw reads + MultiQC aggregate
# =============================================================================


rule fastqc:
    """Run FastQC on raw paired FASTQ files for a single sample."""
    input:
        r1=lambda wc: config["samples"][wc.sample]["r1"],
        r2=lambda wc: config["samples"][wc.sample]["r2"],
    output:
        html_r1="results/qc/fastqc/{sample}_R1_fastqc.html",
        zip_r1="results/qc/fastqc/{sample}_R1_fastqc.zip",
        html_r2="results/qc/fastqc/{sample}_R2_fastqc.html",
        zip_r2="results/qc/fastqc/{sample}_R2_fastqc.zip",
    threads: 2
    conda:
        "../envs/qc.yaml"
    log:
        "logs/fastqc/{sample}.log",
    shell:
        # FastQC names outputs after the input basename, so we rename to match
        # the expected wildcard pattern {sample}_R{1,2}_fastqc.*
        """
        tmpdir=$(mktemp -d)
        fastqc \
            --threads {threads} \
            --outdir "$tmpdir" \
            {input.r1} {input.r2} \
            2>{log}

        r1_base=$(basename {input.r1} .fastq.gz)
        r2_base=$(basename {input.r2} .fastq.gz)

        mv "$tmpdir/${{r1_base}}_fastqc.html" {output.html_r1}
        mv "$tmpdir/${{r1_base}}_fastqc.zip"  {output.zip_r1}
        mv "$tmpdir/${{r2_base}}_fastqc.html" {output.html_r2}
        mv "$tmpdir/${{r2_base}}_fastqc.zip"  {output.zip_r2}

        rm -rf "$tmpdir"
        """


rule multiqc:
    """Aggregate FastQC + fastp reports into a single MultiQC HTML."""
    input:
        # FastQC zips from raw reads
        expand(
            "results/qc/fastqc/{sample}_{read}_fastqc.zip",
            sample=SAMPLES, read=["R1", "R2"]
        ),
        # fastp JSON reports (produced in stage 2)
        expand("results/qc/fastp/{sample}_fastp.json", sample=SAMPLES),
    output:
        "results/qc/multiqc/multiqc_report.html",
    conda:
        "../envs/qc.yaml"
    log:
        "logs/multiqc/multiqc.log",
    shell:
        """
        multiqc \
            results/qc/fastqc/ \
            results/qc/fastp/ \
            --outdir results/qc/multiqc/ \
            --filename multiqc_report.html \
            --force \
            2>{log}
        """

# =============================================================================
# Stage 2: Preprocessing — fastp adapter trimming and quality filtering
# =============================================================================


rule fastp:
    """
    Trim adapters, filter low-quality reads, and poly-G tails (BGI/MGI).
    Outputs trimmed FASTQs + JSON/HTML QC reports.
    """
    input:
        r1=lambda wc: config["samples"][wc.sample]["r1"],
        r2=lambda wc: config["samples"][wc.sample]["r2"],
    output:
        r1="results/trimmed/{sample}_R1.fastq.gz",
        r2="results/trimmed/{sample}_R2.fastq.gz",
        json="results/qc/fastp/{sample}_fastp.json",
        html="results/qc/fastp/{sample}_fastp.html",
    threads: config["params"]["threads"]
    params:
        extra=config["params"]["fastp_extra"],
    conda:
        "../envs/qc.yaml"
    log:
        "logs/fastp/{sample}.log",
    shell:
        """
        fastp \
            --in1 {input.r1} \
            --in2 {input.r2} \
            --out1 {output.r1} \
            --out2 {output.r2} \
            --json {output.json} \
            --html {output.html} \
            --thread {threads} \
            {params.extra} \
            2>{log}
        """

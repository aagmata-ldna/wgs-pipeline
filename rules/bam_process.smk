# =============================================================================
# Stage 4: BAM Processing — MarkDuplicates → BaseRecalibrator → ApplyBQSR
# Helper functions live in rules/common.smk
# =============================================================================


rule mark_duplicates:
    """
    GATK MarkDuplicates — flag PCR/optical duplicates.
    Optical duplicate pixel distance = 2500 (patterned flow cell default).
    """
    input:
        bam="results/bam/{sample}.sorted.bam",
        bai="results/bam/{sample}.sorted.bam.bai",
    output:
        bam="results/bam/{sample}.markdup.bam",
        bai="results/bam/{sample}.markdup.bam.bai",
        metrics="results/qc/markdup/{sample}.metrics.txt",
    params:
        java_opts=config["params"]["gatk_java_opts"],
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/markdup/{sample}.log",
    shell:
        """
        gatk --java-options '{params.java_opts}' MarkDuplicates \
            --INPUT {input.bam} \
            --OUTPUT {output.bam} \
            --METRICS_FILE {output.metrics} \
            --OPTICAL_DUPLICATE_PIXEL_DISTANCE 2500 \
            --CREATE_INDEX true \
            --TMP_DIR /tmp \
            2>{log}
        """


rule base_recalibrator:
    """GATK BaseRecalibrator — model systematic base quality errors."""
    input:
        bam="results/bam/{sample}.markdup.bam",
        bai="results/bam/{sample}.markdup.bam.bai",
        ref=REF,
        fai=REF_FAI,
        ref_dict=REF_DICT,
        known=known_sites_inputs(config),
    output:
        table="results/bam/{sample}.recal.table",
    params:
        java_opts=config["params"]["gatk_java_opts"],
        known_flags=known_sites_flags(config),
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/bqsr/{sample}.recal.log",
    shell:
        """
        gatk --java-options '{params.java_opts}' BaseRecalibrator \
            -I {input.bam} \
            -R {input.ref} \
            {params.known_flags} \
            -O {output.table} \
            2>{log}
        """


rule apply_bqsr:
    """GATK ApplyBQSR — apply recalibration to produce analysis-ready BAM."""
    input:
        bam="results/bam/{sample}.markdup.bam",
        bai="results/bam/{sample}.markdup.bam.bai",
        table="results/bam/{sample}.recal.table",
        ref=REF,
        fai=REF_FAI,
        ref_dict=REF_DICT,
    output:
        bam="results/bam/{sample}.markdup.bqsr.bam",
    params:
        java_opts=config["params"]["gatk_java_opts"],
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/bqsr/{sample}.apply.log",
    shell:
        """
        gatk --java-options '{params.java_opts}' ApplyBQSR \
            -I {input.bam} \
            -R {input.ref} \
            --bqsr-recal-file {input.table} \
            -O {output.bam} \
            2>{log}
        """


rule index_bqsr_bam:
    """Index the final analysis-ready BAM."""
    input:
        "results/bam/{sample}.markdup.bqsr.bam",
    output:
        "results/bam/{sample}.markdup.bqsr.bam.bai",
    conda:
        "../envs/align.yaml"
    log:
        "logs/bqsr/{sample}.index.log",
    shell:
        "samtools index {input} 2>{log}"


rule flagstat:
    """samtools flagstat — alignment summary statistics."""
    input:
        bam="results/bam/{sample}.markdup.bqsr.bam",
        bai="results/bam/{sample}.markdup.bqsr.bam.bai",
    output:
        "results/qc/flagstat/{sample}.flagstat",
    conda:
        "../envs/align.yaml"
    log:
        "logs/bqsr/{sample}.flagstat.log",
    shell:
        "samtools flagstat {input.bam} > {output} 2>{log}"

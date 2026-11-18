# =============================================================================
# Stage 3: Alignment — BWA-MEM2 → samtools sort → index
# =============================================================================


rule bwa_mem2_align:
    """
    Align trimmed paired-end reads with BWA-MEM2 and pipe directly to
    samtools sort to produce a coordinate-sorted BAM.  Read-group (@RG)
    tags are embedded here — required by GATK MarkDuplicates and BQSR.
    """
    input:
        r1="results/trimmed/{sample}_R1.fastq.gz",
        r2="results/trimmed/{sample}_R2.fastq.gz",
        ref=REF,
        fai=REF_FAI,
        idx=BWA_IDX_FILES,
    output:
        bam="results/bam/{sample}.sorted.bam",
    threads: config["params"]["bwa_threads"]
    params:
        extra=config["params"]["bwa_mem2_extra"],
        sort_threads=config["params"]["sort_threads"],
        sort_mem=config["params"]["sort_mem"],
        # Read-group: ID/SM/PL/LB/PU are the minimum GATK requires
        rg=lambda wc: (
            r"@RG\tID:{s}\tSM:{s}\tPL:{pl}\tLB:lib_{s}\tPU:{s}".format(
                s=wc.sample,
                pl=config["params"]["platform"],
            )
        ),
    conda:
        "../envs/align.yaml"
    log:
        bwa="logs/bwa/{sample}.bwa.log",
        sort="logs/bwa/{sample}.sort.log",
    shell:
        """
        bwa-mem2 mem \
            -t {threads} \
            -R '{params.rg}' \
            {params.extra} \
            {input.ref} \
            {input.r1} {input.r2} \
            2>{log.bwa} \
        | samtools sort \
            -@ {params.sort_threads} \
            -m {params.sort_mem} \
            -o {output.bam} \
            - \
            2>{log.sort}
        """


rule index_sorted_bam:
    """Index coordinate-sorted BAM."""
    input:
        "results/bam/{sample}.sorted.bam",
    output:
        "results/bam/{sample}.sorted.bam.bai",
    conda:
        "../envs/align.yaml"
    log:
        "logs/bwa/{sample}.index.log",
    shell:
        "samtools index {input} 2>{log}"

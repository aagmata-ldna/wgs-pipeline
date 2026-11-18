#!/usr/bin/env bash
# =============================================================================
# run_stage.sh — convenience wrapper to run individual pipeline stages
#
# Usage:
#   bash run_stage.sh <stage> [--cores N] [--dry-run] [--dag]
#
# Stages:
#   qc              FastQC on raw reads
#   preprocess      fastp trimming
#   multiqc         MultiQC aggregate report (FastQC + fastp)
#   align           BWA-MEM2 alignment → sorted BAM
#   bam_process     MarkDuplicates + BQSR → analysis-ready BAM
#   call_variants   HaplotypeCaller per-sample per-chrom (GVCF)
#   joint_genotype  GenomicsDBImport + GenotypeGVCFs + merge
#   filter          Hard-filter SNPs/INDELs + bcftools norm
#   all             Full pipeline end-to-end
#
# Examples:
#   bash run_stage.sh qc --cores 8
#   bash run_stage.sh align --cores 16
#   bash run_stage.sh all --dry-run
#   bash run_stage.sh call_variants --dag
# =============================================================================
set -euo pipefail

STAGE="${1:-}"
shift || true

CORES=32
DRY_RUN=false
DAG=false
EXTRA_ARGS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cores)       CORES="$2"; shift 2 ;;
    --dry-run|-n)  DRY_RUN=true; shift ;;
    --dag)         DAG=true; shift ;;
    *)             EXTRA_ARGS+=("$1"); shift ;;
  esac
done

# Map stage name → Snakemake target rule (bash 3 compatible, no associative array)
case "$STAGE" in
  qc)             TARGET="stage_qc" ;;
  preprocess)     TARGET="stage_preprocess" ;;
  multiqc)        TARGET="stage_multiqc" ;;
  align)          TARGET="stage_align" ;;
  bam_process)    TARGET="stage_bam_process" ;;
  call_variants)  TARGET="stage_call_variants" ;;
  joint_genotype) TARGET="stage_joint_genotype" ;;
  filter)         TARGET="stage_filter" ;;
  all)            TARGET="" ;;
  "")
    echo "Usage: bash run_stage.sh <stage> [--cores N] [--dry-run] [--dag]"
    echo "Stages: qc preprocess multiqc align bam_process call_variants joint_genotype filter all"
    exit 1
    ;;
  *)
    echo "ERROR: unknown stage '$STAGE'."
    echo "Stages: qc preprocess multiqc align bam_process call_variants joint_genotype filter all"
    exit 1
    ;;
esac

# Build snakemake command
CMD=(snakemake --sdm conda --cores "$CORES")
[[ -n "$TARGET" ]] && CMD+=("$TARGET")
"$DRY_RUN" && CMD+=("--dry-run")
"$DAG"     && CMD=(snakemake --dag ${TARGET:+"$TARGET"})

if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
  CMD+=("${EXTRA_ARGS[@]}")
fi

echo "==> Stage: $STAGE  |  Target: ${TARGET:-all}  |  Cores: $CORES"
echo "==> Command: ${CMD[*]}"
echo ""

if "$DAG"; then
  echo "    Pipe to graphviz to render:"
  echo "    bash run_stage.sh $STAGE --dag | dot -Tpng > dag_${STAGE}.png"
  echo ""
fi

exec "${CMD[@]}"

#!/usr/bin/env bash
# =============================================================================
# run_stage.sh — convenience wrapper to run individual pipeline stages
#
# Usage:
#   bash run_stage.sh <stage> [--cores N] [--dry-run] [--dag]
#                             [--s3-input s3://bucket/prefix/]
#                             [--aws-profile NAME] [--aws-endpoint URL]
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
# S3 input:
#   --s3-input s3://bucket/prefix/
#       Download FASTQ files from S3 into data/ before running the pipeline.
#       Files matching sample names in config.yaml are downloaded individually;
#       otherwise all *.fastq.gz under the prefix are synced.
#   --aws-profile NAME   AWS CLI named profile (optional)
#   --aws-endpoint URL   Custom S3-compatible endpoint (optional)
#
# Examples:
#   bash run_stage.sh qc --cores 8
#   bash run_stage.sh align --cores 16
#   bash run_stage.sh all --dry-run
#   bash run_stage.sh call_variants --dag
#   bash run_stage.sh all --s3-input s3://my-bucket/wgs/reads/ --cores 32
# =============================================================================
set -euo pipefail

STAGE="${1:-}"
shift || true

CORES=32
DRY_RUN=false
DAG=false
S3_INPUT=""
AWS_PROFILE=""
AWS_ENDPOINT=""
EXTRA_ARGS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cores)        CORES="$2"; shift 2 ;;
    --dry-run|-n)   DRY_RUN=true; shift ;;
    --dag)          DAG=true; shift ;;
    --s3-input)     S3_INPUT="$2"; shift 2 ;;
    --aws-profile)  AWS_PROFILE="$2"; shift 2 ;;
    --aws-endpoint) AWS_ENDPOINT="$2"; shift 2 ;;
    *)              EXTRA_ARGS+=("$1"); shift ;;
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

# ---------------------------------------------------------------------------
# S3 input: download FASTQs before running Snakemake
# ---------------------------------------------------------------------------
if [[ -n "$S3_INPUT" ]]; then
  FETCH_SCRIPT="$(dirname "$0")/scripts/fetch_s3_inputs.sh"
  if [[ ! -f "$FETCH_SCRIPT" ]]; then
    echo "ERROR: fetch script not found at $FETCH_SCRIPT"
    exit 1
  fi

  FETCH_ARGS=("$S3_INPUT")
  "$DRY_RUN" && FETCH_ARGS+=(--dry-run)
  [[ -n "$AWS_PROFILE"  ]] && FETCH_ARGS+=(--profile  "$AWS_PROFILE")
  [[ -n "$AWS_ENDPOINT" ]] && FETCH_ARGS+=(--endpoint "$AWS_ENDPOINT")

  echo "==> Fetching FASTQ inputs from S3: $S3_INPUT"
  bash "$FETCH_SCRIPT" "${FETCH_ARGS[@]}"
  echo ""
fi

# Build snakemake command
CMD=(snakemake --sdm conda --cores "$CORES")
[[ -n "$TARGET" ]] && CMD+=("$TARGET")
"$DRY_RUN" && CMD+=("--dry-run")
"$DAG"     && CMD=(snakemake --dag ${TARGET:+"$TARGET"})

if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
  CMD+=("${EXTRA_ARGS[@]}")
fi

echo "==> Stage: $STAGE  |  Target: ${TARGET:-all}  |  Cores: $CORES${S3_INPUT:+  |  S3: $S3_INPUT}"
echo "==> Command: ${CMD[*]}"
echo ""

if "$DAG"; then
  echo "    Pipe to graphviz to render:"
  echo "    bash run_stage.sh $STAGE --dag | dot -Tpng > dag_${STAGE}.png"
  echo ""
fi

exec "${CMD[@]}"

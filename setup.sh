#!/usr/bin/env bash
# =============================================================================
# setup.sh — create the wgs-pipeline conda environment with Snakemake
#
# Run once from the pipeline root:
#   bash setup.sh
#   conda activate wgs-pipeline
# =============================================================================
set -euo pipefail

ENV_NAME="wgs-pipeline"
CONDA_CMD=""

# Detect conda / mamba
if command -v mamba &>/dev/null; then
  CONDA_CMD="mamba"
elif command -v conda &>/dev/null; then
  CONDA_CMD="conda"
else
  echo "ERROR: conda not found. Install Miniconda from https://docs.conda.io" >&2
  exit 1
fi

echo "==> Using: $CONDA_CMD"

# Check if environment already exists
if "$CONDA_CMD" env list | grep -q "^${ENV_NAME}[[:space:]]"; then
  echo "==> Environment '$ENV_NAME' already exists."
  echo "    To recreate: conda env remove -n $ENV_NAME && bash setup.sh"
else
  echo "==> Creating conda environment '$ENV_NAME'..."
  "$CONDA_CMD" create -y -n "$ENV_NAME" \
    -c conda-forge \
    -c bioconda \
    python=3.11 \
    "snakemake>=8,<9" \
    graphviz
fi

echo ""
echo "==> Setup complete. Next steps:"
echo ""
echo "  1. Activate the environment:"
echo "       conda activate $ENV_NAME"
echo ""
echo "  2. Download reference files (run once, ~15 GB download):"
echo "       bash scripts/download_resources.sh"
echo ""
echo "  3. Dry-run to validate the DAG:"
echo "       snakemake --sdm conda --cores 1 -n"
echo ""
echo "  4. Run a specific stage:"
echo "       bash run_stage.sh qc"
echo "       bash run_stage.sh preprocess"
echo "       bash run_stage.sh align"
echo "       bash run_stage.sh bam_process"
echo "       bash run_stage.sh call_variants"
echo "       bash run_stage.sh joint_genotype"
echo "       bash run_stage.sh filter"
echo ""
echo "  5. Run the full pipeline:"
echo "       snakemake --use-conda --cores 16"

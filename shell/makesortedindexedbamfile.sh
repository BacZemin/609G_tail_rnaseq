#!/bin/bash
set -e # Exit immediately if any command fails, preventing errors from going unnoticed.

#================================================================================
#                            USER-CONFIGURABLE VARIABLES
#================================================================================
# IMPORTANT: You MUST verify these paths to match your system.

# 1. Path to your pre-built minimap2 reference index (.mmi file).
#    This is based on the path you provided.
REFERENCE_INDEX="/home/jaemin.park/hpc_link/minimap2/mm10_ref/ref.mmi"

# 2. Directory containing your raw FASTQ files.
FASTQ_DIR="/home/jaemin.park/hpc_link/609G_tail_rnaseq/fastq"

# 3. *** NEW *** The name for the folder where final results will be stored.
OUTPUT_DIR="sorted_index_bam"

# 4. The name of the chromosome you want to keep (e.g., "chr1", "1", "chrX").
#    This MUST EXACTLY MATCH the name used in your reference genome FASTA file.
CHR="chr3"

# 5. The desired name for the final output BAM file.
#    *** MODIFIED *** This now includes the output directory path.
OUTPUT_BAM="${OUTPUT_DIR}/merged_alignments_${CHR}.bam"

# 6. The number of processor threads to use for alignment and sorting.
THREADS=8

#================================================================================
#                                 THE SCRIPT
#================================================================================

echo "Starting RNA-seq processing for chromosome: ${CHR}"
echo "Reference Index: ${REFERENCE_INDEX}"
echo "FASTQ Directory: ${FASTQ_DIR}"

# --- Step 0: Create the output directory if it doesn't exist ---
# *** NEW *** This line creates your output folder.
echo "Creating output directory at: ${OUTPUT_DIR}"
mkdir -p "${OUTPUT_DIR}"
echo "------------------------------------------------"

# Create an array to hold the paths to the individual sorted BAM files
BAM_FILES_TO_MERGE=()

# Create a temporary directory for intermediate files to keep your workspace clean
TMP_DIR=$(mktemp -d -p ./) # Create temp dir in the current directory
echo "Temporary directory for intermediate files created at: ${TMP_DIR}"

# --- Step 1: Loop through all R1 FASTQ files, align, filter, and sort ---

for R1_FILE in ${FASTQ_DIR}/*_R1_001.fastq.gz; do
    
    R2_FILE="${R1_FILE/_R1_001.fastq.gz/_R2_001.fastq.gz}"
    BASENAME=$(basename "${R1_FILE}" _R1_001.fastq.gz)
    
    echo "" # Newline for readability
    echo ">>> Processing sample: ${BASENAME}"

    if [ ! -f "$R2_FILE" ]; then
        echo "!!! WARNING: R2 file not found for ${R1_FILE}. Skipping this pair."
        continue
    fi

    SORTED_BAM_OUT="${TMP_DIR}/${BASENAME}.${CHR}.sorted.bam"

    echo "    -> Aligning with minimap2..."
    echo "    -> Filtering for '${CHR}' and converting to sorted BAM..."

    # *** MODIFIED *** The script now uses your REFERENCE_INDEX variable.
    minimap2 -ax splice:sr -t ${THREADS} "${REFERENCE_INDEX}" "${R1_FILE}" "${R2_FILE}" | \
    grep -E "^@|\s${CHR}\s" | \
    samtools view -bS - | \
    samtools sort -@ ${THREADS} -o "${SORTED_BAM_OUT}" -

    echo "    -> Finished processing sample ${BASENAME}. Stored temporary file."
    
    BAM_FILES_TO_MERGE+=("${SORTED_BAM_OUT}")
done

echo ""
echo "------------------------------------------------"
echo ">>> All samples have been processed. Now merging."

# --- Step 2: Merge all the chromosome-specific BAM files into one ---

if [ ${#BAM_FILES_TO_MERGE[@]} -eq 0 ]; then
    echo "!!! ERROR: No FASTQ files were successfully processed. Exiting."
    rm -r "${TMP_DIR}"
    exit 1
fi

samtools merge -@ ${THREADS} -f "${OUTPUT_BAM}" "${BAM_FILES_TO_MERGE[@]}"
echo "    -> Successfully merged all temporary BAM files into: ${OUTPUT_BAM}"

# --- Step 3: Index the final merged BAM file ---
echo ">>> Indexing the final BAM file..."
samtools index "${OUTPUT_BAM}"
echo "    -> Index file created: ${OUTPUT_BAM}.bai"

# --- Step 4: Clean up temporary files ---
echo ">>> Cleaning up temporary files..."
rm -r "${TMP_DIR}"
echo "    -> Temporary directory removed."

echo ""
echo "==================== PROCESS COMPLETE! ===================="
echo "You can now load the following files from your '${OUTPUT_DIR}' folder into IGV:"
echo "  Alignment File: ${OUTPUT_BAM}"
echo "  Index File:     ${OUTPUT_BAM}.bai"
echo "==========================================================="

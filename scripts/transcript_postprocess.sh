#!/bin/bash

# Transcript Post-Processing Script
# Cleans up OCR transcript files by removing unwanted content
# Usage: ./scripts/transcript_postprocess.sh <input_dir> [output_dir]

# Post-processing functions

# Remove double empty lines and lines with only whitespace
clean_empty_lines() {
    local input_file="$1"
    local temp_file="$2"
    
    # First remove lines with only whitespace (but keep truly empty lines)
    # Then compress multiple consecutive empty lines into single empty lines
    sed 's/^[[:space:]]\+$//' "$input_file" | sed '/^$/N;/^\n$/d' > "$temp_file"
}

# Remove lines containing only non-alphanumeric characters (except Vietnamese)
filter_non_content_lines() {
    local input_file="$1" 
    local temp_file="$2"
    
    # Keep lines that contain at least one alphanumeric character or Vietnamese characters
    # Use a more robust approach that handles various character sets
    # First try basic alphanumeric, then fall back to preserving any line with letters/numbers
    if command -v grep >/dev/null 2>&1; then
        # Try with explicit Vietnamese characters first
        grep -E '[A-Za-z0-9àáâãèéêìíòóôõùúýỳăđĩũơưạảấầẩẫậắằẳẵặẹẻẽềếểễệỉịọỏốồổỗộớờởỡợụủứừửữựỷỹ]' "$input_file" > "$temp_file" 2>/dev/null || \
        # Fallback: keep lines with any alphanumeric character
        grep -E '[[:alnum:]]' "$input_file" > "$temp_file" 2>/dev/null || \
        # Final fallback: copy the file as-is if grep fails
        cp "$input_file" "$temp_file"
    else
        # If grep is not available, copy as-is
        cp "$input_file" "$temp_file"
    fi
}

# Remove problematic unicode characters while preserving Vietnamese
clean_unicode_chars() {
    local input_file="$1"
    local temp_file="$2"
    
    # Remove control characters and other problematic unicode while keeping Vietnamese
    sed 's/[[:cntrl:]]//g' "$input_file" | \
    # Remove non-printable characters except newlines and tabs
    tr -cd '[:print:]\n\t' > "$temp_file"
}

# Main post-processing function
postprocess_transcript() {
    local input_file="$1"
    local output_file="$2"
    
    # Create temporary files
    local temp1=$(mktemp)
    local temp2=$(mktemp)
    local temp3=$(mktemp)
    
    echo "Post-processing: $(basename "$input_file")"
    
    # Step 1: Clean empty lines and whitespace
    clean_empty_lines "$input_file" "$temp1"
    
    # Step 2: Filter non-content lines
    #filter_non_content_lines "$temp1" "$temp2"
    
    # Step 3: Clean unicode characters
    #clean_unicode_chars "$temp2" "$temp3"
    
    # Step 4: Final cleanup - remove any remaining double empty lines
    #sed '/^$/N;/^\n$/d' "$temp2" > "$output_file"
    cat "$temp1" > "$output_file"
    # Clean up temporary files
    rm -f "$temp1" "$temp2" "$temp3"
    
    # Report statistics
    local original_lines=$(wc -l < "$input_file" 2>/dev/null || echo "0")
    local cleaned_lines=$(wc -l < "$output_file" 2>/dev/null || echo "0")
    local removed_lines=$((original_lines - cleaned_lines))
    
    echo "  Original lines: $original_lines"
    echo "  Cleaned lines: $cleaned_lines" 
    echo "  Removed lines: $removed_lines"
}

# Main script logic

# Check arguments
if [ $# -lt 1 ]; then
    echo "Usage: $0 <input_dir> [output_dir]"
    echo "Post-processes OCR transcript files to remove:"
    echo "  - Double empty lines"
    echo "  - Lines with only whitespace"
    echo "  - Lines with only non-alphanumeric characters"
    echo "  - Problematic unicode characters"
    echo ""
    echo "Example: $0 output/test_extract"
    echo "Example: $0 output/test_extract output/test_extract_cleaned"
    exit 1
fi

# Set input directory
INPUT_DIR="$1"

# Set output directory
if [ $# -eq 2 ]; then
    OUTPUT_DIR="$2"
else
    # Auto-generate output directory by appending _cleaned
    OUTPUT_DIR="${INPUT_DIR}_cleaned"
fi

# Create output directory
mkdir -p "$OUTPUT_DIR"

# Check if input directory exists
if [ ! -d "$INPUT_DIR" ]; then
    echo "Error: Input directory $INPUT_DIR does not exist"
    exit 1
fi

# Initialize counters
total_files=0
successful_files=0
total_start_time=$(date +%s)

echo "Starting transcript post-processing..."
echo "Input directory: $INPUT_DIR"
echo "Output directory: $OUTPUT_DIR" 
echo "----------------------------------------"

# Process all transcript files
for transcript_file in "$INPUT_DIR"/transcript_page_*.txt; do
    # Check if files exist
    if [ ! -f "$transcript_file" ]; then
        echo "No transcript files found in $INPUT_DIR"
        exit 1
    fi
    
    # Extract filename
    basename=$(basename "$transcript_file")
    output_file="$OUTPUT_DIR/$basename"
    
    total_files=$((total_files + 1))
    
    # Post-process the transcript
    if postprocess_transcript "$transcript_file" "$output_file"; then
        successful_files=$((successful_files + 1))
        echo "✓ Successfully post-processed $basename"
    else
        echo "✗ Failed to post-process $basename"
    fi
done

# Calculate statistics
total_end_time=$(date +%s)
total_duration=$((total_end_time - total_start_time))

echo "----------------------------------------"
echo "Transcript post-processing completed!"
echo "Total files processed: $total_files"
echo "Successful: $successful_files"
echo "Failed: $((total_files - successful_files))"
echo "Total processing time: ${total_duration}s"

if [ $successful_files -gt 0 ]; then
    echo "Cleaned transcripts saved to: $OUTPUT_DIR"
fi
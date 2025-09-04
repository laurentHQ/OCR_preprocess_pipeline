#!/bin/bash

# OCR Batch Processing Script
# Processes all PNG files using Tesseract OCR with optional post-processing
# Usage: ./scripts/ocr_batch_process.sh [OPTIONS] <input_dir> [output_dir]
# If output_dir is omitted, it will be auto-generated from input pattern

# Default options
OCR_ONLY=true
POSTPROCESS_ONLY=false
RUN_POSTPROCESS=false

# Function to show usage
show_usage() {
    echo "Usage: $0 [OPTIONS] <input_dir> [output_dir]"
    echo ""
    echo "OPTIONS:"
    echo "  --ocr-only           Run OCR extraction only, skip post-processing"
    echo "  --postprocess-only   Run post-processing only on existing transcripts"
    echo "  --no-postprocess     Skip post-processing (same as --ocr-only)"
    echo "  -h, --help           Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 temp/pdf_pages/test_extract                    # Full OCR + post-processing"
    echo "  $0 --ocr-only temp/pdf_pages/test_extract         # OCR only"
    echo "  $0 --postprocess-only output/test_extract         # Post-process existing transcripts"
    echo "  $0 temp/pdf_pages/test_extract output/my_results  # Custom output directory"
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --ocr-only|--no-postprocess)
            OCR_ONLY=true
            RUN_POSTPROCESS=false
            shift
            ;;
        --postprocess-only)
            POSTPROCESS_ONLY=true
            shift
            ;;
        -h|--help)
            show_usage
            exit 0
            ;;
        -*)
            echo "Unknown option: $1"
            show_usage
            exit 1
            ;;
        *)
            break
            ;;
    esac
done

# Check remaining arguments
if [ $# -lt 1 ]; then
    echo "Error: Input directory is required"
    show_usage
    exit 1
fi

# Set input directory from argument
INPUT_DIR="$1"

# Set output directory
if [ $# -eq 2 ]; then
    # Use provided output directory
    OUTPUT_DIR="$2"
else
    # Auto-generate output directory from input pattern
    # Convert temp/pdf_pages/test_extract -> output/test_extract
    # or temp/pdf_pages/extract_labor_case -> output/extract_labor_case
    if [[ "$INPUT_DIR" == temp/pdf_pages/* ]]; then
        folder_name=$(basename "$INPUT_DIR")
        OUTPUT_DIR="output/$folder_name"
    else
        # Fallback: use input directory name
        folder_name=$(basename "$INPUT_DIR")
        OUTPUT_DIR="output/$folder_name"
    fi
fi

# Create output directory if it doesn't exist
mkdir -p "$OUTPUT_DIR"

# Check if input directory exists
if [ ! -d "$INPUT_DIR" ]; then
    echo "Error: Input directory $INPUT_DIR does not exist"
    exit 1
fi

# Initialize timing variables
total_start_time=$(date +%s)
total_files=0
successful_files=0

# Handle post-process-only mode
if [ "$POSTPROCESS_ONLY" = true ]; then
    # For post-process-only mode, if no output dir specified, auto-generate with _cleaned suffix
    if [ $# -eq 1 ]; then
        OUTPUT_DIR="${INPUT_DIR}_cleaned"
    fi
    
    echo "Running post-processing only on existing transcripts..."
    echo "Input directory: $INPUT_DIR"
    echo "Output directory: $OUTPUT_DIR"
    echo "----------------------------------------"
    
    # Check if transcript files exist
    if ! ls "$INPUT_DIR"/transcript_page_*.txt 1> /dev/null 2>&1; then
        echo "Error: No transcript files found in $INPUT_DIR"
        echo "Run OCR first or use a directory containing transcript files"
        exit 1
    fi
    
    # Run the post-processing script
    bash "$(dirname "$0")/transcript_postprocess.sh" "$INPUT_DIR" "$OUTPUT_DIR"
    exit $?
fi

echo "Starting OCR batch processing..."
echo "Input directory: $INPUT_DIR"
echo "Output directory: $OUTPUT_DIR"
echo "OCR only: $OCR_ONLY"
echo "Post-processing: $RUN_POSTPROCESS"
echo "----------------------------------------"

# Process PNG files with page_* pattern
for png_file in "$INPUT_DIR"/page_*.png; do
    if [ -f "$png_file" ]; then
        # Extract page number from filename (e.g., page_0001.png -> 0001)
        basename=$(basename "$png_file" .png)
        page_num=${basename#page_}
        
        # Set output filename
        output_file="$OUTPUT_DIR/transcript_page_${page_num}.txt"
    
        # Start timing for this page
        page_start_time=$(date +%s.%3N)
        total_files=$((total_files + 1))
        tesseract_cmd="/usr/local/bin/tesseract"
        # Run Tesseract OCR
        echo "Processing $png_file -> $output_file"
        TESSDATA_PREFIX=/usr/share/tesseract-ocr/4.00/tessdata $tesseract_cmd "$png_file" "${output_file%.txt}" -l vie
        
        # End timing for this page
        page_end_time=$(date +%s.%3N)
        page_duration=$(echo "$page_end_time - $page_start_time" | bc)
        
        # Check if OCR was successful
        if [ $? -eq 0 ]; then
            successful_files=$((successful_files + 1))
            echo "✓ Successfully processed $basename (${page_duration}s)"
        else
            echo "✗ Failed to process $basename (${page_duration}s)"
        fi
    fi
done

# Process JPEG files with any filename pattern
for jpeg_file in "$INPUT_DIR"/*.{jpg,jpeg,JPG,JPEG}; do
    if [ -f "$jpeg_file" ]; then
        # Extract filename without extension for any jpeg filename
        basename=$(basename "$jpeg_file")
        filename_no_ext="${basename%.*}"
        
        # Split filename into document name and page number
        # For eco_smart_letter_1.jpg -> document_name=eco_smart_letter, page_num=1
        if [[ "$filename_no_ext" =~ ^(.+)_([0-9]+)$ ]]; then
            document_name="${BASH_REMATCH[1]}"
            page_num="${BASH_REMATCH[2]}"
        else
            # If no pattern match, use full filename and set page_num to empty
            document_name="$filename_no_ext"
            page_num=""
        fi
        
        # Create document-specific temp directory and copy/rename original files
        temp_document_dir="temp/$document_name"
        mkdir -p "$temp_document_dir"
        
        # Copy and rename original file to temp directory
        if [ -n "$page_num" ]; then
            # Format page number with leading zeros (4 digits)
            formatted_page_num=$(printf "%04d" "$page_num")
            temp_file="$temp_document_dir/page_${formatted_page_num}.jpg"
            cp "$jpeg_file" "$temp_file"
        else
            temp_file="$temp_document_dir/page_0001.jpg"
            cp "$jpeg_file" "$temp_file"
        fi
        
        # Create document-specific output directory and set output filename
        document_output_dir="$OUTPUT_DIR/$document_name"
        mkdir -p "$document_output_dir"
        
        if [ -n "$page_num" ]; then
            # Format page number with leading zeros (4 digits)
            formatted_page_num=$(printf "%04d" "$page_num")
            output_file="$document_output_dir/transcript_page_${formatted_page_num}.txt"
        else
            output_file="$document_output_dir/transcript_page_0001.txt"
        fi
        
        # Start timing for this page
        page_start_time=$(date +%s.%3N)
        total_files=$((total_files + 1))
        tesseract_cmd="/usr/local/bin/tesseract"
        # Run Tesseract OCR
        echo "Processing $jpeg_file -> $output_file"
        TESSDATA_PREFIX=/usr/share/tesseract-ocr/4.00/tessdata $tesseract_cmd "$jpeg_file" "${output_file%.txt}" -l vie
        
        # End timing for this page
        page_end_time=$(date +%s.%3N)
        page_duration=$(echo "$page_end_time - $page_start_time" | bc)
        
        # Check if OCR was successful
        if [ $? -eq 0 ]; then
            successful_files=$((successful_files + 1))
            echo "✓ Successfully processed $filename_no_ext (${page_duration}s)"
        else
            echo "✗ Failed to process $filename_no_ext (${page_duration}s)"
        fi
    fi
done

# Check if no files were processed
if [ $total_files -eq 0 ]; then
    echo "No PNG or JPEG files found in $INPUT_DIR"
    exit 1
fi

# Calculate total processing time and statistics
total_end_time=$(date +%s)
total_duration=$((total_end_time - total_start_time))

echo "----------------------------------------"
echo "OCR batch processing completed!"
echo "Total files processed: $total_files"
echo "Successful: $successful_files"
echo "Failed: $((total_files - successful_files))"
echo "Total processing time: ${total_duration}s"

if [ $successful_files -gt 0 ]; then
    average_time=$(echo "scale=3; $total_duration / $successful_files" | bc)
    echo "Average time per successful file: ${average_time}s"
    
    # Run post-processing if enabled and we have successful OCR results
    if [ "$RUN_POSTPROCESS" = true ]; then
        echo "----------------------------------------"
        echo "Starting post-processing of transcripts..."
        
        # Create post-processed output directory
        POSTPROCESS_OUTPUT_DIR="${OUTPUT_DIR}_cleaned"
        
        # Run the post-processing script
        if bash "$(dirname "$0")/transcript_postprocess.sh" "$OUTPUT_DIR" "$POSTPROCESS_OUTPUT_DIR"; then
            echo "Post-processing completed successfully!"
            echo "Cleaned transcripts saved to: $POSTPROCESS_OUTPUT_DIR"
        else
            echo "Post-processing failed!"
        fi
    fi
fi
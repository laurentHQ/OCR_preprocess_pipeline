#!/bin/bash

# Deskew Processor - Extract and deskew documents using skew_only mode
# Chains PDF extraction, skew correction, and organizes deskewed outputs
# Usage: ./scripts/deskew_processor.sh [OPTIONS] <input> [output_dir]

# Default options
EXTRACT_ONLY=false
KEEP_TEMP=false
VERBOSE=false

# Function to show usage
show_usage() {
    cat << 'EOF'
Deskew Processor - Extract and deskew documents

Usage: ./scripts/deskew_processor.sh [OPTIONS] <input> [output_dir]

DESCRIPTION:
    Processes PDF files or image directories to produce only deskewed images:
    1. PDF extraction (if input is PDF)
    2. Skew detection and correction only
    3. Organizes deskewed outputs to specified destination

OPTIONS:
    --extract-only          Extract PDF to images only, skip deskewing
    --keep-temp            Keep temporary extraction files
    --verbose              Show detailed processing information
    -h, --help             Show this help message

EXAMPLES:
    # Complete deskew pipeline: PDF → Images → Deskewed
    ./scripts/deskew_processor.sh input/document.pdf

    # Extract PDF to images only
    ./scripts/deskew_processor.sh --extract-only input/document.pdf

    # Deskew existing image directory
    ./scripts/deskew_processor.sh temp/pdf_pages/document

    # Custom output directory
    ./scripts/deskew_processor.sh input/document.pdf /home/ubuntu/disk_2/ml_project/base_document/output

OUTPUT STRUCTURE:
    /home/ubuntu/disk_2/ml_project/base_document/input/     - Input documents (copied if needed)
    temp/pdf_pages/document/                               - Extracted page images (if PDF input)
    /home/ubuntu/disk_2/ml_project/base_document/output/   - Deskewed images (default)

EOF
}

# Function to log messages
log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case "$level" in
        "INFO")
            echo "[$timestamp] INFO: $message"
            ;;
        "ERROR")
            echo "[$timestamp] ERROR: $message" >&2
            ;;
        "VERBOSE")
            if [ "$VERBOSE" = true ]; then
                echo "[$timestamp] DEBUG: $message"
            fi
            ;;
    esac
}

# Function to cleanup temp files
cleanup_temp() {
    local temp_dir="$1"
    if [ "$KEEP_TEMP" = false ] && [ -d "$temp_dir" ]; then
        log_message "INFO" "Cleaning up temporary files: $temp_dir"
        rm -rf "$temp_dir"
    fi
}

# Function to organize deskewed outputs
organize_deskewed_outputs() {
    local run_output_dir="$1"
    local final_output_dir="$2"
    local doc_name="$3"
    
    log_message "INFO" "Organizing deskewed outputs for: $doc_name"
    
    # Create final output directory structure
    mkdir -p "$final_output_dir/$doc_name/deskewed"
    
    # Find and copy deskewed images from run.py output
    if [ -d "$run_output_dir" ]; then
        # Look for task_2_skew_detection results
        task2_dir="$run_output_dir/task_2_skew_detection"
        
        if [ -d "$task2_dir/deskewed" ]; then
            # Copy all deskewed images
            cp "$task2_dir/deskewed"/* "$final_output_dir/$doc_name/deskewed/" 2>/dev/null
            deskewed_count=$(ls -1 "$final_output_dir/$doc_name/deskewed/" 2>/dev/null | wc -l)
            log_message "INFO" "Copied $deskewed_count deskewed images"
        fi
        
        # Copy comparisons if they exist
        if [ -d "$task2_dir/comparisons" ]; then
            mkdir -p "$final_output_dir/$doc_name/comparisons"
            cp "$task2_dir/comparisons"/* "$final_output_dir/$doc_name/comparisons/" 2>/dev/null
            comparison_count=$(ls -1 "$final_output_dir/$doc_name/comparisons/" 2>/dev/null | wc -l)
            log_message "VERBOSE" "Copied $comparison_count comparison images"
        fi
    fi
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --extract-only)
            EXTRACT_ONLY=true
            shift
            ;;
        --keep-temp)
            KEEP_TEMP=true
            shift
            ;;
        --verbose)
            VERBOSE=true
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
    echo "Error: Input file or directory is required"
    show_usage
    exit 1
fi

# Set input and output
INPUT="$1"
# Default to input directory if no custom output specified
if [ $# -eq 2 ]; then
    OUTPUT_BASE_DIR="$2"
    CUSTOM_OUTPUT=true
else
    OUTPUT_BASE_DIR="/home/ubuntu/disk_2/ml_project/base_document/input"
    CUSTOM_OUTPUT=false
fi
BASE_INPUT_DIR="/home/ubuntu/disk_2/ml_project/base_document/input"

# Validate input exists
if [ ! -e "$INPUT" ]; then
    log_message "ERROR" "Input $INPUT does not exist"
    exit 1
fi

# Create base directories if they don't exist
mkdir -p "$OUTPUT_BASE_DIR"
mkdir -p "$BASE_INPUT_DIR"

# Copy input file to base_document/input if it's not already there
if [ -f "$INPUT" ] && [[ "$INPUT" != "$BASE_INPUT_DIR"/* ]]; then
    INPUT_BASENAME=$(basename "$INPUT")
    BASE_INPUT_PATH="$BASE_INPUT_DIR/$INPUT_BASENAME"
    
    if [ ! -f "$BASE_INPUT_PATH" ]; then
        log_message "INFO" "Copying input document to base directory: $BASE_INPUT_PATH"
        cp "$INPUT" "$BASE_INPUT_PATH"
        if [ $? -eq 0 ]; then
            log_message "VERBOSE" "Successfully copied $INPUT to $BASE_INPUT_PATH"
            INPUT="$BASE_INPUT_PATH"
        else
            log_message "ERROR" "Failed to copy input file to base directory"
            exit 1
        fi
    else
        log_message "VERBOSE" "File already exists in base directory: $BASE_INPUT_PATH"
        INPUT="$BASE_INPUT_PATH"
    fi
fi

# Start total processing timer
total_start_time=$(date +%s.%3N)
log_message "INFO" "Starting deskew processing pipeline"
log_message "INFO" "Input: $INPUT"
log_message "INFO" "Output base: $OUTPUT_BASE_DIR"

# Determine processing mode and input type
if [ -f "$INPUT" ] && [[ "$INPUT" == *.pdf ]]; then
    # PDF file input
    INPUT_TYPE="pdf"
    PDF_FILE="$INPUT"
    PDF_BASENAME=$(basename "$PDF_FILE" .pdf)
    TEMP_DIR="temp/pdf_pages/$PDF_BASENAME"
    IMAGE_DIR="$TEMP_DIR"
    
    log_message "VERBOSE" "Detected PDF input: $PDF_FILE"
    log_message "VERBOSE" "Extraction directory: $TEMP_DIR"
    
elif [ -d "$INPUT" ]; then
    # Directory input (should contain images)
    INPUT_TYPE="directory"
    IMAGE_DIR="$INPUT"
    TEMP_DIR=""
    
    log_message "VERBOSE" "Detected directory input: $IMAGE_DIR"
    
else
    log_message "ERROR" "Input must be a PDF file or directory containing images"
    exit 1
fi

# Set document name and output directory
if [ "$INPUT_TYPE" = "pdf" ]; then
    DOC_NAME="$PDF_BASENAME"
    RUN_OUTPUT_DIR="temp/deskew_output/$DOC_NAME"
else
    DOC_NAME=$(basename "$INPUT")
    RUN_OUTPUT_DIR="temp/deskew_output/$DOC_NAME"
fi

log_message "VERBOSE" "Document name: $DOC_NAME"
log_message "VERBOSE" "Run output directory: $RUN_OUTPUT_DIR"

# Phase 1: PDF Extraction (if needed and not extract-only)
if [ "$INPUT_TYPE" = "pdf" ]; then
    log_message "INFO" "Phase 1: Extracting PDF to images"
    
    if ! bash "$(dirname "$0")/extract_pdf_images.sh" "$PDF_FILE" "$TEMP_DIR"; then
        log_message "ERROR" "PDF extraction failed"
        exit 1
    fi
    
    if [ "$EXTRACT_ONLY" = true ]; then
        log_message "INFO" "Extraction completed. Images saved to: $TEMP_DIR"
        exit 0
    fi
fi

# Phase 2: Deskew Processing using run.py skew_only mode
if [ "$EXTRACT_ONLY" = false ]; then
    log_message "INFO" "Phase 2: Deskew processing using skew_only mode"
    
    # Create temporary output directory for run.py
    mkdir -p "$RUN_OUTPUT_DIR"
    
    # Run the deskewing using run.py with skew_only mode (bypass deduplication)
    if ! python run.py --mode skew_only --input "$IMAGE_DIR" --output "$RUN_OUTPUT_DIR" --allow-duplicates; then
        log_message "ERROR" "Deskew processing failed"
        cleanup_temp "$TEMP_DIR"
        exit 1
    fi
    
    # Phase 3: Organize deskewed outputs to final destination
    log_message "INFO" "Phase 3: Organizing deskewed outputs"
    
    if [ "$CUSTOM_OUTPUT" = false ]; then
        # Move deskewed images directly to input/{document_name}/deskewed/
        FINAL_DESKEW_DIR="$OUTPUT_BASE_DIR/$DOC_NAME/deskewed"
        log_message "INFO" "Moving deskewed images to input directory: $FINAL_DESKEW_DIR"
        
        # Create destination directory
        mkdir -p "$FINAL_DESKEW_DIR"
        
        # Find and move deskewed images from worker directories
        log_message "VERBOSE" "Searching for deskewed images in worker directories..."
        deskewed_count=0
        comparison_count=0
        
        # Collect deskewed images from all worker directories
        for worker_dir in temp/worker_*_page_*.png; do
            if [ -d "$worker_dir/task_2_skew_detection/deskewed" ]; then
                mv "$worker_dir/task_2_skew_detection/deskewed"/* "$FINAL_DESKEW_DIR/" 2>/dev/null
                deskewed_count=$((deskewed_count + $(ls -1 "$worker_dir/task_2_skew_detection/deskewed/" 2>/dev/null | wc -l || echo 0)))
            fi
            
            # Also collect comparison images
            if [ -d "$worker_dir/task_2_skew_detection/comparisons" ]; then
                mkdir -p "$OUTPUT_BASE_DIR/$DOC_NAME/comparisons"
                cp "$worker_dir/task_2_skew_detection/comparisons"/* "$OUTPUT_BASE_DIR/$DOC_NAME/comparisons/" 2>/dev/null
                comparison_count=$((comparison_count + $(ls -1 "$worker_dir/task_2_skew_detection/comparisons/" 2>/dev/null | wc -l || echo 0)))
            fi
        done
        
        # Final count of moved files
        actual_deskewed_count=$(ls -1 "$FINAL_DESKEW_DIR/" 2>/dev/null | wc -l)
        log_message "INFO" "Moved $actual_deskewed_count deskewed images to: $FINAL_DESKEW_DIR"
        
        if [ $comparison_count -gt 0 ]; then
            log_message "INFO" "Copied $comparison_count comparison images"
        fi
    else
        # Use original organize function for custom output paths
        organize_deskewed_outputs "$RUN_OUTPUT_DIR/$DOC_NAME" "$OUTPUT_BASE_DIR" "$DOC_NAME"
    fi
fi

# Phase 4: Cleanup (if not keeping temp files)
if [ -n "$TEMP_DIR" ]; then
    cleanup_temp "$TEMP_DIR"
fi

# Clean up temporary run output directory
if [ "$KEEP_TEMP" = false ]; then
    rm -rf "$RUN_OUTPUT_DIR"
fi

# Calculate total processing time
total_end_time=$(date +%s.%3N)
total_duration=$(echo "$total_end_time - $total_start_time" | bc)

# Final summary
echo "========================================"
log_message "INFO" "Deskew processing pipeline completed!"
log_message "INFO" "Total processing time: ${total_duration}s"

if [ "$EXTRACT_ONLY" = true ]; then
    log_message "INFO" "Images extracted to: $IMAGE_DIR"
else
    if [ "$CUSTOM_OUTPUT" = false ]; then
        log_message "INFO" "Deskewed images saved to: $OUTPUT_BASE_DIR/$DOC_NAME/deskewed"
    else
        log_message "INFO" "Deskewed images saved to: $OUTPUT_BASE_DIR/$DOC_NAME/deskewed"
    fi
fi

echo "========================================"
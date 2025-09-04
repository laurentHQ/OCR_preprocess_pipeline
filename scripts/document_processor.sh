#!/bin/bash

# Document Processor CLI - Unified PDF to OCR Processing Pipeline
# Chains PDF extraction and OCR batch processing with various options
# Usage: ./scripts/document_processor.sh [OPTIONS] <input> [output_dir]

# Default options
EXTRACT_ONLY=false
OCR_ONLY=true
NO_POSTPROCESS=true
KEEP_TEMP=false
VERBOSE=false
PARALLEL_WORKERS=auto

# Function to show usage
show_usage() {
    cat << 'EOF'
Document Processor CLI - Unified PDF to OCR Processing Pipeline

Usage: ./scripts/document_processor.sh [OPTIONS] <input> [output_dir]

DESCRIPTION:
    Processes PDF files or image directories through the complete OCR pipeline:
    1. PDF extraction (if input is PDF)
    2. OCR batch processing with Tesseract
    3. Optional post-processing and cleanup

OPTIONS:
    --extract-only          Extract PDF to images only, skip OCR
    --ocr-only              Skip extraction, run OCR on existing images
    --no-postprocess        Skip post-processing of OCR transcripts  
    --keep-temp            Keep temporary extraction files
    --verbose              Show detailed processing information
    --workers N            Number of parallel workers for OCR (default: auto-detect)
    -h, --help             Show this help message

EXAMPLES:
    # Complete pipeline: PDF → Images → OCR → Post-processing
    ./scripts/document_processor.sh input/document.pdf

    # Extract PDF to images only
    ./scripts/document_processor.sh --extract-only input/document.pdf

    # OCR existing image directory
    ./scripts/document_processor.sh --ocr-only temp/pdf_pages/document

    # Full pipeline with custom output directory
    ./scripts/document_processor.sh input/document.pdf output/my_results

    # Skip post-processing
    ./scripts/document_processor.sh --no-postprocess input/document.pdf

    # OCR with 4 parallel workers
    ./scripts/document_processor.sh --workers 4 input/document.pdf

OUTPUT STRUCTURE:
    /home/ubuntu/disk_2/ml_project/base_document/input/     - Input documents (copied if needed)
    temp/pdf_pages/document/                               - Extracted page images (if PDF input)
    /home/ubuntu/disk_2/ml_project/base_document/output/   - OCR transcripts (default)
    /home/ubuntu/disk_2/ml_project/base_document/output/   - Post-processed transcripts (if enabled)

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

# Function to detect optimal worker count
detect_workers() {
    local cpu_cores=$(nproc 2>/dev/null || echo 4)
    local optimal_workers=$((cpu_cores > 8 ? 8 : cpu_cores))
    echo $optimal_workers
}

# Function to process a single image with OCR
process_single_ocr() {
    local input_file="$1"
    local output_file="$2"
    local page_start_time=$(date +%s.%3N)
    
    # Run Tesseract OCR
    local tesseract_cmd="/usr/local/bin/tesseract"
    TESSDATA_PREFIX=/usr/share/tesseract-ocr/4.00/tessdata $tesseract_cmd "$input_file" "${output_file%.txt}" -l vie
    
    local exit_code=$?
    local page_end_time=$(date +%s.%3N)
    local page_duration=$(echo "$page_end_time - $page_start_time" | bc)
    
    local basename=$(basename "$input_file" .png)
    if [ $exit_code -eq 0 ]; then
        echo "✓ Successfully processed $basename (${page_duration}s)"
        return 0
    else
        echo "✗ Failed to process $basename (${page_duration}s)"
        return 1
    fi
}

# Function to run parallel OCR processing
run_parallel_ocr() {
    local input_dir="$1"
    local output_dir="$2"
    local workers="$3"
    
    log_message "INFO" "Starting parallel OCR processing with $workers workers"
    
    # Create output directory
    mkdir -p "$output_dir"
    
    # Initialize counters
    local total_files=0
    local successful_files=0
    local start_time=$(date +%s)
    
    # Create array of PNG files to process
    local png_files=()
    for png_file in "$input_dir"/page_*.png; do
        if [ -f "$png_file" ]; then
            png_files+=("$png_file")
            total_files=$((total_files + 1))
        fi
    done
    
    if [ $total_files -eq 0 ]; then
        log_message "ERROR" "No PNG files found in $input_dir"
        return 1
    fi
    
    log_message "INFO" "Found $total_files PNG files to process"
    
    # Process files in parallel using background processes
    local active_jobs=0
    local job_pids=()
    
    for png_file in "${png_files[@]}"; do
        # Extract page number from filename (e.g., page_0001.png -> 0001)
        local basename=$(basename "$png_file" .png)
        local page_num=${basename#page_}
        local output_file="$output_dir/transcript_page_${page_num}.txt"
        
        # Wait if we've reached the worker limit
        while [ $active_jobs -ge $workers ]; do
            # Check for completed jobs
            for i in "${!job_pids[@]}"; do
                local pid="${job_pids[i]}"
                if ! kill -0 "$pid" 2>/dev/null; then
                    # Job completed, remove from array
                    wait "$pid"
                    local exit_status=$?
                    if [ $exit_status -eq 0 ]; then
                        successful_files=$((successful_files + 1))
                    fi
                    unset job_pids[i]
                    active_jobs=$((active_jobs - 1))
                fi
            done
            # Compact the array
            job_pids=("${job_pids[@]}")
            sleep 0.1
        done
        
        # Start new background job
        (
            log_message "VERBOSE" "Worker starting: $basename"
            process_single_ocr "$png_file" "$output_file"
        ) &
        
        local bg_pid=$!
        job_pids+=("$bg_pid")
        active_jobs=$((active_jobs + 1))
        
        echo "🔄 Processing $basename (worker $active_jobs/$workers)"
    done
    
    # Wait for all remaining jobs to complete
    log_message "INFO" "Waiting for remaining workers to complete..."
    for pid in "${job_pids[@]}"; do
        wait "$pid"
        local exit_status=$?
        if [ $exit_status -eq 0 ]; then
            successful_files=$((successful_files + 1))
        fi
    done
    
    # Calculate timing and statistics
    local end_time=$(date +%s)
    local total_duration=$((end_time - start_time))
    local failed_files=$((total_files - successful_files))
    
    echo "============================================================"
    echo "📊 OCR PROCESSING SUMMARY"
    echo "============================================================"
    echo "👥 Workers: $workers"
    echo "📄 Total files: $total_files"
    echo "✅ Successful: $successful_files"
    echo "❌ Failed: $failed_files"
    echo "⏱️  Total time: ${total_duration} seconds"
    
    if [ $successful_files -gt 0 ]; then
        local average_time=$(echo "scale=2; $total_duration / $successful_files" | bc)
        echo "⏱️  Average time per file: ${average_time} seconds"
        
        # Calculate speedup factor (approximate)
        local sequential_estimate=$((successful_files * 5)) # Assume ~5s per file sequentially
        local speedup=$(echo "scale=2; $sequential_estimate / $total_duration" | bc)
        echo "🚀 Speedup factor: ${speedup}x"
    fi
    
    echo ""
    echo "📁 OCR transcripts saved to: $output_dir"
    echo "🎉 Processing completed!"
    echo "============================================================"
    
    if [ $failed_files -gt 0 ]; then
        log_message "ERROR" "$failed_files files failed to process"
        return 1
    fi
    
    return 0
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --extract-only)
            EXTRACT_ONLY=true
            shift
            ;;
        --ocr-only)
            OCR_ONLY=true
            shift
            ;;
        --no-postprocess)
            NO_POSTPROCESS=true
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
        --workers)
            PARALLEL_WORKERS="$2"
            shift 2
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
OUTPUT_BASE_DIR="${2:-/home/ubuntu/disk_2/ml_project/base_document/output}"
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
            # Update INPUT to point to the copied file for processing
            INPUT="$BASE_INPUT_PATH"
        else
            log_message "ERROR" "Failed to copy input file to base directory"
            exit 1
        fi
    else
        log_message "VERBOSE" "File already exists in base directory: $BASE_INPUT_PATH"
        # Use the existing file in base directory
        INPUT="$BASE_INPUT_PATH"
    fi
fi

# Start total processing timer
total_start_time=$(date +%s.%3N)
log_message "INFO" "Starting document processing pipeline"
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

# Set output directory based on input
if [ "$INPUT_TYPE" = "pdf" ]; then
    OUTPUT_DIR="$OUTPUT_BASE_DIR/$PDF_BASENAME"
else
    # Handle different directory input patterns
    if [[ "$INPUT" == */input/*/deskewed ]]; then
        # Pattern: /path/to/input/{document_name}/deskewed -> extract document_name
        PARENT_DIR=$(dirname "$INPUT")
        DOC_NAME=$(basename "$PARENT_DIR")
        OUTPUT_DIR="$OUTPUT_BASE_DIR/$DOC_NAME"
        log_message "VERBOSE" "Detected deskewed folder input, document name: $DOC_NAME"
    elif [[ "$INPUT" == */input/* ]]; then
        # Pattern: /path/to/input/{document_name} -> extract document_name
        DOC_NAME=$(basename "$INPUT")
        OUTPUT_DIR="$OUTPUT_BASE_DIR/$DOC_NAME"
        log_message "VERBOSE" "Detected input folder, document name: $DOC_NAME"
    else
        # Fallback: use directory basename
        DOC_NAME=$(basename "$INPUT")
        OUTPUT_DIR="$OUTPUT_BASE_DIR/$DOC_NAME"
        log_message "VERBOSE" "Using directory basename as document name: $DOC_NAME"
    fi
fi

log_message "INFO" "Document name: ${DOC_NAME:-$PDF_BASENAME}"
log_message "INFO" "OCR output directory: $OUTPUT_DIR"

# Phase 1: PDF Extraction (if needed and not OCR-only)
if [ "$INPUT_TYPE" = "pdf" ] && [ "$OCR_ONLY" = false ]; then
    log_message "INFO" "Phase 1: Extracting PDF to images"
    
    if ! bash "$(dirname "$0")/extract_pdf_images.sh" "$PDF_FILE" "$TEMP_DIR"; then
        log_message "ERROR" "PDF extraction failed"
        exit 1
    fi
    
    if [ "$EXTRACT_ONLY" = true ]; then
        # Move extracted images to base_document/input/{document_name}/
        FINAL_IMAGE_DIR="$BASE_INPUT_DIR/$PDF_BASENAME"
        log_message "INFO" "Moving extracted images to: $FINAL_IMAGE_DIR"
        
        # Create destination directory
        mkdir -p "$FINAL_IMAGE_DIR"
        
        # Move images from temp to final destination
        if [ -d "$TEMP_DIR" ] && [ "$(ls -A "$TEMP_DIR" 2>/dev/null)" ]; then
            mv "$TEMP_DIR"/* "$FINAL_IMAGE_DIR/"
            if [ $? -eq 0 ]; then
                log_message "INFO" "Successfully moved images to: $FINAL_IMAGE_DIR"
                # Clean up temp directory
                cleanup_temp "$TEMP_DIR"
                log_message "INFO" "Extraction completed. Images saved to: $FINAL_IMAGE_DIR"
            else
                log_message "ERROR" "Failed to move images to final destination"
                exit 1
            fi
        else
            log_message "ERROR" "No images found in temp directory: $TEMP_DIR"
            exit 1
        fi
        exit 0
    fi
fi

# Phase 2: OCR Processing (if not extract-only)
if [ "$EXTRACT_ONLY" = false ]; then
    log_message "INFO" "Phase 2: OCR processing"
    
    # Determine number of workers
    if [ "$PARALLEL_WORKERS" = "auto" ]; then
        WORKERS=$(detect_workers)
        log_message "INFO" "Auto-detected $WORKERS CPU cores, using $WORKERS workers"
    else
        WORKERS="$PARALLEL_WORKERS"
        log_message "INFO" "Using $WORKERS workers as specified"
    fi
    
    # Run parallel OCR processing
    if ! run_parallel_ocr "$IMAGE_DIR" "$OUTPUT_DIR" "$WORKERS"; then
        log_message "ERROR" "OCR processing failed"
        cleanup_temp "$TEMP_DIR"
        exit 1
    fi
    
    # Run post-processing if enabled and we have successful OCR results
    if [ "$NO_POSTPROCESS" = false ] && [ -d "$OUTPUT_DIR" ] && ls "$OUTPUT_DIR"/transcript_page_*.txt 1> /dev/null 2>&1; then
        log_message "INFO" "Phase 3: Post-processing transcripts"
        
        # Create post-processed output directory
        POSTPROCESS_OUTPUT_DIR="${OUTPUT_DIR}_cleaned"
        
        # Run the post-processing script
        if bash "$(dirname "$0")/transcript_postprocess.sh" "$OUTPUT_DIR" "$POSTPROCESS_OUTPUT_DIR"; then
            log_message "INFO" "Post-processing completed successfully!"
            log_message "INFO" "Cleaned transcripts saved to: $POSTPROCESS_OUTPUT_DIR"
        else
            log_message "ERROR" "Post-processing failed!"
        fi
    fi
fi

# Final Phase: Cleanup (if not keeping temp files)
if [ -n "$TEMP_DIR" ]; then
    cleanup_temp "$TEMP_DIR"
fi

# Calculate total processing time
total_end_time=$(date +%s.%3N)
total_duration=$(echo "$total_end_time - $total_start_time" | bc)

# Final summary
echo "========================================"
log_message "INFO" "Document processing pipeline completed!"
log_message "INFO" "Total processing time: ${total_duration}s"

if [ "$EXTRACT_ONLY" = true ]; then
    log_message "INFO" "Images extracted to: $IMAGE_DIR"
else
    log_message "INFO" "OCR transcripts saved to: $OUTPUT_DIR"
    if [ "$NO_POSTPROCESS" = false ]; then
        log_message "INFO" "Cleaned transcripts saved to: ${OUTPUT_DIR}_cleaned"
    fi
fi

echo "========================================"
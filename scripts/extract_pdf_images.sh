#!/bin/bash

# PDF to Images Extraction Script
# Converts PDF files to page images for OCR processing
# Usage: ./scripts/extract_pdf_images.sh <pdf_file> [output_dir]

# Function to show usage
show_usage() {
    echo "Usage: $0 <pdf_file> [output_dir]"
    echo ""
    echo "Examples:"
    echo "  $0 input/document.pdf                    # Extracts to temp/pdf_pages/document/"
    echo "  $0 input/document.pdf output/my_images   # Extracts to custom directory"
    echo ""
    echo "The extracted images will have filenames like: page_0001.png, page_0002.png, etc."
}

# Check arguments
if [ $# -lt 1 ]; then
    echo "Error: PDF file is required"
    show_usage
    exit 1
fi

# Check for help flag
if [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; then
    show_usage
    exit 0
fi

# Set input PDF file
PDF_FILE="$1"

# Check if PDF file exists
if [ ! -f "$PDF_FILE" ]; then
    echo "Error: PDF file $PDF_FILE does not exist"
    exit 1
fi

# Check if it's actually a PDF file
if [[ ! "$PDF_FILE" == *.pdf ]]; then
    echo "Error: File $PDF_FILE is not a PDF file"
    exit 1
fi

# Set output directory
if [ $# -eq 2 ]; then
    OUTPUT_DIR="$2"
else
    # Auto-generate output directory
    pdf_basename=$(basename "$PDF_FILE" .pdf)
    OUTPUT_DIR="temp/pdf_pages/$pdf_basename"
fi

echo "Extracting images from PDF..."
echo "Input PDF: $PDF_FILE"
echo "Output directory: $OUTPUT_DIR"
echo "----------------------------------------"

# Create output directory
mkdir -p "$OUTPUT_DIR"

# Start timing
start_time=$(date +%s.%3N)

# Convert PDF to images using the pipeline's ingestion utility
python3 -c "
from utils.ingestion import convert_pdf_to_images
import sys
import os

pdf_file = '$PDF_FILE'
output_dir = '$OUTPUT_DIR'

try:
    print(f'Processing PDF: {pdf_file}')
    image_paths = convert_pdf_to_images(pdf_file, output_dir)
    
    page_count = len(image_paths)
    
    print(f'Successfully extracted {page_count} pages')
    print(f'Images saved to: {output_dir}')
    print('----------------------------------------')
    print('You can now run OCR batch processing with:')
    print(f'bash scripts/ocr_batch_process.sh \"{output_dir}\"')
    
except Exception as e:
    print(f'Error extracting PDF: {e}', file=sys.stderr)
    sys.exit(1)
"

# End timing and show results
end_time=$(date +%s.%3N)
duration=$(echo "$end_time - $start_time" | bc)

# Check if extraction was successful
if [ $? -eq 0 ]; then
    echo ""
    echo "✓ PDF extraction completed successfully!"
    echo "Processing time: ${duration}s"
    echo "Next step: Run OCR batch processing with:"
    echo "bash scripts/ocr_batch_process.sh \"$OUTPUT_DIR\""
else
    echo "✗ PDF extraction failed!"
    echo "Processing time: ${duration}s"
    exit 1
fi
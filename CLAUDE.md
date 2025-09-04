# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is an intelligent document processing pipeline for OCR preprocessing that converts raw document images/PDFs into optimized versions ready for OCR. The pipeline includes parallel processing, automatic quality optimization, and comprehensive image enhancement.

## Main Commands

### Running the Pipeline
```bash
# Basic usage - process all files in input folder
python run.py

# Use specific number of workers for parallel processing
python run.py --workers 4

# Run only specific processing steps
python run.py --mode skew_only
python run.py --mode crop_only
python run.py --mode orient_only
python run.py --mode with_segmentation

# Use custom folders
python run.py --input my_docs --output results

# Debug mode (bypass deduplication)
python run.py --allow-duplicates
```

### Batch Processing
```bash
# Use the batch script for processing multiple files
bash scripts/ocr_batch_process.sh
```

### Installing Dependencies
```bash
pip install -r requirements.txt
```

## Architecture Overview

### Core Components
- **`run.py`**: Main entry point with parallel processing and quality optimization
- **`document_processing_pipeline.py`**: Core pipeline orchestrator
- **`pipeline_config.py`**: General pipeline configuration
- **`document_specific_config.py`**: Document-specific quality optimization rules

### Task System
The pipeline uses a modular task system located in `tasks/`:

1. **Task 1**: Orientation correction (detect upside-down/sideways pages)
2. **Task 2**: Skew detection and correction
3. **Task 3**: Document cropping (remove borders, punch holes, scanner edges)
4. **Task 4**: Size/DPI standardization (250 DPI for optimal OCR)
5. **Task 5**: Noise reduction and denoising
6. **Task 6**: Contrast and brightness enhancement
7. **Task 7**: Multi-page segmentation (NEW - splits double-page scans)
8. **Task 8**: Color handling (preserves stamps/signatures, converts text to grayscale)
9. **Task 9**: Document deduplication
10. **Task 10**: Language detection
11. **Task 11**: Metadata extraction
12. **Task 12**: Output specifications

### Key Architectural Patterns

- **Parallel Processing**: Uses `concurrent.futures.ProcessPoolExecutor` for multi-worker processing
- **Quality Optimization**: Automatic detection and configuration for problematic documents (blur prevention, gray background fixes)
- **Task Dependencies**: Each task specifies dependencies via the `TaskManager`
- **Modular Design**: Individual tasks can be run independently or in specific combinations
- **Ingestion System**: PDF-to-image conversion with deduplication via `utils/ingestion.py`

### Processing Modes
```python
# Available modes in pipeline_config.py
EXECUTION_MODES = {
    "full_pipeline": [1, 2, 3, 4, 5, 6],
    "skew_only": [2],
    "crop_only": [3], 
    "orient_only": [1],
    "with_dpi_standardization": [1, 2, 3, 4],
    "with_denoising": [1, 2, 3, 4, 5],
    "with_enhancement": [1, 2, 3, 4, 5, 6],
    "segmentation_only": [7],
    "with_segmentation": [1, 2, 3, 4, 5, 6, 7, 8]
}
```

### Directory Structure
```
input/           # Place documents here for processing
output/          # Processed results with comparison images
temp/            # Temporary processing files (can be cleaned)
tasks/           # Individual processing task modules
utils/           # Utility modules (ingestion, etc.)
```

### Quality Optimization System

The pipeline automatically applies different configurations based on document characteristics:

- **Clean Documents**: Full processing with all enhancements
- **Problematic Documents**: Conservative processing (defined in `document_specific_config.py`)
  - Prevents blur artifacts
  - Fixes gray background issues
  - Reduces aggressive denoising

### Testing Individual Tasks
```bash
# Each task can be tested independently (check task files for test functions)
python -c "from tasks.task_1_orientation_correction import OrientationCorrectionTask; task = OrientationCorrectionTask(); task.test_orientation_correction('input/test.png')"
```

### Configuration Files

- **`pipeline_config.py`**: Main pipeline settings, task definitions, execution modes
- **`document_specific_config.py`**: Quality optimization rules for different document types
  - `CONSERVATIVE_CONFIG`: For blur-prone documents
  - `CLEAN_DOCUMENT_CONFIG`: For high-quality documents

### Dependencies
- OpenCV (cv2) - Core image processing
- NumPy - Numerical operations
- PIL/Pillow - Image handling
- pdf2image - PDF to image conversion
- PyMuPDF (fitz) - Fast PDF processing
- pytesseract - OCR for language detection
- scikit-image - Advanced image processing
- matplotlib - Visualization and comparisons

## Development Notes

- The pipeline maintains detailed logs for each processing run
- Comparison images are automatically generated for quality assessment  
- The system uses worker-based parallel processing with automatic CPU detection
- Deduplication system prevents reprocessing identical documents
- All tasks support both single-page and batch processing
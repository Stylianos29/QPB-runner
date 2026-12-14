#!/bin/bash -l

################################################################################
# batch_process_invert_solutions.sh.sh
#
# Description: This script generates parameters and data files for mesons main
# program the "qpb" project. It takes care of validating directories,
# constructing parameter files from templates, and submits jobs to the cluster
# using mpirun for execution.
#
# Purpose:
# - This script processes binary invert solution files from specified directory.
# - It generates parameters files and output data files by replacing
#   placeholders in a template and executing a job with them.
# - The script supports user customization through positional arguments,
#   allowing users to specify the invert solution directory, remove previously
#   past generated files, and display a usage guide.
#
# Usage:
# - To run the script normally: ./data_files_generation.sh
#
# - To specify a custom invert solution directory: ./data_files_generation.sh -p
#   /path/to/invert_solutions
#
# - To remove generated files inside the PARAMETERS_FILES_DIRECTORY and
#   MESONS_DATA_FILES_DIRECTORY: ./data_files_generation.sh -r
#
# - To display usage information: ./data_files_generation.sh -u
#
# - To provide fallback lattice dimensions: ./data_files_generation.sh
#   -dim "48 24 24 24"
#
# Lattice dimensions:
# - The "Dimensions" of each invert solution file "<name>.dat" are taken from
#   the parameters file of the invert job that produced it,
#   "../../invert/runner/params_files/params_<name>.ini", relative to the
#   directory the script is run from. This assumes the standard layout: this
#   script in "<main program>/mesons/batch_processing_invert_solutions/" and
#   the invert runner in "<main program>/invert/runner/".
# - Only if that parameters file does not exist, the "-dim" value is used
#   instead; without "-dim" the solution file is skipped with a warning.
# - If that parameters file exists but has no valid "Dimensions" line, an error
#   is printed and the solution file is skipped; "-dim" is not used then.
#
# Note:
# - Ensure the directories and files involved are correctly set up before
#   running the script.
# - Run the script from its own directory, since all paths are relative to it.
################################################################################

#SBATCH --job-name=data_files_generation
#SBATCH --nodes=1
#SBATCH --time=01:00:00
#SBATCH --error=data_files_generation.err
#SBATCH --output=data_files_generation.txt
#SBATCH --ntasks-per-node=16
#SBATCH --partition=p100


# Default invert solutions directory, used when no "-p" path is passed
# NOTE: Set by "update.sh -p <path>"; kept unchanged by "update.sh" without "-p"
DEFAULT_INVERT_SOLUTIONS_DIRECTORY="${HOME}/scratch/invert_solutions_files/Chebyshev"


module purge
module load Anaconda3
module load GSL
module load gompi


check_if_directory_exists() {
    local directory="$1"
    local create_if_missing="$2"
    
    if [ ! -d "$directory" ]; then
        echo "Directory '$directory' does not exist."
        
        if [ "$create_if_missing" = true ]; then
            mkdir -p "$directory"
            echo "Directory '$directory' was created."
        else
            echo "Directory '$directory' was not created."
            exit 1
        fi
    fi
}

# Display usage information
show_usage() {
    echo "Usage: $0 [options]"
    echo "Options:"
    echo "  -p, --path      Specify the path to the INVERT_SOLUTIONS_DIRECTORY"
    echo "  -r, --remove    Remove all files inside PARAMETERS_FILES_DIRECTORY"\
" and MESONS_DATA_FILES_DIRECTORY"
    echo "  -u, --usage     Show this usage information"
    echo "  -dim \"T X Y Z\"  Lattice dimensions, e.g. \"48 24 24 24\", used only"\
" for solution files without a matching invert parameters file"
    exit 0
}

# Check that a value consists of exactly 4 positive integers separated by
# whitespace, and print it normalized to single spaces
normalize_lattice_dimensions() {
    local value
    value=$(echo $1)  # Collapse all whitespace to single spaces
    if [[ "$value" =~ ^[1-9][0-9]*( [1-9][0-9]*){3}$ ]]; then
        echo "$value"
        return 0
    fi
    return 1
}

# Parse command-line arguments
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -p|--path)
            INVERT_SOLUTIONS_DIRECTORY="$2"
            shift 2
            ;;
        -r|--remove)
            REMOVE_FILES=true
            shift
            ;;
        -u|--usage)
            show_usage
            ;;
        -dim)
            FALLBACK_LATTICE_DIMENSIONS="$2"
            if [ -z "$FALLBACK_LATTICE_DIMENSIONS" ]; then
                echo "ERROR: '-dim' needs a value, e.g. -dim \"48 24 24 24\"."
                exit 1
            fi
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            show_usage
            ;;
    esac
done

# Set default value for INVERT_SOLUTIONS_DIRECTORY if not set by user
if [ -z "$INVERT_SOLUTIONS_DIRECTORY" ]; then
    INVERT_SOLUTIONS_DIRECTORY="$DEFAULT_INVERT_SOLUTIONS_DIRECTORY"
fi
check_if_directory_exists "$INVERT_SOLUTIONS_DIRECTORY" false

# Check the fallback lattice dimensions, if provided
if [ -n "$FALLBACK_LATTICE_DIMENSIONS" ]; then
    FALLBACK_LATTICE_DIMENSIONS=$(normalize_lattice_dimensions \
                                            "$FALLBACK_LATTICE_DIMENSIONS") || {
        echo "ERROR: Invalid '-dim' value. It must be 4 positive integers, e.g."\
" \"48 24 24 24\"."
        exit 1
    }
fi

# Parameters files of the invert jobs, from which the lattice dimensions of the
# invert solution files are taken (standard layout, relative to this script)
INVERT_PARAMETERS_FILES_DIRECTORY="../../invert/runner/params_files"
if [ ! -d "$INVERT_PARAMETERS_FILES_DIRECTORY" ]; then
    echo "WARNING: Invert parameters files directory"\
" '$INVERT_PARAMETERS_FILES_DIRECTORY' does not exist; only the '-dim' value,"\
" if provided, can be used for the lattice dimensions."
    echo # new line
fi

PARAMETERS_FILES_DIRECTORY="./parameters_files"
check_if_directory_exists "$PARAMETERS_FILES_DIRECTORY" true

MESONS_DATA_FILES_DIRECTORY="./mesons_data_files"
check_if_directory_exists "$MESONS_DATA_FILES_DIRECTORY" true

# Remove all files inside PARAMETERS_FILES_DIRECTORY and
# MESONS_DATA_FILES_DIRECTORY if requested
if [ "$REMOVE_FILES" = true ]; then
    rm -rf "$PARAMETERS_FILES_DIRECTORY"/*
    rm -rf "$MESONS_DATA_FILES_DIRECTORY"/*
    echo "All files inside '$PARAMETERS_FILES_DIRECTORY' " \
"and '$MESONS_DATA_FILES_DIRECTORY' have been removed."
    echo # new line
fi

# Loop over all files inside subdirectory
for invert_solution_file_path in "$INVERT_SOLUTIONS_DIRECTORY/"*; do

    if [ ! -f "$invert_solution_file_path" ]; then
        continue
    fi

    invert_solution_filename=$(basename "$invert_solution_file_path")

    # Find the lattice dimensions: from the parameters file of the invert job
    # that produced this solution file, or else from the "-dim" fallback
    invert_parameters_file_path="$INVERT_PARAMETERS_FILES_DIRECTORY"
    invert_parameters_file_path+="/params_${invert_solution_filename%.dat}.ini"
    if [ -f "$invert_parameters_file_path" ]; then
        dimensions_line=$(grep -m 1 -E '^[[:space:]]*Dimensions[[:space:]]*=' \
                                                "$invert_parameters_file_path")
        dimensions_value="${dimensions_line#*=}"
        dimensions_value="${dimensions_value%%;*}"
        lattice_dimensions=$(normalize_lattice_dimensions "$dimensions_value")\
        || {
            echo "ERROR: No valid 'Dimensions' line in"\
" '$invert_parameters_file_path'; '$invert_solution_filename' was skipped."
            echo # new line
            continue
        }
        if [ -n "$FALLBACK_LATTICE_DIMENSIONS" ] \
            && [ "$FALLBACK_LATTICE_DIMENSIONS" != "$lattice_dimensions" ]; then
            echo "WARNING: '-dim' value '$FALLBACK_LATTICE_DIMENSIONS' differs"\
" from '$lattice_dimensions' in '$invert_parameters_file_path'; the latter is"\
" used for '$invert_solution_filename'."
        fi
    elif [ -n "$FALLBACK_LATTICE_DIMENSIONS" ]; then
        lattice_dimensions="$FALLBACK_LATTICE_DIMENSIONS"
        echo "WARNING: No invert parameters file '$invert_parameters_file_path';"\
" the '-dim' value '$lattice_dimensions' is used for"\
" '$invert_solution_filename'."
    else
        echo "WARNING: No invert parameters file '$invert_parameters_file_path'"\
" and no '-dim' value; '$invert_solution_filename' was skipped."
        echo # new line
        continue
    fi

    parameters_file_path="$PARAMETERS_FILES_DIRECTORY"
    parameters_file_path+="/params_${invert_solution_filename%.dat}.ini"

    output_data_file_path="$MESONS_DATA_FILES_DIRECTORY"
    output_data_file_path+="/${invert_solution_filename}"
    
    # Construct specific parameters files by passing the invert binary solution
    # file path and the output data file path
    cat ./_params.ini_ | sed \
        -e "s@_INVERT_BINARY_SOLUTION_FILE_PATH_@${invert_solution_file_path}@"\
        -e "s@_OUTPUT_DATA_FILE_@${output_data_file_path}@" \
        -e "s@_LATTICE_DIMENSIONS_@${lattice_dimensions}@" \
        > "$parameters_file_path"

    mpirun -n 8 --bind-to core --report-bindings ../mesons geom=2,2,2 \
                                                        "$parameters_file_path"

    echo # new line
done

echo "Mesons data files generation completed!"

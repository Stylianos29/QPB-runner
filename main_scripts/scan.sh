#!/bin/bash

################################################################################
# scan.sh - Script for submitting a parameter scan of a qpb main program as a
# set of SLURM jobs.
#
# The script is copied by "setup.sh" into a directory next to the main
# program's executable, together with "input.txt", "run.sh" and the empty
# parameters file "_params.ini_" of that main program. It is meant to be run
# from that directory, after "input.txt" has been filled in:
#
#   ./scan.sh [-r|--remove] [-h|--help]
#
# Using the settings of "input.txt", the script:
#   1. Validates the paths of the main program's executable, the empty
#      parameters file, the gauge links configurations directory and, for
#      "invert" and "kernel-modes" main programs, the solution files directory
#      and the parent directory of the modes files, respectively. The
#      parameters files and log files directories are created if they do not
#      exist.
#   2. Derives the parameters that follow from the paths: the overlap operator
#      method and main program type from the script's own directory path, and
#      the QCD beta value and lattice dimensions from the gauge links
#      configurations directory path.
#   3. Builds the set of values of each of the up to 3 varying iterable
#      parameters, from either an explicit array or a "[start end step]"
#      range, and applies the updated values of the constant ones.
#   4. Fills a template parameters file with every constant value, and then,
#      for each combination of the varying values (3 nested loops), fills a
#      copy of it with the varying values and submits it as a job with sbatch,
#      through the job script "run.sh".
#
# The output filenames, which are shared by the parameters files, the job log
# files and the solution files, are built from the labels and values of the
# parameters requested to be printed, followed by those of the varying ones.
#
# The "kernel-modes" main program differs: only the gauge links configuration
# label may vary, and its modes files are named after the configuration files,
# "modes_<configuration file name>.dat", each with a description file
# "modes_<configuration file name>.txt" written when its job is submitted (see
# "library/kernel_modes.sh"). They are placed in a subdirectory of
# "BINARY_KERNEL_MODES_FILES_DIRECTORY" named after the kernel, created if it
# does not exist. It must hold the modes of one kernel only, which is checked
# before any job is submitted, and a job whose modes file exists or is still
# being computed is skipped, with a warning.
#
# The "KL", "Zolotarev", "Chebyshev" and "Neuberger" generic and invert main
# programs can be given these modes files to load (qpb reads them in the "KL"
# ones only so far): if "BINARY_KERNEL_MODES_FILES_DIRECTORY" is set, the modes
# file of each job, unless its "Deflation k" is 0, is found from its kernel and
# configuration and checked, and the job is skipped, with a warning, if it
# cannot load it.
#
# Options:
#   -r, --remove  Delete every file already in the parameters files and log
#                 files directories before generating the new ones.
#   -h, --help    Print this usage message and exit.
#
# A log of the execution is written to "scan_log.txt" in the current directory.
################################################################################


############################ ENVIRONMENT VARIABLES #############################

# This section initializes essential environment variables, sets up logging, and
# verifies the validity of key directories and files required for execution of
# the main program's executable. It ensures that custom functions are sourced,
# the input file is loaded, and necessary directories (such as for parameter
# and log files) are created if they don't exist.

# COMMAND-LINE ARGUMENTS CHECKS

usage() {
    cat <<EOF
Usage: $(basename "$0") [-r|--remove] [-h|--help]

Submit a parameter scan of the main program as SLURM jobs, according to the
settings of "input.txt" in the current directory.

Options:
  -r, --remove  Delete every file already in the parameters files and log
                files directories before generating the new ones.
  -h, --help    Print this usage message and exit.
EOF
}

delete_existing_files="False" # Initialize
# Parse command-line arguments.
# NOTE: "-d"/"--delete" are the former names of "-r"/"--remove", still
# accepted so that existing habits and wrapper scripts keep working.
while [[ "$#" -gt 0 ]]; do
    case "$1" in
        -r|--remove|-d|--delete)
            delete_existing_files="True"
            ;;
        -h|--help|--usage)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

# CONSTRUCT LOG FILE

CURRENT_SCRIPT_NAME="$(basename "$0")"

# Current script's log file must be in script directory. Replace ".sh" with
# "_log.txt" to create the log file name and path
export LOG_FILE_PATH=$(realpath \
                "./"$(echo "$CURRENT_SCRIPT_NAME" | sed 's/\.sh$/_log.txt/'))

# Create or override log file. Initiate logging
echo -e "\t\t"$(echo "$CURRENT_SCRIPT_NAME" | tr '[:lower:]' '[:upper:]') \
                            "SCRIPT EXECUTION INITIATED\n" > "$LOG_FILE_PATH"

# Split logging into parts for readability
echo -e "\t\t** ENVIRONMENT VARIABLES **\n" >> "$LOG_FILE_PATH"

# Script termination message to be used for finalizing logging
export SCRIPT_TERMINATION_MESSAGE="\n\t\t"$(echo "$CURRENT_SCRIPT_NAME" \
                    | tr '[:lower:]' '[:upper:]')" SCRIPT EXECUTION TERMINATED"

# SOURCE LIBRARY SCRIPTS

# NOTE: "QPB-runner" project directory path is set by "setup.sh" here
# and not in the input file to prevent accidental modification.
QPB_PARAMETERS_SCAN_PROJECT_DIRECTORY_FULL_PATH=
if [ ! -d "$QPB_PARAMETERS_SCAN_PROJECT_DIRECTORY_FULL_PATH" ]; then
    ERROR_MESSAGE="Invalid 'QPB-runner' project directory path."
    echo "ERROR: "$ERROR_MESSAGE
    echo "Exiting..."
    # Log error explicitly since "log()" function hasn't been sourced yet
    echo -e "$(date '+%Y-%m-%d %H:%M:%S') [ERROR] : $ERROR_MESSAGE" \
                                                            >> "$LOG_FILE_PATH"
    echo -e $SCRIPT_TERMINATION_MESSAGE >> "$LOG_FILE_PATH"
    exit 1
fi

# Source all custom functions scripts from "QPB-runner/library" using a
# loop avoiding this way name-specific sourcing and thus potential typos
sourced_scripts_count=0 # Initialize a counter for sourced files
for custom_functions_script in $(realpath \
            "$QPB_PARAMETERS_SCAN_PROJECT_DIRECTORY_FULL_PATH/library"/*.sh);
do
    # Check if the current file in the loop is a regular file
    if [ -f "$custom_functions_script" ]; then
        source "$custom_functions_script"
        ((sourced_scripts_count++)) # Increment counter for each sourced script
    fi
done
# Check whether any files were sourced
if [ $sourced_scripts_count -gt 0 ]; then
    log "INFO" "A total of $sourced_scripts_count custom functions scripts "\
"from QPB-runner/library were successfully sourced."
else
    ERROR_MESSAGE="No custom functions scripts were sourced at all."
    echo "ERROR: "$ERROR_MESSAGE
    echo "Exiting..."
    # Log error explicitly since "log()" function couldn't be sourced
    echo -e "$(date '+%Y-%m-%d %H:%M:%S') [ERROR] : $ERROR_MESSAGE" \
                                                            >> "$LOG_FILE_PATH"
    echo -e $SCRIPT_TERMINATION_MESSAGE >> "$LOG_FILE_PATH"
    exit 1
fi

# SOURCE INPUT FILE

# NOTE: input.txt is placed in the script's directory by setup.sh
INPUT_FILE_PATH="./input.txt"
error_message="Input file '$INPUT_FILE_PATH' could not be found."
check_if_file_exists "$INPUT_FILE_PATH" "$error_message" || exit 1
source "$INPUT_FILE_PATH" # Load all input file's contents
log "INFO" "File '"${INPUT_FILE_PATH}"' has been sourced properly."

# CHECK MAIN PROGRAM'S EXECUTABLE PATH

error_message="Invalid main program's executable path."
check_if_file_exists "$MAIN_PROGRAM_EXECUTABLE" "$error_message" || exit 1
log "INFO" "Main program's executable path is valid."

# CHECK EMPTY PARAMETERS FILE PATH

# NOTE: _params.ini_ is placed by default in this script's directory by setup.sh
error_message="Invalid empty parameters file path."
check_if_file_exists "$EMPTY_PARAMETERS_FILE_PATH" $error_message || exit 1
EMPTY_PARAMETERS_FILE_FULL_PATH=$(realpath $EMPTY_PARAMETERS_FILE_PATH)
log "INFO" "Empty parameters file path is valid."

# CHECK PARAMETERS FILES DIRECTORY PATH

# Check if the parent directory of the parameters files exists, since the 
# parameters files directory itself may not yet be created.
error_message="Parent directory of parameters files directory does not exist."
check_if_directory_exists "$(dirname $PARAMETERS_FILES_DIRECTORY)" \
                                                    "$error_message" || exit 1
log "INFO" "Parameters files directory path is valid."
# Create parameters files directory if it doesn't already exist
if [ ! -d "$PARAMETERS_FILES_DIRECTORY" ]; then
    mkdir -p "$PARAMETERS_FILES_DIRECTORY"
    log_message="Parameters files directory "
    log_message+="'${PARAMETERS_FILES_DIRECTORY}' was created."
    log "INFO" "$log_message"
# Also, if requested, delete all files if the directory exists and is not empty.
elif [[ "$delete_existing_files" == "True" ]]; then
    # Check if the existing directory is not empty
    if [ "$(ls -A "$PARAMETERS_FILES_DIRECTORY")" ]; then
        rm -rf "$PARAMETERS_FILES_DIRECTORY"/*
        log "INFO" "All files in parameters files directory were deleted."
    fi
fi

# CHECK GAUGE LINKS CONFIGURATIONS DIRECTORY PATH

error_message="Invalid gauge links configurations directory."
check_if_directory_exists "$GAUGE_LINKS_CONFIGURATIONS_DIRECTORY" \
                                                    "$error_message" || exit 1
log "INFO" "Gauge links configurations directory path is valid."

# CHECK LOG FILES DIRECTORY PATH

# Check if the parent directory of the log files exists, since the parameters
# files directory itself may not yet be created.
error_message="Parent directory of log files directory does not exist."
check_if_directory_exists $(dirname $LOG_FILES_DIRECTORY) \
                                                    "$error_message" || exit 1
# Create executable's log files directory if it doesn't already exist
if [ ! -d "$LOG_FILES_DIRECTORY" ]; then
    mkdir -p "$LOG_FILES_DIRECTORY"
    log_message="Main program's executable log files directory "
    log_message+="'${LOG_FILES_DIRECTORY}' was created."
    log "INFO" "$log_message"
# Also, if requested, delete all files if the directory exists and is not empty.
elif [[ "$delete_existing_files" == "True" ]]; then
    # Check if the existing directory is not empty
    if [ "$(ls -A "$LOG_FILES_DIRECTORY")" ]; then
        rm -rf "$LOG_FILES_DIRECTORY"/*
    fi
fi
log "INFO" "Main program's executable log files directory path is valid."

# CHECK JOB SCRIPT PATH

# NOTE: "run.sh", the script submitted with sbatch for every job, is placed by
# "setup.sh" in this script's directory
JOB_SCRIPT_PATH="./run.sh"
error_message="Invalid job script path '${JOB_SCRIPT_PATH}'."
check_if_file_exists "$JOB_SCRIPT_PATH" "$error_message" || exit 1
JOB_SCRIPT_FULL_PATH=$(realpath "$JOB_SCRIPT_PATH")
log "INFO" "Job script path '${JOB_SCRIPT_FULL_PATH}' is valid."

# CHECK BINARY OUTPUT FILES DIRECTORY PATH

# Extract full path of current script's directory for later use
CURRENT_SCRIPT_FULL_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Determine the main program type ("invert", "eigens", "kernel-modes", or
# "generic") from the current script's directory path
MAIN_PROGRAM_TYPE=$(extract_main_program_type "$CURRENT_SCRIPT_FULL_PATH")
log "INFO" "Main program type is '${MAIN_PROGRAM_TYPE}'."
if [[ "${MAIN_PROGRAM_TYPE}" == "invert" ]]; then
    # Only "invert" main programs need "BINARY_INVERT_SOLUTION_FILES_DIRECTORY"
    error_message="Invalid invert solution files directory."
    check_if_directory_exists "$BINARY_INVERT_SOLUTION_FILES_DIRECTORY" \
                                                    "$error_message" || exit 1
    BINARY_INVERT_SOLUTION_FILES_DIRECTORY=$(realpath $BINARY_INVERT_SOLUTION_FILES_DIRECTORY)
    log "INFO" "Invert solution files directory path is valid."
elif [[ "${MAIN_PROGRAM_TYPE}" == "kernel-modes" ]]; then
    # Only the "kernel-modes" main program needs
    # "BINARY_KERNEL_MODES_FILES_DIRECTORY", the parent directory of the kernel
    # subdirectories, which are created below
    error_message="Invalid kernel modes files parent directory."
    check_if_directory_exists "$BINARY_KERNEL_MODES_FILES_DIRECTORY" \
                                                    "$error_message" || exit 1
    BINARY_KERNEL_MODES_FILES_DIRECTORY=$(realpath \
                                    "$BINARY_KERNEL_MODES_FILES_DIRECTORY")
    log "INFO" "Kernel modes files directory path is valid."
fi

########################### PARAMETERS SPECIFICATION ###########################

# This section sets the values for non-iterable parameters, checks the requested
# varying iterable parameters

echo -e "\n\t\t** PARAMETERS SPECIFICATION **\n" >> "$LOG_FILE_PATH"

# SET NON-ITERABLE PARAMETERS VALUES

# Extract non-iterable parameters values
OVERLAP_OPERATOR_METHOD=$(\
                    extract_overlap_operator_method $CURRENT_SCRIPT_FULL_PATH)
KERNEL_OPERATOR_TYPE=$(\
            extract_kernel_operator_type $KERNEL_OPERATOR_TYPE_FLAG) || exit 1
log "INFO" "Kernel operator type flag is valid."
QCD_BETA_VALUE=$(\
    extract_QCD_beta_value "$GAUGE_LINKS_CONFIGURATIONS_DIRECTORY") || exit 1
LATTICE_DIMENSIONS=$(\
    extract_lattice_dimensions "$GAUGE_LINKS_CONFIGURATIONS_DIRECTORY") \
                                                                    || exit 1

# Log non-iterable parameters values
non_iterable_parameters_values=$(\
        print_list_of_parameters NON_ITERABLE_PARAMETERS_NAMES_ARRAY -noindices)
log "INFO" \
"Working non-iterable parameters values:\n$non_iterable_parameters_values"

# CHECK NON-ITERABLE PARAMETERS TO BE PRINTED

# Check validity of LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED array
validate_indices_array \
    LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED \
        NON_ITERABLE_PARAMETERS_NAMES_ARRAY || { echo "Exiting..."; exit 1; }
log "INFO" "Valid elements passed to "\
"'LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED' array."

# Log list of parameter names to be printed in output filenames
list_of_non_iterable_parameters_names_to_be_printed=""
for index in "${LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED[@]}"; do
    parameter_name="'${NON_ITERABLE_PARAMETERS_NAMES_ARRAY[$index]}'"
    list_of_non_iterable_parameters_names_to_be_printed+=" ${parameter_name},"
done
list_of_non_iterable_parameters_names_to_be_printed="\
${list_of_non_iterable_parameters_names_to_be_printed%,}."
log "INFO" "List of non-iterable parameters names requested to "\
"be printed with values in output "\
"filenames:${list_of_non_iterable_parameters_names_to_be_printed}"

# CHOOSE ITERABLE PARAMETERS NAMES ARRAY

# Choose the iterable parameters array by the overlap operator method and the
# main program type, e.g. "KL", "KL_invert", "KL_eigens", or "Kernel_modes"
overlap_operator_method_label=$(main_program_label \
                            "$OVERLAP_OPERATOR_METHOD" "$MAIN_PROGRAM_TYPE")
iterable_parameters_names_array_name="${ITERABLE_PARAMETERS_NAMES_DICTIONARY[\
"$overlap_operator_method_label"]}"
log "INFO" "The iterable parameters names array that will be used is "\
"'${iterable_parameters_names_array_name}'."

declare -n \
iterable_parameters_names_array="$iterable_parameters_names_array_name"

# SET AND CHECK GAUGE SHIFTS VALUE

# NOTE: "GAUGE_SHIFTS" is set directly in the input file and is deliberately
# not part of the iterable parameters arrays, so that the parameter indices the
# user passes to the "<>_INDICES_TO_BE_PRINTED" and
# "VARYING_PARAMETERS_INDICES_LIST" arrays keep their meaning.
# An input file predating the introduction of this parameter leaves it unset;
# fall back to the default of the main program family rather than leaving the
# "_GAUGE_SHIFTS_" placeholder unreplaced in the parameters files.
if [ -z "${GAUGE_SHIFTS}" ]; then
    GAUGE_SHIFTS=$(default_gauge_shifts "$overlap_operator_method_label")
    log "WARNING" "'GAUGE_SHIFTS' was left unset; defaulting to "\
"'${GAUGE_SHIFTS}'."
fi
if ! is_valid_gauge_shifts "$GAUGE_SHIFTS"; then
    ERROR_MESSAGE="Invalid 'GAUGE_SHIFTS' value '${GAUGE_SHIFTS}'. Pass either "
    ERROR_MESSAGE+="'auto' or 4 integers 's_t s_x s_y s_z' satisfying "
    ERROR_MESSAGE+="0 <= s_i < D_i for lattice dimensions "
    ERROR_MESSAGE+="'${LATTICE_DIMENSIONS}'."
    termination_output "${ERROR_MESSAGE}"
    exit 1
fi
log "INFO" "Valid 'GAUGE_SHIFTS' value '${GAUGE_SHIFTS}' was passed."
# The kernel modes files record whether the shifts are fixed or derived from the
# configuration label
if [ "${GAUGE_SHIFTS}" == "auto" ]; then
    KERNEL_MODES_GAUGE_SHIFTS_RULE="auto"
else
    KERNEL_MODES_GAUGE_SHIFTS_RULE="fixed"
fi

# SET AND CHECK GAUGE LINKS CONFIGURATION FILE FORMAT

# NOTE: Like "GAUGE_SHIFTS", "CONF_FORMAT" is set directly in the input file and
# is not part of the iterable parameters arrays. An input file predating its
# introduction leaves it unset; fall back to the default, which is the value
# that used to be hardcoded in the empty parameters files.
if [ -z "${CONF_FORMAT}" ]; then
    CONF_FORMAT="${DEFAULT_CONF_FORMAT}"
    log "WARNING" "'CONF_FORMAT' was left unset; defaulting to "\
"'${CONF_FORMAT}'."
fi
# qpb compares the value case-sensitively, so pass it on in lowercase
CONF_FORMAT="${CONF_FORMAT,,}"
case "${CONF_FORMAT}" in
    raw_32|raw_64|ildg) ;;
    *)
        ERROR_MESSAGE="Invalid 'CONF_FORMAT' value '${CONF_FORMAT}'. Must be "
        ERROR_MESSAGE+="'raw_32', 'raw_64', or 'ildg' (case-insensitive)."
        termination_output "${ERROR_MESSAGE}"
        exit 1
        ;;
esac
log "INFO" "Valid 'CONF_FORMAT' value '${CONF_FORMAT}' was passed."

# CHECK KERNEL MODES FILES TO LOAD

# NOTE: For the main programs that can load kernel modes files (see
# "KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS"), the
# "BINARY_KERNEL_MODES_FILES_DIRECTORY" is optional: the parent directory of the
# modes files written by the "kernel-modes" main program, to be loaded instead
# of building the modes with Lanczos. Left empty (or unset, by an input file
# predating it), nothing changes.
LOAD_KERNEL_MODES="False"
if main_program_can_load_kernel_modes "${overlap_operator_method_label}" \
                && [ -n "${BINARY_KERNEL_MODES_FILES_DIRECTORY}" ]; then
    error_message="Invalid kernel modes files parent directory."
    check_if_directory_exists "$BINARY_KERNEL_MODES_FILES_DIRECTORY" \
                                                "$error_message" || exit 1
    BINARY_KERNEL_MODES_FILES_DIRECTORY=$(realpath \
                                    "$BINARY_KERNEL_MODES_FILES_DIRECTORY")
    LOAD_KERNEL_MODES="True"
    log "INFO" "The kernel modes files will be loaded from "\
"'${BINARY_KERNEL_MODES_FILES_DIRECTORY}'."
fi

# ESTABLISH VARYING ITERABLE PARAMETERS SET OF VALUES

# Before checking the validity of the VARYING_PARAMETERS_INDICES_LIST array,
# check its length. Check first if it's empty
if [ -z "${VARYING_PARAMETERS_INDICES_LIST}" ]; then
    ERROR_MESSAGE="'VARYING_PARAMETERS_INDICES_LIST' must not be empty."
    termination_output "${ERROR_MESSAGE}"
    exit 1
fi
# Check then if VARYING_PARAMETERS_INDICES_LIST contains more than 3 indices
if [ "${#VARYING_PARAMETERS_INDICES_LIST[@]}" -gt 3 ]; then
    ERROR_MESSAGE="'VARYING_PARAMETERS_INDICES_LIST' must contain at most 3 "\
"indices."
    termination_output "${ERROR_MESSAGE}"
    exit 1
fi
# Check finally validity of VARYING_PARAMETERS_INDICES_LIST array
validate_indices_array VARYING_PARAMETERS_INDICES_LIST \
        iterable_parameters_names_array || { echo "Exiting..."; exit 1; }
log "INFO" "Valid elements passed to 'VARYING_PARAMETERS_INDICES_LIST' array."
# The "kernel-modes" main program names its modes files after the configuration
# files, so the jobs of one scan may differ in their configuration only
if [[ "${MAIN_PROGRAM_TYPE}" == "kernel-modes" ]]; then
    first_varying_parameter_name="${iterable_parameters_names_array[\
                                        ${VARYING_PARAMETERS_INDICES_LIST[0]}]}"
    if [ "${#VARYING_PARAMETERS_INDICES_LIST[@]}" -ne 1 ] || [ \
        "$first_varying_parameter_name" != "GAUGE_LINKS_CONFIGURATION_LABEL" ]
    then
        ERROR_MESSAGE="For the 'kernel-modes' main program, "
        ERROR_MESSAGE+="'VARYING_PARAMETERS_INDICES_LIST' must contain only "
        ERROR_MESSAGE+="the index of 'GAUGE_LINKS_CONFIGURATION_LABEL', since "
        ERROR_MESSAGE+="its modes files are named after the configuration "
        ERROR_MESSAGE+="files. Scan other parameters in separate scans, each "
        ERROR_MESSAGE+="writing to its own kernel modes files directory."
        termination_output "${ERROR_MESSAGE}"
        exit 1
    fi
fi

# Check values passed to those "<>_VARYING_PARAMETER_SET_OF_VALUES" variables
# among the three that correspond to the VARYING_PARAMETERS_INDICES_LIST values
varying_iterable_parameters_names_array=() # Create array for later use
for list_index in "${!VARYING_PARAMETERS_INDICES_LIST[@]}"; do

    # Extract the corresponding parameter name to the varying parameter index
    varying_parameter_index="${VARYING_PARAMETERS_INDICES_LIST[$list_index]}"
    varying_parameter_name="${iterable_parameters_names_array[\
                                                    $varying_parameter_index]}"
    varying_iterable_parameters_names_array+=("$varying_parameter_name")

    # Extract the name of the varying parameter values array
    temp="${VARYING_PARAMETERS_SET_OF_VALUES_ARRAYS_NAMES[$list_index]}"
    varying_parameter_set_of_values_array_name=$temp

    # Check passed input to the corresponding varying parameter values array
    # Check first if it was left empty
    if [ -z "${!varying_parameter_set_of_values_array_name}" ]; then
        # Indirect expansion to evaluate the value of the variable named in
        # varying_parameter_set_of_values_array_name
        error_message="Input variable "
        error_message+="'${varying_parameter_set_of_values_array_name}' was "
        error_message+="left empty, despite '${varying_parameter_name}' "
        error_message+="declared as a varying iterable parameter."
        termination_output "${error_message}"
        exit 1

    # Check if a range of values was requested via input "[start end step]"
    elif is_range_string "${!varying_parameter_set_of_values_array_name}"; then
        log_message="A range of values was requested to populate the "
        log_message+="'${varying_parameter_set_of_values_array_name}' array."
        log "INFO" "$log_message"
        # Generate the values with the range generator of this parameter
        # NOTE: Any error has already been reported; stop if it fails
        parameter_range_of_values_string=$(generate_parameter_range_of_values \
                            "$varying_parameter_name" \
                            "${!varying_parameter_set_of_values_array_name}") \
                                                                    || exit 1
        if [ -z "$parameter_range_of_values_string" ]; then
            error_message="The range passed to "
            error_message+="'${varying_parameter_set_of_values_array_name}' "
            error_message+="generated no values."
            termination_output "${error_message}"
            exit 1
        fi
        # Change value of the "<>_VARYING_PARAMETER_SET_OF_VALUES" variable to
        # the generated set of values
        declare -n array_to_modify="$varying_parameter_set_of_values_array_name"
        array_to_modify=($parameter_range_of_values_string)

        printed_array=$(print_array_limited array_to_modify 15)
        log "INFO" "The set of values generated is:\n$printed_array."

    # If no range of values was requested, then a set of values is expected
    elif validate_varying_parameter_values_array \
                        $varying_parameter_name \
                            $varying_parameter_set_of_values_array_name; then
        log_message="A valid set of values was passed to the "
        log_message+="'${varying_parameter_set_of_values_array_name}' array."
        log "INFO" "$log_message"

    # Reject passed input if the varying parameter values array is not empty and
    # both tests fail
    else
        error_message="Not valid input to "
        error_message+="${varying_parameter_set_of_values_array_name} array."
        termination_output "${error_message}"
        exit 1
    fi
done

# If the length of the VARYING_PARAMETERS_INDICES_LIST array is smaller than
# three, then the corresponding "<>_VARYING_PARAMETER_SET_OF_VALUES" variables
# must acquire a ("DUMMY_VALUE") for later use
for ((index=${#VARYING_PARAMETERS_INDICES_LIST[@]}; index<3 ; index++)); do
    # Extract the name of the varying parameter values array
    temp="${VARYING_PARAMETERS_SET_OF_VALUES_ARRAYS_NAMES[$index]}"
    varying_parameter_set_of_values_array_name=$temp
    # Pass a single "DUMMY_VALUE" to "<>_VARYING_PARAMETER_SET_OF_VALUES" variable
    declare -n array_to_modify="$varying_parameter_set_of_values_array_name"
    array_to_modify=("DUMMY_VALUE")
    log "INFO" "Array '${varying_parameter_set_of_values_array_name}' "\
"has been assigned a single 'DUMMY_VALUE' element."
done

# UPDATE CONSTANT ITERABLE PARAMETERS VALUES

# Check validity of passed elements of LIST_OF_UPDATED_CONSTANT_VALUES array
validate_updated_constant_parameters_array LIST_OF_UPDATED_CONSTANT_VALUES \
    $iterable_parameters_names_array_name \
        varying_iterable_parameters_names_array \
            || { echo "Exiting..."; exit 1; }
log "INFO" "Passed elements to 'LIST_OF_UPDATED_CONSTANT_VALUES' array "\
"are valid."
# Update values of constant iterable parameters
constant_parameters_update LIST_OF_UPDATED_CONSTANT_VALUES \
                                            || { echo "Exiting..."; exit 1; }

# OUTER SOLVER NORMALIZATION (invert main programs only)
if [[ "${MAIN_PROGRAM_TYPE}" == "invert" ]]; then
    if [[ -z "${OUTER_SOLVER}" ]]; then
        OUTER_SOLVER="cg"
    else
        # Lowercase + strip non-alphanumeric chars so "BiCG-stab",
        # "BiCGgamma5", "ms-CG", etc. all normalize cleanly
        outer_solver_normalized="${OUTER_SOLVER,,}"
        outer_solver_normalized="${outer_solver_normalized//[^a-z0-9]/}"
        case "${outer_solver_normalized}" in
            cg)                OUTER_SOLVER="cg" ;;
            bicgstab)          OUTER_SOLVER="bicgstab" ;;
            bicgg5|bicggamma5) OUTER_SOLVER="bicgg5" ;;
            mscg)              OUTER_SOLVER="mscg" ;;
            *)
                ERROR_MESSAGE="Invalid 'OUTER_SOLVER' value "
                ERROR_MESSAGE+="'${OUTER_SOLVER}'. Must be 'cg', "
                ERROR_MESSAGE+="'bicgstab', 'bicgg5'/'bicggamma5', or 'mscg' "
                ERROR_MESSAGE+="(case-insensitive)."
                termination_output "${ERROR_MESSAGE}"
                exit 1
                ;;
        esac
    fi
    log "INFO" "Outer solver is set to '${OUTER_SOLVER}'."
fi

# AUTO-ENABLE PRECONDITIONING (invert programs that support it)
preconditioner_param_names=()
case "${overlap_operator_method_label}" in
    KL_invert|Zolotarev_invert)
        preconditioner_param_names=(
            "PRECONDITIONER_EPSILON"
            "PRECONDITIONER_MSCG_EPSILON"
            "PRECONDITIONER_MAX_ITERATIONS"
        )
        ;;
esac
# NOTE: The KL invert main program also has a preconditioner scaling factor.
# Setting or varying it enables preconditioning as well, but it is not reset
# below when preconditioning is disabled: the program reads it regardless and
# requires a positive value.
if [[ "${overlap_operator_method_label}" == "KL_invert" ]]; then
    preconditioner_param_names+=("PRECONDITIONER_SCALING_FACTOR")
fi

if [[ ${#preconditioner_param_names[@]} -gt 0 ]]; then
    # Normalize the user-supplied PRECONDITIONING value
    if [[ -z "${PRECONDITIONING}" ]]; then
        PRECONDITIONING="no"
    else
        # Lowercase the input
        PRECONDITIONING="${PRECONDITIONING,,}"
        case "${PRECONDITIONING}" in
            yes|y) PRECONDITIONING="yes" ;;
            no|n)  PRECONDITIONING="no"  ;;
            *)
                ERROR_MESSAGE="Invalid 'PRECONDITIONING' value. Must be "\
                                    "'yes'/'y' or 'no'/'n' (case-insensitive)."
                termination_output "${ERROR_MESSAGE}"
                exit 1
                ;;
        esac
    fi

    # Auto-enable if any preconditioner parameter is varying
    if [[ "${PRECONDITIONING}" != "yes" ]]; then
        for name in "${preconditioner_param_names[@]}"; do
            if [[ " ${varying_iterable_parameters_names_array[*]} " \
                                                    =~ " ${name} " ]]; then
                PRECONDITIONING="yes"
                break
            fi
        done
    fi

    # Auto-enable if any preconditioner parameter appears in updated constants
    if [[ "${PRECONDITIONING}" != "yes" ]]; then
        for item in "${LIST_OF_UPDATED_CONSTANT_VALUES[@]}"; do
            IFS='=' read -r key _ <<< "$item"
            for name in "${preconditioner_param_names[@]}"; do
                if [[ "$key" == "$name" ]]; then
                    PRECONDITIONING="yes"
                    break 2
                fi
            done
        done
    fi

    # If disabled, force the preconditioner values to their disabled defaults
    if [[ "${PRECONDITIONING}" == "no" ]]; then
        PRECONDITIONER_EPSILON="0.0"
        PRECONDITIONER_MSCG_EPSILON="0.0"
        PRECONDITIONER_MAX_ITERATIONS="0"
    fi

    log "INFO" "Preconditioning is set to '${PRECONDITIONING}'."
fi

# CHECK CONSTANT ITERABLE PARAMETERS TO BE PRINTED

# Check LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED array
validate_indices_array \
    LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED \
        $iterable_parameters_names_array_name || { echo "Exiting..."; exit 1; }
# Check that no varying parameter indices were included
compare_no_common_elements VARYING_PARAMETERS_INDICES_LIST \
            LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED \
                                            || { echo "Exiting..."; exit 1; }
log "INFO" "Passed elements to "\
"'LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED' array are valid."

# CHECK REQUESTED GAUGE LINKS CONFIGURATION FILES

# NOTE: The configuration files of a varying "GAUGE_LINKS_CONFIGURATION_LABEL"
# have already been checked above: a range is generated from the existing files
# and every element of an explicit set must match exactly one file. What
# remains is the constant configuration label, resolved here once, before any
# parameters file is written.
if [[ ! " ${varying_iterable_parameters_names_array[*]} " \
                            == *" GAUGE_LINKS_CONFIGURATION_LABEL "* ]]; then
    # The default "0000000" label stands for the first file in the
    # alphabetically sorted listing of the configurations directory, the same
    # listing that the positions of a configurations range refer to
    if [ "$GAUGE_LINKS_CONFIGURATION_LABEL" == "0000000" ]; then
        GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH=""
        for configuration_file in "$GAUGE_LINKS_CONFIGURATIONS_DIRECTORY"/*; do
            if [ -f "$configuration_file" ]; then
                GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH="$configuration_file"
                break
            fi
        done
        if [ -z "$GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH" ]; then
            error_message="No gauge links configuration files found in "
            error_message+="'${GAUGE_LINKS_CONFIGURATIONS_DIRECTORY}'."
            termination_output "$error_message"
            exit 1
        fi
        GAUGE_LINKS_CONFIGURATION_LABEL=$(\
                extract_configuration_label_from_file \
                    "$GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH") || exit 1
        log "INFO" "No configuration label was requested; the first file, "\
"with label '${GAUGE_LINKS_CONFIGURATION_LABEL}', will be used."
    fi
    # On failure the output is the error message itself
    GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH=$(\
        match_configuration_label_to_file "$GAUGE_LINKS_CONFIGURATION_LABEL") \
        || { termination_output "$GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH";
                                                                    exit 1; }
    log "INFO" "Gauge links configuration file "\
"'${GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH}' exists."
fi

############################ TEMPLATE CONSTRUCTION #############################

echo -e "\n\t\t** TEMPLATE CONSTRUCTION **\n" >> "$LOG_FILE_PATH"

# CONSTRUCT OUTPUT FILES NAME

# Attach labels and values of non-iterable parameters requested to be printed
output_filename=""
for index in "${LIST_OF_NON_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED[@]}"; do

    parameter_name=${NON_ITERABLE_PARAMETERS_NAMES_ARRAY[index]}
    parameter_value=${!NON_ITERABLE_PARAMETERS_NAMES_ARRAY[index]}

    if [ "$parameter_name" != "LATTICE_DIMENSIONS" ]; then
        parameter_label=${MODIFIABLE_PARAMETERS_LABELS_DICTIONARY[$parameter_name]}
        output_filename+="${parameter_label}"
        output_filename+="${parameter_value}_"

    else
        output_filename+=$(\
                extract_lattice_dimensions_label_with_value $parameter_value)
        # Separate it from the next label, as is done for every other one
        output_filename+="_"
    fi
done

# Then do similarly for constant iterable parameters requested to be printed
for index in "${LIST_OF_CONSTANT_ITERABLE_PARAMETERS_INDICES_TO_BE_PRINTED[@]}"; do

    parameter_name=${iterable_parameters_names_array[index]}
    parameter_value=${!iterable_parameters_names_array[index]}

    parameter_label=${MODIFIABLE_PARAMETERS_LABELS_DICTIONARY[$parameter_name]}
    output_filename+="${parameter_label}"
    output_filename+="${parameter_value}_"
done

# If value is of decimal number format, replace "." with "p"
output_filename=$(modify_decimal_format "$output_filename")
# Remove trailing "_"
output_filename="${output_filename%_}"

# CONSTRUCT TEMPLATE PARAMETERS FILE

PARAMETERS_FILES_DIRECTORY="$(realpath "${PARAMETERS_FILES_DIRECTORY}")"
TEMPLATE_PARAMETERS_FILE_FULL_PATH="${PARAMETERS_FILES_DIRECTORY}"
TEMPLATE_PARAMETERS_FILE_FULL_PATH+="/params_${output_filename}.ini"

# Copy empty parameters file to parameters files directory
cp ${EMPTY_PARAMETERS_FILE_FULL_PATH} ${TEMPLATE_PARAMETERS_FILE_FULL_PATH}
if [ $? -ne 0 ]; then
    ERROR_MESSAGE="Copying '$EMPTY_PARAMETERS_FILE_FULL_PATH' file failed."
    termination_output "${ERROR_MESSAGE}"
    echo "Exiting..."
    exit 1
fi
log "INFO" "Parameters files template constructed."

# CONSTRUCT LIST OF CONSTANT MODIFIABLE PARAMETERS

# Concatenate iterable and non-iterable parameters names arrays into one
constant_parameters_names_array=("${NON_ITERABLE_PARAMETERS_NAMES_ARRAY[@]}" \
                                        "${iterable_parameters_names_array[@]}")

# The varying iterable parameters are filled in per job, not in the template
excluded_parameters_names_array=("${varying_iterable_parameters_names_array[@]}")

# NOTE: In the case of the "Bare" overlap operator method, if either "BARE_MASS"
# or "KAPPA_VALUE" is selected as a varying parameter, the other is derived from
# it per job, so it must be excluded from the constant parameters as well.
if [ "$OVERLAP_OPERATOR_METHOD" == "Bare" ]; then
    if [[ " ${varying_iterable_parameters_names_array[*]} " \
                                                == *" BARE_MASS "* ]]; then
        excluded_parameters_names_array+=("KAPPA_VALUE")
    elif [[ " ${varying_iterable_parameters_names_array[*]} " \
                                                == *" KAPPA_VALUE "* ]]; then
        excluded_parameters_names_array+=("BARE_MASS")
    fi
fi

temp_array=()
for element in "${constant_parameters_names_array[@]}"; do
    if [[ " ${excluded_parameters_names_array[*]} " != *" $element "* ]]; then
        temp_array+=("$element")
    fi
done
constant_parameters_names_array=("${temp_array[@]}")

# PARTIALLY FILL UP TEMPLATE PARAMETERS FILE

# Fill up the copied empty template with the values of the constant parameters
for parameter in "${constant_parameters_names_array[@]}"; do
    # Get the value of the value of the parameter
    parameter_value="${!parameter}"

    if [ $parameter == "GAUGE_LINKS_CONFIGURATION_LABEL" ]; then
        # NOTE: "_GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH_" is the string to be
        # replaced inside the empty parameters file with the gauge links
        # configuration file full path, and not a string containing
        # "GAUGE_LINKS_CONFIGURATION_LABEL" as might be expected
        parameter="GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH"
        # Resolved and checked earlier
        parameter_value="$GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH"
    fi

    # Use sed to perform the replacement. The placeholder is anchored at word
    # boundaries ("\b"; "_" is a word character) so that a placeholder that is
    # a substring of a longer one, e.g. "_SCALING_FACTOR_" inside
    # "_PRECONDITIONER_SCALING_FACTOR_", does not corrupt the longer one.
    sed -i "s@\b_${parameter}_\b@${parameter_value}@g" \
                                        "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" \
        || { 
            error_message="Could not pass ${parameter} value to template file";
            termination_output "$error_message";
            exit 1;
            }
done

# Replace _OUTER_SOLVER_ placeholder (invert main programs only)
if [[ "${MAIN_PROGRAM_TYPE}" == "invert" ]]; then
    sed -i "s@_OUTER_SOLVER_@${OUTER_SOLVER}@g" \
        "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" \
        || { error_message="Could not pass OUTER_SOLVER value to template";
             termination_output "$error_message"; exit 1; }
fi

# Replace _CONF_FORMAT_ placeholder (all main programs)
replace_string_in_file "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" "_CONF_FORMAT_" \
                        "${CONF_FORMAT}" || { echo "Exiting..."; exit 1; }

# Replace _PRECONDITIONING_ placeholder (invert programs that support it)
if [[ "${overlap_operator_method_label}" == "KL_invert" \
        || "${overlap_operator_method_label}" == "Zolotarev_invert" ]]; then
    sed -i "s@_PRECONDITIONING_@${PRECONDITIONING}@g" \
                                    "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" \
        || { error_message="Could not pass PRECONDITIONING value to template";
             termination_output "$error_message"; exit 1; }
fi

# Replace the _GAUGE_SHIFTS_ placeholder.
# NOTE: When the shifts are derived from the configuration label and the
# configuration label is itself a varying parameter, the shifts differ from job
# to job and cannot be baked into the shared template; the placeholder is then
# left in place and filled per job inside the loops below instead.
GAUGE_SHIFTS_ARE_DEFERRED="False"
if [ "${GAUGE_SHIFTS}" == "auto" ] && [[ \
    " ${varying_iterable_parameters_names_array[*]} " \
                            == *" GAUGE_LINKS_CONFIGURATION_LABEL "* ]]; then
    GAUGE_SHIFTS_ARE_DEFERRED="True"
else
    apply_gauge_shifts "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" \
        "$GAUGE_LINKS_CONFIGURATION_LABEL" || { echo "Exiting..."; exit 1; }
fi

log "INFO" "Parameters files template was partially filled."

# PREPARE LOADING OF KERNEL MODES FILES

# Without kernel modes files to load, the "Kernel modes file" line goes, and
# the program builds the modes, if any, as before. With them, it is filled in
# per job, since the kernel and the configuration may vary
if main_program_can_load_kernel_modes "${overlap_operator_method_label}"; then
    if [ "$LOAD_KERNEL_MODES" == "False" ]; then
        sed -i '/^Kernel modes file = /d' \
                                    "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" || {
            termination_output "Could not modify the template parameters file."
            exit 1;
            }
    elif ! grep -q "_BINARY_KERNEL_MODES_FILE_PATH_" \
                                "$TEMPLATE_PARAMETERS_FILE_FULL_PATH"; then
        ERROR_MESSAGE="The empty parameters file has no 'Kernel modes file' "
        ERROR_MESSAGE+="line to fill; it predates the loading of kernel modes "
        ERROR_MESSAGE+="files. Run './update.sh' (which also resets "
        ERROR_MESSAGE+="'input.txt'), or leave "
        ERROR_MESSAGE+="'BINARY_KERNEL_MODES_FILES_DIRECTORY' empty."
        termination_output "${ERROR_MESSAGE}"
        exit 1
    # Only for the programs that deflate
    elif [[ " ${iterable_parameters_names_array[*]} " == *" DEFLATION_K "* \
        && " ${varying_iterable_parameters_names_array[*]} " \
                    != *" DEFLATION_K "* ]] && [ "$DEFLATION_K" == "0" ]; then
        warning_message="'BINARY_KERNEL_MODES_FILES_DIRECTORY' is set, but "
        warning_message+="'DEFLATION_K' is 0: no modes are deflated, so none "
        warning_message+="are loaded."
        echo "WARNING: $warning_message" >&2
        log "WARNING" "$warning_message"
    fi
fi

# CREATE AND CHECK KERNEL MODES FILES DIRECTORY

# The modes files are placed in a subdirectory named after the kernel, which
# holds the modes of that kernel only. Create it if needed and check it before
# any job is submitted, using the kernel of the template parameters file, which
# is the kernel of every job since only the configuration varies
if [[ "${MAIN_PROGRAM_TYPE}" == "kernel-modes" ]]; then
    scan_kernel_modes_description=$(\
        kernel_modes_description_from_parameters_file \
                                "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" \
                                "$KERNEL_MODES_GAUGE_SHIFTS_RULE") || exit 1
    SCAN_KERNEL_MODES_IDENTITY=$(kernel_modes_identity \
                                            "$scan_kernel_modes_description")
    KERNEL_MODES_FILES_DIRECTORY="${BINARY_KERNEL_MODES_FILES_DIRECTORY}/"
    KERNEL_MODES_FILES_DIRECTORY+=$(kernel_modes_directory_name \
                                "$SCAN_KERNEL_MODES_IDENTITY") || exit 1
    if [ ! -d "$KERNEL_MODES_FILES_DIRECTORY" ]; then
        mkdir "$KERNEL_MODES_FILES_DIRECTORY" || {
            termination_output "Could not create the kernel modes files "\
"directory '${KERNEL_MODES_FILES_DIRECTORY}'."
            exit 1
            }
        log "INFO" "Kernel modes files directory "\
"'${KERNEL_MODES_FILES_DIRECTORY}' was created."
    fi
    echo "Kernel modes files directory: ${KERNEL_MODES_FILES_DIRECTORY}"
    check_kernel_modes_directory "$KERNEL_MODES_FILES_DIRECTORY" \
                                    "$SCAN_KERNEL_MODES_IDENTITY" || exit 1
    log "INFO" "The kernel modes files directory holds no modes of another "\
"kernel. The kernel of this scan is:\n${SCAN_KERNEL_MODES_IDENTITY}"
fi

############################### JOBS SUBMISSION ################################

echo -e "\n\t\t** JOBS SUBMISSION **\n" >> "$LOG_FILE_PATH"

# CHECK SBATCH OPTIONS

# TODO: Add an exclusion option of SLURM option
check_mpi_geometry $MPI_GEOMETRY || { echo "Exiting..."; exit 1; }
# The number of tasks is calculated automatically from the given MPI geometry
NUMBER_OF_TASKS=($(calculate_number_of_tasks_from_mpi_geometry $MPI_GEOMETRY))
# is_integer $NUMBER_OF_NODES || {
#         error_message="Invalid 'NUMBER_OF_NODES' input value.";
#         termination_output "${error_message}";
#         exit 1;
#     }

# if [ -n "${NTASKS_PER_NODE}" ]; then
#     is_integer $NTASKS_PER_NODE || {
#             error_message="Invalid 'NTASKS_PER_NODE' input value.";
#             termination_output "${error_message}";
#             exit 1;
#         }
# fi
check_walltime $WALLTIME || { echo "Exiting..."; exit 1; }

log "INFO" "sbatch options passed are valid."

# CONSTRUCT VARYING ITERABLE PARAMETERS LABELS ARRAY

varying_iterable_parameters_labels_array=()
for list_index in "${!VARYING_PARAMETERS_INDICES_LIST[@]}"; do
    # Extract the corresponding parameter name to the varying parameter index
    varying_parameter_name=${varying_iterable_parameters_names_array[$list_index]}
    # Extract the corresponding parameter label to the varying parameter name
    varying_parameter_label=${MODIFIABLE_PARAMETERS_LABELS_DICTIONARY[$varying_parameter_name]}
    varying_iterable_parameters_labels_array+=("$varying_parameter_label")
done

# NESTED LOOPS OF THE VARYING_PARAMETER_SET_OF_VALUES

base_filename="${output_filename}" 
# Jobs not submitted, with a warning, because of their kernel modes files
skipped_jobs_count=0
varying_parameters_values=()
for overall_outer_loop_varying_parameter_value in \
                  "${OVERALL_OUTER_LOOP_VARYING_PARAMETER_SET_OF_VALUES[@]}"; do

    if [ $overall_outer_loop_varying_parameter_value != "DUMMY_VALUE" ]; then
        label="${varying_iterable_parameters_labels_array[2]}"
        value="${overall_outer_loop_varying_parameter_value}"
        overall_outer_loop_suffix="_${label}${value}"
    fi

    for outer_loop_varying_parameter_value in \
                          "${OUTER_LOOP_VARYING_PARAMETER_SET_OF_VALUES[@]}"; do

        if [ $outer_loop_varying_parameter_value != "DUMMY_VALUE" ]; then
            label="${varying_iterable_parameters_labels_array[1]}"
            value="${outer_loop_varying_parameter_value}"
            outer_loop_suffix="_${label}${value}"
        fi

        for inner_loop_varying_parameter_value in \
                          "${INNER_LOOP_VARYING_PARAMETER_SET_OF_VALUES[@]}"; do
            label="${varying_iterable_parameters_labels_array[0]}"
            value="${inner_loop_varying_parameter_value}"
            inner_loop_suffix="_${label}${value}"

            # CONSTRUCT OUTPUT FILES NAME

            output_filename="${base_filename}"
            output_filename+="${overall_outer_loop_suffix}"
            output_filename+="${outer_loop_suffix}"
            output_filename+="${inner_loop_suffix}"
            output_filename=$(modify_decimal_format $output_filename)

            # Add "ADDITIONAL_TEXT_TO_BE_PRINTED" as a suffix 
            if [[ -n "$ADDITIONAL_TEXT_TO_BE_PRINTED" ]]; then
                output_filename+="_${ADDITIONAL_TEXT_TO_BE_PRINTED}"
            fi

            # KERNEL MODES FILES NAMES AND EXISTING FILES

            # The modes and description files of the "kernel-modes" main
            # program are named after the configuration file, the only varying
            # parameter. The qpb program would replace an existing modes file,
            # so the job is skipped if its modes file exists or is still being
            # computed, before its parameters file is written
            if [[ "${MAIN_PROGRAM_TYPE}" == "kernel-modes" ]]; then
                # On failure the output is the error message itself
                configuration_file_full_path=$(\
                    match_configuration_label_to_file \
                                        "$inner_loop_varying_parameter_value") \
                    || { termination_output "$configuration_file_full_path";
                                                                    exit 1; }
                modes_files_stem="${KERNEL_MODES_FILES_DIRECTORY}/"
                modes_files_stem+=$(kernel_modes_file_stem \
                                            "$configuration_file_full_path")
                kernel_modes_file_full_path="${modes_files_stem}.dat"
                modes_description_file_full_path="${modes_files_stem}.txt"

                check_qpb_parameters_line_length "Kernel modes file" \
                                "$kernel_modes_file_full_path" || exit 1

                if ! kernel_modes_job_is_needed \
                            "$kernel_modes_file_full_path" \
                            "$modes_description_file_full_path" \
                            "$NUMBER_OF_MODES" "$KERNEL_MODES_EPSILON"; then
                    (( skipped_jobs_count++ ))
                    continue
                fi
            fi

            # CONSTRUCT FILLED PARAMETERS FILE

            # Create a parameters file from template with varying parameters
            # lines still unfilled
            filled_parameters_file_full_path="${PARAMETERS_FILES_DIRECTORY}"
            filled_parameters_file_full_path+="/params_${output_filename}.ini"
            copy_file_and_check "${TEMPLATE_PARAMETERS_FILE_FULL_PATH}" \
                                    "${filled_parameters_file_full_path}" \
                                            || { echo "Exiting..."; exit 1; }

            # FILL IN PARAMETERS FILES

            varying_parameters_values[0]="$inner_loop_varying_parameter_value"
            varying_parameters_values[1]="$outer_loop_varying_parameter_value"
            temp_value="$overall_outer_loop_varying_parameter_value"
            varying_parameters_values[2]="$temp_value"

            # Loop through indices and handle each parameter if it’s not a
            # "DUMMY_VALUE"
            for index in "${!varying_parameters_values[@]}"; do
                parameter_value="${varying_parameters_values[$index]}"
                if [ "$parameter_value" != "DUMMY_VALUE" ]; then
                    parameter_name="${varying_iterable_parameters_names_array[\
                    $index]}"
                  if [ "$parameter_name" == "GAUGE_LINKS_CONFIGURATION_LABEL" ];
                  then
                       # NOTE: Capture the label before "parameter_name" is
                       # overwritten just below; deriving the gauge shifts of
                       # this job needs it
                       current_gauge_links_configuration_label="$parameter_value"
                       parameter_name="GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH"
                        # On failure the output is the error message itself
                        parameter_value=$(match_configuration_label_to_file \
                                                            "$parameter_value") \
                            || { termination_output "$parameter_value"; exit 1; }
                    fi
                    replace_string_in_file "$filled_parameters_file_full_path" \
                                "_${parameter_name}_" "$parameter_value" \
                                            || { echo "Exiting..."; exit 1; }

                    # Additional replacement only for the Bare operator case
                    if [ $OVERLAP_OPERATOR_METHOD == "Bare" ]; then
                        if [ $parameter_name == "BARE_MASS" ]; then
                            parameter_name="KAPPA_VALUE"
                            parameter_value=$(calculate_kappa_value_from_bare_mass $parameter_value)

                            replace_string_in_file "$filled_parameters_file_full_path" \
                                    "_${parameter_name}_" "$parameter_value" \
                                                || { echo "Exiting..."; exit 1; }

                        elif [ $parameter_name == "KAPPA_VALUE" ]; then
                            parameter_name="BARE_MASS"
                            parameter_value=$(calculate_bare_mass_from_kappa_value $parameter_value)

                            replace_string_in_file "$filled_parameters_file_full_path" \
                                "_${parameter_name}_" "$parameter_value" \
                                            || { echo "Exiting..."; exit 1; }
                        fi
                    fi

                fi
            done

            # Fill in the gauge shifts derived from this job's configuration
            if [ "${GAUGE_SHIFTS_ARE_DEFERRED}" == "True" ]; then
                apply_gauge_shifts "$filled_parameters_file_full_path" \
                        "$current_gauge_links_configuration_label" \
                                            || { echo "Exiting..."; exit 1; }
            fi

            # For invert main progs, the binary solutions file full path needs
            # to be specified as well inside the parameters file
            if [[ "${MAIN_PROGRAM_TYPE}" == "invert" ]]; then
                binary_solution_file_full_path=$BINARY_INVERT_SOLUTION_FILES_DIRECTORY
                binary_solution_file_full_path+="/${output_filename}.dat"
                parameter_name="BINARY_INVERT_SOLUTION_FILE_PATH"
                parameter_value=$binary_solution_file_full_path
                replace_string_in_file "$filled_parameters_file_full_path" \
                                    "_${parameter_name}_" "${parameter_value}" \
                                            || { echo "Exiting..."; exit 1; }
            fi

            # Similarly, the modes file full path for the "kernel-modes" main
            # program
            if [[ "${MAIN_PROGRAM_TYPE}" == "kernel-modes" ]]; then
                replace_string_in_file "$filled_parameters_file_full_path" \
                                        "_BINARY_KERNEL_MODES_FILE_PATH_" \
                                        "${kernel_modes_file_full_path}" \
                                            || { echo "Exiting..."; exit 1; }
            fi

            # The modes file to load, if any. It is found from the kernel and
            # configuration of this job, read from its filled parameters file,
            # and the job is skipped, with a warning, if it cannot load it; its
            # parameters file is then removed, so that only submitted jobs
            # leave one. A program that deflates loads no modes when its
            # "Deflation k" is 0; one that does not has no "Deflation k"
            if [ "$LOAD_KERNEL_MODES" == "True" ]; then
                deflation_k=$(extract_qpb_parameter_value \
                    "$filled_parameters_file_full_path" "Deflation k") \
                    && deflation_k=$(normalize_number "$deflation_k")
                if [ "$deflation_k" == "0" ]; then
                    sed -i '/^Kernel modes file = /d' \
                                    "$filled_parameters_file_full_path" || {
                        termination_output "Could not modify "\
"'${filled_parameters_file_full_path}'.";
                        exit 1;
                        }
                else
                    kernel_modes_file_full_path=$(find_kernel_modes_file \
                                    "$filled_parameters_file_full_path" \
                                    "$KERNEL_MODES_GAUGE_SHIFTS_RULE" \
                                    "$BINARY_KERNEL_MODES_FILES_DIRECTORY")
                    case $? in
                        0) ;;
                        1)
                            rm -f "$filled_parameters_file_full_path"
                            (( skipped_jobs_count++ ))
                            continue
                            ;;
                        *) exit 1 ;;
                    esac
                    check_qpb_parameters_line_length "Kernel modes file" \
                                "$kernel_modes_file_full_path" || exit 1
                    replace_string_in_file \
                                "$filled_parameters_file_full_path" \
                                "_BINARY_KERNEL_MODES_FILE_PATH_" \
                                "${kernel_modes_file_full_path}" \
                                            || { echo "Exiting..."; exit 1; }
                fi
            fi

            # SET SLURM SBATCH OPTIONS

            JOB_NAME="${output_filename}"
            # Remove all underscores from the JOB_NAME variable
            JOB_NAME=$(echo "$JOB_NAME" | sed 's/_//g')
            OUTPUT_FILE="${LOG_FILES_DIRECTORY}/${output_filename}.txt"
            ERROR_FILE="${LOG_FILES_DIRECTORY}/${output_filename}.err"

            SBATCH_OPTIONS="--job-name=${JOB_NAME} "
            SBATCH_OPTIONS+="--error=${ERROR_FILE} "
            SBATCH_OPTIONS+="--output=${OUTPUT_FILE} "
            SBATCH_OPTIONS+="--nodes=${NUMBER_OF_NODES} "
            SBATCH_OPTIONS+="--time=${WALLTIME} "
            if [ -n "${NTASKS_PER_NODE}" ]; then
                SBATCH_OPTIONS+="--ntasks-per-node=${NTASKS_PER_NODE} "
            fi
            if [ -n "${PARTITION_NAME}" ]; then
                SBATCH_OPTIONS+="--partition=${PARTITION_NAME} "
            fi
            if [ -n "${ADDITIONAL_OPTIONS}" ]; then
                SBATCH_OPTIONS+="${ADDITIONAL_OPTIONS} "
            fi

            # Submit job
            if [[ "${MAIN_PROGRAM_TYPE}" != "kernel-modes" ]]; then
                sbatch ${SBATCH_OPTIONS} ${JOB_SCRIPT_FULL_PATH} \
                                        ${NUMBER_OF_TASKS} \
                                        ${MAIN_PROGRAM_EXECUTABLE} \
                                        ${MPI_GEOMETRY} \
                                        ${filled_parameters_file_full_path}
                continue
            fi

            # For the "kernel-modes" main program, keep the job ID and write
            # the description file of the modes file, which records it
            sbatch_output=$(sbatch --parsable ${SBATCH_OPTIONS} \
                                        ${JOB_SCRIPT_FULL_PATH} \
                                        ${NUMBER_OF_TASKS} \
                                        ${MAIN_PROGRAM_EXECUTABLE} \
                                        ${MPI_GEOMETRY} \
                                        ${filled_parameters_file_full_path})
            # "--parsable" prints "<job ID>[;<cluster name>]"
            job_id="${sbatch_output%%;*}"
            if [[ ! "$job_id" =~ ^[0-9]+$ ]]; then
                warning_message="Submitting the job of "
                warning_message+="'${kernel_modes_file_full_path}' failed; no "
                warning_message+="description file was written."
                echo "WARNING: $warning_message" >&2
                log "WARNING" "$warning_message"
                continue
            fi
            echo "Submitted batch job ${job_id}"
            write_kernel_modes_description \
                            "$modes_description_file_full_path" \
                            "$filled_parameters_file_full_path" \
                            "$KERNEL_MODES_GAUGE_SHIFTS_RULE" \
                            "$inner_loop_varying_parameter_value" \
                            "$QCD_BETA_VALUE" "$job_id" \
                            "$MAIN_PROGRAM_EXECUTABLE" || exit 1

        done
    done
done

# SUCCESSFUL COMPLETION OUTPUT

if [ "$skipped_jobs_count" -gt 0 ]; then
    warning_message="${skipped_jobs_count} job(s) not submitted; see the "
    warning_message+="warnings above, also in '$(basename "$LOG_FILE_PATH")'."
    echo "WARNING: $warning_message" >&2
    log "WARNING" "$warning_message"
fi

# Construct the final message
final_message="${CURRENT_SCRIPT_NAME} processes complete!"
# Print the final message
echo "$final_message"

# echo -e "\n" >> "$LOG_FILE_PATH"
log "INFO" "${final_message}"

echo -e $SCRIPT_TERMINATION_MESSAGE >> "$LOG_FILE_PATH"

unset SCRIPT_TERMINATION_MESSAGE
unset LOG_FILE_PATH
#!/bin/bash


################################################################################
# library/kernel_modes.sh - Functions for the files of the "kernel-modes" main
# program
#
# The "kernel-modes" main program stores the low eigenmodes of the overlap
# kernel X = gamma5 (D - rho) of one gauge links configuration in a binary file
# with no header. These files are meant to be kept and to be loaded by other
# main programs, so "scan.sh" names and describes them as follows, inside the
# "BINARY_KERNEL_MODES_FILES_DIRECTORY" directory:
#
#   <kernel>/modes_<configuration file name>.dat   the modes, written by qpb
#   <kernel>/modes_<configuration file name>.txt   their description,
#                                    written by "scan.sh" at job submission
#
# where "BINARY_KERNEL_MODES_FILES_DIRECTORY" is the parent directory of one
# subdirectory per kernel, which "scan.sh" creates and names after the kernel
# (see "kernel_modes_directory_name"), e.g.
# "Standard_rho1_cSW0_APEiters0_BCt1_shiftsAuto".
#
# The description holds "KEY=VALUE" lines, with the names of the runner's
# parameters and with the numbers normalized (e.g. "1.0" and "1" are both
# written "1"), so that other scripts can match modes files to configurations
# and to kernels by reading them, never by sourcing them.
#
# One kernel subdirectory holds the modes of one kernel only: every
# description in it must have the same "kernel identity" (see
# "kernel_modes_identity").
#
# The overlap main programs listed in "KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS"
# can load these modes, since they build the same kernel from the same values.
# Given the same parent directory, "scan.sh" finds the modes file of each of
# their jobs from the kernel and configuration of the job, and checks its
# description (see "find_kernel_modes_file").
#
# A modes file is complete once it exists, since qpb writes it to
# "<name>.dat.tmp" and renames it only when complete. A description with no
# modes file belongs to a job still queued or running, or to one that failed.
################################################################################


# MULTIPLE SOURCING GUARD

[[ -n "${KERNEL_MODES_SH_INCLUDED}" ]] && return
KERNEL_MODES_SH_INCLUDED=1

# CONSTANTS DEFINITIONS

# Prefix of the modes and description filenames
KERNEL_MODES_FILENAME_PREFIX="modes_"

# The main programs, by label (see "main_program_label"), whose parameters files
# have a "Kernel modes file" line, filled in by "scan.sh" when kernel modes
# files are to be loaded. qpb reads it in the "KL" generic and invert main
# programs (overlap-kl-pfrac) only so far; the others ignore it until they are
# adjusted to read it too, and build their modes, if any, as before
KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS=(
        "KL" \
        "KL_invert" \
        "Zolotarev" \
        "Zolotarev_invert" \
        "Chebyshev" \
        "Chebyshev_invert" \
        "Neuberger" \
        "Neuberger_invert"
    )

# The description keys, in the order they are written, with the key of the
# qpb parameters file each one is read from and its kind: "number" values are
# normalized, "integers" values (gauge shifts, dimensions) have their
# whitespace normalized, "string" values are kept as they are. Alternative qpb
# keys are separated by "|": the generic overlap main programs read the APE
# smearing from "APE iterations" and "APE alpha", while the "kernel-modes" and
# the "invert" main programs read "Conf smearing type" and then, e.g.,
# "APE smearing iterations"
KERNEL_MODES_DESCRIPTION_KEYS=(
        "GAUGE_LINKS_CONFIGURATION_FILE" \
        "CONF_FORMAT" \
        "LATTICE_DIMENSIONS" \
        "KERNEL_OPERATOR_TYPE" \
        "RHO_VALUE" \
        "CLOVER_TERM_COEFFICIENT" \
        "CONF_SMEARING_TYPE" \
        "APE_ITERATIONS" \
        "APE_ALPHA" \
        "BC_IN_TIME" \
        "GAUGE_SHIFTS" \
        "NUMBER_OF_MODES" \
        "KERNEL_MODES_EPSILON" \
        "KERNEL_MODES_LANCZOS_MAX_VECTORS"
    )
declare -A KERNEL_MODES_DESCRIPTION_QPB_KEYS_DICTIONARY=(
        ["GAUGE_LINKS_CONFIGURATION_FILE"]="Conf file"
        ["CONF_FORMAT"]="Conf format"
        ["LATTICE_DIMENSIONS"]="Dimensions"
        ["KERNEL_OPERATOR_TYPE"]="Dslash operator"
        ["RHO_VALUE"]="rho"
        ["CLOVER_TERM_COEFFICIENT"]="c_sw"
        ["CONF_SMEARING_TYPE"]="Conf smearing type"
        ["APE_ITERATIONS"]="APE smearing iterations|APE iterations"
        ["APE_ALPHA"]="APE smearing alpha|APE alpha"
        ["BC_IN_TIME"]="BC in time"
        ["GAUGE_SHIFTS"]="Gauge shifts"
        ["NUMBER_OF_MODES"]="Number of modes"
        ["KERNEL_MODES_EPSILON"]="Kernel modes epsilon"
        ["KERNEL_MODES_LANCZOS_MAX_VECTORS"]="Lanczos max vectors"
    )
declare -A KERNEL_MODES_DESCRIPTION_KINDS_DICTIONARY=(
        ["GAUGE_LINKS_CONFIGURATION_FILE"]="string"
        ["CONF_FORMAT"]="string"
        ["LATTICE_DIMENSIONS"]="integers"
        ["KERNEL_OPERATOR_TYPE"]="string"
        ["RHO_VALUE"]="number"
        ["CLOVER_TERM_COEFFICIENT"]="number"
        ["CONF_SMEARING_TYPE"]="string"
        ["APE_ITERATIONS"]="number"
        ["APE_ALPHA"]="number"
        ["BC_IN_TIME"]="number"
        ["GAUGE_SHIFTS"]="integers"
        ["NUMBER_OF_MODES"]="number"
        ["KERNEL_MODES_EPSILON"]="number"
        ["KERNEL_MODES_LANCZOS_MAX_VECTORS"]="number"
    )

# The description keys that define the kernel X, hence the modes, besides the
# configuration itself. "GAUGE_SHIFTS_RULE" is "auto" or "fixed": with "auto"
# the shifts differ from configuration to configuration, so only the rule is
# part of the identity.
KERNEL_MODES_IDENTITY_KEYS=(
        "KERNEL_OPERATOR_TYPE" \
        "RHO_VALUE" \
        "CLOVER_TERM_COEFFICIENT" \
        "CONF_SMEARING_TYPE" \
        "APE_ITERATIONS" \
        "APE_ALPHA" \
        "BC_IN_TIME" \
        "GAUGE_SHIFTS_RULE" \
        "GAUGE_SHIFTS"
    )

# FUNCTIONS DEFINITIONS

extract_qpb_parameter_value() {
:   '
    Function: extract_qpb_parameter_value

    Description:
    Prints the value of a key of a qpb parameters file, whose lines read
    "<key> = <value>;". Leading and trailing spaces of the value are removed.

    Parameters:
    1. parameters_file: The qpb parameters file.
    2. key: The key, e.g. "rho" or "Gauge shifts".

    Returns:
    - 0 and the value, if the key appears exactly once.
    - 1 and nothing, otherwise.

    Example Usage:
    extract_qpb_parameter_value "params.ini" "Dslash operator"  # Standard
    '

    local parameters_file="$1"
    local key="$2"

    local -a values
    mapfile -t values < <(awk -v key="$key" '
        {
            line = $0
            sub(/#.*/, "", line)
            position = index(line, "=")
            if (position == 0) next
            name = substr(line, 1, position - 1)
            gsub(/^ +| +$/, "", name)
            if (name != key) next
            value = substr(line, position + 1)
            sub(/;.*/, "", value)
            gsub(/^ +| +$/, "", value)
            print value
        }' "$parameters_file" 2>/dev/null)

    [ "${#values[@]}" -eq 1 ] || return 1
    echo "${values[0]}"
}


extract_qpb_parameter_value_of_any() {
:   '
    Function: extract_qpb_parameter_value_of_any

    Description:
    Prints the value of the first of several alternative keys present in a
    qpb parameters file (see "extract_qpb_parameter_value").

    Parameters:
    1. parameters_file: The qpb parameters file.
    2. keys: The alternative keys, separated by "|", e.g.
       "Inner solver epsilon|Solver epsilon".

    Returns:
    - 0 and the value of the first key present exactly once.
    - 1 and nothing, if there is none.
    '

    local parameters_file="$1"
    local keys="$2"

    local -a alternative_keys
    IFS='|' read -r -a alternative_keys <<< "$keys"
    local key
    for key in "${alternative_keys[@]}"; do
        extract_qpb_parameter_value "$parameters_file" "$key" && return 0
    done
    return 1
}


normalize_number() {
:   '
    Function: normalize_number

    Description:
    Prints a number in a normalized form, with up to 15 significant digits and
    no trailing zeros, so that numbers equal in value are equal as strings.

    Parameters:
    1. value: The number, e.g. "1.0", "+1.0", "1e-8", "0.720".

    Returns:
    - 0 and the normalized number, e.g. "1", "1", "1e-08", "0.72".
    - 1 and nothing, if the value is not a number.
    '

    local value="$1"

    awk -v value="$value" 'BEGIN {
        if (value !~ /^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/)
            exit 1
        printf "%.15g\n", value + 0
    }'
}


kernel_modes_file_stem() {
:   '
    Function: kernel_modes_file_stem

    Description:
    Prints the stem of the modes and description filenames of a gauge links
    configuration: "modes_" followed by the configuration filename.

    Parameters:
    1. configuration_file_path: The path of the configuration file.

    Example Usage:
    kernel_modes_file_stem "/conf/conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200"
    # Outputs: modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200
    '

    local configuration_file_path="$1"

    echo "${KERNEL_MODES_FILENAME_PREFIX}$(basename "$configuration_file_path")"
}


kernel_modes_description_from_parameters_file() {
:   '
    Function: kernel_modes_description_from_parameters_file

    Description:
    Prints, as "KEY=VALUE" lines, the description of the modes that the
    "kernel-modes" main program computes with a given qpb parameters file. Keys
    whose value is still a placeholder (e.g. "_GAUGE_SHIFTS_" in a template)
    or that are absent are left out.

    It also reads the parameters files of the main programs that can load the
    modes (see "KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS"), which build the
    same kernel from the same values, so that their kernel identity can be
    compared with that of the modes files. The generic ones smear with APE
    only, and have no "Conf smearing type" key: it is then taken to be "APE".

    Parameters:
    1. parameters_file: The qpb parameters file.
    2. gauge_shifts_rule: "auto" or "fixed", written as "GAUGE_SHIFTS_RULE".

    Returns:
    - 0 and the description lines.
    - 1, with an error message, if a number cannot be read.
    '

    local parameters_file="$1"
    local gauge_shifts_rule="$2"

    local key qpb_key value
    for key in "${KERNEL_MODES_DESCRIPTION_KEYS[@]}"; do
        qpb_key="${KERNEL_MODES_DESCRIPTION_QPB_KEYS_DICTIONARY[$key]}"
        if ! value=$(extract_qpb_parameter_value_of_any "$parameters_file" \
                                                            "$qpb_key"); then
            if [ "$key" == "CONF_SMEARING_TYPE" ] \
                && extract_qpb_parameter_value "$parameters_file" \
                                        "APE iterations" > /dev/null; then
                value="APE"
            else
                continue
            fi
        fi
        # Skip unfilled placeholders
        [[ "$value" =~ ^_[A-Z0-9_]+_$ ]] && continue

        case "${KERNEL_MODES_DESCRIPTION_KINDS_DICTIONARY[$key]}" in
            number)
                value=$(normalize_number "$value") || {
                    local error_message="The value of '${qpb_key}' in "
                    error_message+="'${parameters_file}' is not a number."
                    termination_output "$error_message"
                    return 1
                    }
                ;;
            integers)
                local -a integers_array
                read -r -a integers_array <<< "$value"
                value="${integers_array[*]}"
                ;;
        esac
        echo "${key}=${value}"

        # The rule of the gauge shifts follows the gauge shifts themselves
        if [ "$key" == "BC_IN_TIME" ]; then
            echo "GAUGE_SHIFTS_RULE=${gauge_shifts_rule}"
        fi
    done
}


kernel_modes_description_value() {
:   '
    Function: kernel_modes_description_value

    Description:
    Prints the value of a key of a description, passed as text.

    Parameters:
    1. description: The "KEY=VALUE" lines.
    2. key: The key.

    Returns:
    - 0 and the value, if the key is present.
    - 1 and nothing, otherwise.
    '

    local description="$1"
    local key="$2"

    local line
    line=$(grep -m 1 "^${key}=" <<< "$description") || return 1
    echo "${line#*=}"
}


kernel_modes_identity() {
:   '
    Function: kernel_modes_identity

    Description:
    Prints the "KEY=VALUE" lines of a description that define the kernel X,
    the "kernel identity": all the modes files of one directory must share it.
    It leaves out the gauge shifts when their rule is "auto", since these then
    differ from configuration to configuration, and the APE alpha when there
    are no APE iterations, since it then has no effect.

    Parameters:
    1. description: The "KEY=VALUE" lines.
    '

    local description="$1"

    local gauge_shifts_rule ape_iterations key value
    gauge_shifts_rule=$(kernel_modes_description_value "$description" \
                                                        "GAUGE_SHIFTS_RULE")
    ape_iterations=$(kernel_modes_description_value "$description" \
                                                        "APE_ITERATIONS")
    for key in "${KERNEL_MODES_IDENTITY_KEYS[@]}"; do
        if [ "$key" == "GAUGE_SHIFTS" ] \
                            && [ "$gauge_shifts_rule" == "auto" ]; then
            continue
        fi
        if [ "$key" == "APE_ALPHA" ] && [ "$ape_iterations" == "0" ]; then
            continue
        fi
        value=$(kernel_modes_description_value "$description" "$key")
        echo "${key}=${value}"
    done
}


kernel_modes_directory_name() {
:   '
    Function: kernel_modes_directory_name

    Description:
    Prints the name of the subdirectory holding the modes of a kernel, built
    from every value of its kernel identity, so that two kernels can never share
    one: the kernel operator type, then "rho", "cSW", "APEiters", "APEalpha"
    (only with APE iterations), "BCt" (the BC in time), and "shiftsAuto" or
    "shifts<s_t>-<s_x>-<s_y>-<s_z>". Decimal points are written "p". The
    smearing type is not written, since it is named by the APE labels.

    Parameters:
    1. kernel_identity: The "KEY=VALUE" lines of the kernel identity.

    Returns:
    - 0 and the name, e.g. "Standard_rho1_cSW0_APEiters0_BCt1_shiftsAuto".
    - 1, with an error message, if a value is missing.

    Example Usage:
    kernel_modes_directory_name "$(kernel_modes_identity "$description")"
    '

    local kernel_identity="$1"

    local -a name_parts=()
    local key value
    for key in "${KERNEL_MODES_IDENTITY_KEYS[@]}"; do
        # Keys left out of the identity (the APE alpha without APE iterations,
        # the gauge shifts with the rule "auto") are left out of the name
        value=$(kernel_modes_description_value "$kernel_identity" "$key") \
                                                                    || continue
        if [ -z "$value" ]; then
            termination_output "The value of '${key}' is missing; the kernel "\
"modes files directory cannot be named."
            return 1
        fi
        case "$key" in
            KERNEL_OPERATOR_TYPE)
                name_parts+=("$value") ;;
            CONF_SMEARING_TYPE)
                ;;
            BC_IN_TIME)
                name_parts+=("BCt${value}") ;;
            GAUGE_SHIFTS_RULE)
                [ "$value" == "auto" ] && name_parts+=("shiftsAuto") ;;
            GAUGE_SHIFTS)
                name_parts+=("shifts${value// /-}") ;;
            *)
                name_parts+=(\
                    "${MODIFIABLE_PARAMETERS_LABELS_DICTIONARY[$key]}${value}")
                ;;
        esac
    done

    local name
    name=$(IFS="_"; echo "${name_parts[*]}")
    echo "${name//./p}"
}


compare_kernel_modes_identities() {
:   '
    Function: compare_kernel_modes_identities

    Description:
    Compares two kernel identities and prints a line for each key whose value
    differs.

    Parameters:
    1. first_identity: The "KEY=VALUE" lines of the first.
    2. second_identity: The "KEY=VALUE" lines of the second.

    Returns:
    - 0 if they are equal.
    - 1 if they differ; the differences are printed as
      "KEY: <first value> vs <second value>".
    '

    local first_identity="$1"
    local second_identity="$2"

    [ "$first_identity" == "$second_identity" ] && return 0

    local key first_value second_value
    for key in "${KERNEL_MODES_IDENTITY_KEYS[@]}"; do
        first_value=$(kernel_modes_description_value "$first_identity" "$key")
        second_value=$(kernel_modes_description_value "$second_identity" "$key")
        if [ "$first_value" != "$second_value" ]; then
            echo "${key}: '${first_value:-(none)}' vs '${second_value:-(none)}'"
        fi
    done
    return 1
}


slurm_job_is_active() {
:   '
    Function: slurm_job_is_active

    Description:
    Checks whether a SLURM job is still queued or running.

    Parameters:
    1. job_id: The SLURM job ID; may be empty.

    Returns:
    - 0 if "squeue" lists the job.
    - 1 if it does not, if the ID is empty, or if "squeue" is unavailable.
    '

    local job_id="$1"

    [ -n "$job_id" ] || return 1
    command -v squeue > /dev/null 2>&1 || return 1
    [ -n "$(squeue -h -j "$job_id" -o "%T" 2>/dev/null)" ]
}


check_kernel_modes_directory() {
:   '
    Function: check_kernel_modes_directory

    Description:
    Checks that a modes directory holds only the modes of a given kernel. Each
    description in it counts if its modes file exists or its job is still
    queued or running; a description left by a job that failed does not, and
    is overwritten when its configuration is computed again.

    Parameters:
    1. kernel_modes_directory: The modes directory.
    2. kernel_identity: The kernel identity of the scan.

    Returns:
    - 0 if every description that counts has this kernel identity.
    - 1, with an error message, at the first one that does not.
    '

    local kernel_modes_directory="$1"
    local kernel_identity="$2"

    local description_file modes_file description job_id differences
    for description_file in \
        "$kernel_modes_directory/${KERNEL_MODES_FILENAME_PREFIX}"*.txt; do
        [ -f "$description_file" ] || continue

        modes_file="${description_file%.txt}.dat"
        description=$(< "$description_file")
        job_id=$(kernel_modes_description_value "$description" "SLURM_JOB_ID")
        if [ ! -e "$modes_file" ] && ! slurm_job_is_active "$job_id"; then
            continue
        fi

        differences=$(compare_kernel_modes_identities \
                "$(kernel_modes_identity "$description")" "$kernel_identity") \
                                                                    && continue

        local error_message="The kernel modes files directory "
        error_message+="'${kernel_modes_directory}' must hold the modes of "
        error_message+="one kernel only, but "
        error_message+="'$(basename "$description_file")' describes another "
        error_message+="kernel; it was probably moved or edited by hand. Move "
        error_message+="it and its modes file to the directory of their "
        error_message+="kernel, or delete them. Differences (that file vs "
        error_message+="this scan):\n${differences}"
        termination_output "$error_message"
        return 1
    done

    return 0
}


kernel_modes_job_is_needed() {
:   '
    Function: kernel_modes_job_is_needed

    Description:
    Decides whether the job computing the modes of one configuration is to be
    submitted, from the files already in the modes directory. It is skipped,
    with a warning, if the modes file exists, also when it holds fewer modes or
    less accurate ones than requested, since existing modes files are never
    replaced; and if its job is still queued or running. A job that left a
    description but no modes file is submitted again, with a warning.

    Parameters:
    1. modes_file: The modes file path.
    2. description_file: The description file path.
    3. number_of_modes: The number of modes requested.
    4. kernel_modes_epsilon: The accuracy requested.

    Returns:
    - 0 if the job is to be submitted.
    - 1 if it is to be skipped.
    '

    local modes_file="$1"
    local description_file="$2"
    local number_of_modes="$3"
    local kernel_modes_epsilon="$4"

    local warning_message description job_id stored_modes stored_epsilon

    if [ -e "$modes_file" ]; then
        warning_message="Kernel modes file '${modes_file}' already exists"
        if [ ! -f "$description_file" ]; then
            warning_message+=", with no description file, so its kernel is "
            warning_message+="unknown"
        else
            description=$(< "$description_file")
            stored_modes=$(kernel_modes_description_value "$description" \
                                                            "NUMBER_OF_MODES")
            stored_epsilon=$(kernel_modes_description_value "$description" \
                                                    "KERNEL_MODES_EPSILON")
            local separator=", "
            if awk -v stored="$stored_modes" -v wanted="$number_of_modes" \
                        'BEGIN { exit !(stored + 0 < wanted + 0) }'; then
                warning_message+="${separator}with ${stored_modes} modes, "
                warning_message+="fewer than the ${number_of_modes} requested"
                separator=", and "
            fi
            if awk -v stored="$stored_epsilon" \
                        -v wanted="$kernel_modes_epsilon" \
                        'BEGIN { exit !(stored + 0 > wanted + 0) }'; then
                warning_message+="${separator}accurate to ${stored_epsilon} "
                warning_message+="only, ${kernel_modes_epsilon} requested"
            fi
        fi
        warning_message+=". Its job is skipped; delete the file to compute "
        warning_message+="the modes anew."

    elif [ -f "$description_file" ]; then
        description=$(< "$description_file")
        job_id=$(kernel_modes_description_value "$description" "SLURM_JOB_ID")
        if slurm_job_is_active "$job_id"; then
            warning_message="The job computing '${modes_file}' (SLURM job "
            warning_message+="${job_id}) is still queued or running; it is "
            warning_message+="not submitted again."
        else
            warning_message="The job that was to compute '${modes_file}' "
            warning_message+="(SLURM job ${job_id:-unknown}) did not produce "
            warning_message+="it; it is submitted again."
            echo "WARNING: $warning_message" >&2
            log "WARNING" "$warning_message"
            return 0
        fi

    else
        return 0
    fi

    echo "WARNING: $warning_message" >&2
    log "WARNING" "$warning_message"
    return 1
}


main_program_can_load_kernel_modes() {
:   '
    Function: main_program_can_load_kernel_modes

    Description:
    Tells whether the parameters files of a main program have a "Kernel modes
    file" line, i.e. whether its label is among
    "KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS".

    Parameters:
    1. main_program_label: The label, e.g. "Zolotarev_invert" (see
       "main_program_label").

    Returns:
    - 0 if it can load kernel modes files.
    - 1 otherwise.
    '

    local main_program_label="$1"

    local label
    for label in "${KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS[@]}"; do
        [ "$label" == "$main_program_label" ] && return 0
    done
    return 1
}


check_qpb_parameters_line_length() {
:   '
    Function: check_qpb_parameters_line_length

    Description:
    Checks that the line "<key> = <value>;" of a qpb parameters file is short
    enough for qpb, which reads lines of at most 255 characters, the newline
    included.

    Parameters:
    1. key: The key, e.g. "Kernel modes file".
    2. value: The value.

    Returns:
    - 0 if the line is at most 254 characters long.
    - 1, with an error message, otherwise.
    '

    local key="$1"
    local value="$2"

    local line="${key} = ${value};"
    if [ "${#line}" -gt 254 ]; then
        local error_message="The line '${line}' of the parameters file would "
        error_message+="be longer than the 254 characters qpb can read. Use a "
        error_message+="shorter path."
        termination_output "$error_message"
        return 1
    fi
    return 0
}


find_kernel_modes_file() {
:   '
    Function: find_kernel_modes_file

    Description:
    Finds the modes file that a job of a main program listed in
    "KERNEL_MODES_LOADING_MAIN_PROGRAM_LABELS" is to load, and checks that it
    can, before the job is submitted. The file
    is "<parent directory>/<kernel subdirectory>/modes_<configuration file
    name>.dat", where the subdirectory is named after the kernel of the job,
    read from its filled parameters file, exactly as for the "kernel-modes"
    main program that wrote it. The job is to be skipped, with a warning, if:
    - the modes file does not exist (also if its job is still queued or
      running);
    - it has no description file;
    - its description has another kernel identity, other gauge shifts, or
      other lattice dimensions than the job (only possible if files were
      moved or edited by hand);
    - it holds fewer modes than the "Deflation k" of the job.
    If the modes are not known to be accurate enough for the job, it only
    warns: qpb itself checks, when it loads them, that each mode has
    ||X v - lambda v|| / |lambda| <= sqrt(inner solver epsilon), which the
    stored "KERNEL_MODES_EPSILON" guarantees only if it is not larger.

    These two checks, on the number and on the accuracy of the modes, concern
    the deflation of the modes, so they are made only for the main programs
    that deflate, whose parameters files have a "Deflation k" line ("KL" and
    "Zolotarev"); the accuracy rule is that of the "KL" main programs. For the
    others ("Chebyshev" and "Neuberger") it is not yet known how qpb will use
    the modes, so the modes file is only checked to exist and to belong to the
    kernel of the job.

    Parameters:
    1. parameters_file: The filled qpb parameters file of the job.
    2. gauge_shifts_rule: "auto" or "fixed".
    3. kernel_modes_parent_directory: The parent of the kernel subdirectories.

    Returns:
    - 0 and the modes file path, if the job can load it.
    - 1, with a warning, if the job is to be skipped.
    - 2, with an error message, if the parameters file cannot be read.
    '

    local parameters_file="$1"
    local gauge_shifts_rule="$2"
    local kernel_modes_parent_directory="$3"

    local job_description job_identity directory_name configuration_file
    job_description=$(kernel_modes_description_from_parameters_file \
                        "$parameters_file" "$gauge_shifts_rule") || return 2
    job_identity=$(kernel_modes_identity "$job_description")
    directory_name=$(kernel_modes_directory_name "$job_identity") || return 2
    configuration_file=$(kernel_modes_description_value "$job_description" \
                                            "GAUGE_LINKS_CONFIGURATION_FILE")
    if [ -z "$configuration_file" ]; then
        termination_output "No configuration file in '${parameters_file}'."
        return 2
    fi

    local modes_files_stem="${kernel_modes_parent_directory}/${directory_name}/"
    modes_files_stem+=$(kernel_modes_file_stem "$configuration_file")
    local modes_file="${modes_files_stem}.dat"
    local description_file="${modes_files_stem}.txt"

    # Empty for the main programs that do not deflate
    local deflation_k
    deflation_k=$(extract_qpb_parameter_value "$parameters_file" "Deflation k")

    local warning_message="" warning_details="" stored_description job_id
    if [ ! -e "$modes_file" ]; then
        if [ -f "$description_file" ]; then
            job_id=$(kernel_modes_description_value \
                                "$(< "$description_file")" "SLURM_JOB_ID")
        fi
        if slurm_job_is_active "$job_id"; then
            warning_message="Kernel modes file '${modes_file}' is still being "
            warning_message+="computed (SLURM job ${job_id})"
        else
            warning_message="Kernel modes file '${modes_file}' does not "
            warning_message+="exist (compute it with the 'kernel-modes' main "
            warning_message+="program first)"
        fi

    elif [ ! -f "$description_file" ]; then
        warning_message="Kernel modes file '${modes_file}' has no description "
        warning_message+="file, so its kernel cannot be checked"

    else
        stored_description=$(< "$description_file")
        local differences key job_value stored_value
        differences=$(compare_kernel_modes_identities \
                            "$(kernel_modes_identity "$stored_description")" \
                                                            "$job_identity")
        for key in "GAUGE_SHIFTS" "LATTICE_DIMENSIONS"; do
            job_value=$(kernel_modes_description_value "$job_description" \
                                                                    "$key")
            stored_value=$(kernel_modes_description_value \
                                                "$stored_description" "$key")
            if [ "$job_value" != "$stored_value" ]; then
                differences+=$'\n'"${key}: '${stored_value:-(none)}' vs "
                differences+="'${job_value:-(none)}'"
            fi
        done
        differences="${differences#$'\n'}"

        local stored_modes
        stored_modes=$(kernel_modes_description_value "$stored_description" \
                                                            "NUMBER_OF_MODES")

        if [ -n "$differences" ]; then
            warning_message="Kernel modes file '${modes_file}' is described as "
            warning_message+="the modes of another kernel or lattice; it was "
            warning_message+="probably moved or edited by hand"
            warning_details="Differences (that file vs this job):\n"
            warning_details+="${differences}"
        elif [ -n "$deflation_k" ] \
            && awk -v stored="$stored_modes" -v wanted="$deflation_k" \
                        'BEGIN { exit !(stored + 0 < wanted + 0) }'; then
            warning_message="Kernel modes file '${modes_file}' holds "
            warning_message+="${stored_modes} modes, fewer than the Deflation "
            warning_message+="k = ${deflation_k} of the job"
        fi
    fi

    if [ -n "$warning_message" ]; then
        warning_message+="; the job using parameters file "
        warning_message+="'$(basename "$parameters_file")' is skipped."
        if [ -n "$warning_details" ]; then
            warning_message+="\n${warning_details}"
        fi
        echo -e "WARNING: $warning_message" >&2
        log "WARNING" "$warning_message"
        return 1
    fi

    # The accuracy is only warned about; qpb checks the actual residuals
    local inner_solver_epsilon="" stored_epsilon
    if [ -n "$deflation_k" ]; then
        inner_solver_epsilon=$(extract_qpb_parameter_value_of_any \
                    "$parameters_file" "Inner solver epsilon|Solver epsilon")
    fi
    stored_epsilon=$(kernel_modes_description_value "$stored_description" \
                                                    "KERNEL_MODES_EPSILON")
    if [ -n "$inner_solver_epsilon" ] \
        && awk -v stored="$stored_epsilon" -v inner="$inner_solver_epsilon" \
                    'BEGIN { exit !(stored + 0 > sqrt(inner + 0)) }'; then
        warning_message="The modes of '${modes_file}' are accurate to "
        warning_message+="${stored_epsilon}, which does not guarantee the "
        warning_message+="sqrt(${inner_solver_epsilon}) the job using "
        warning_message+="parameters file '$(basename "$parameters_file")' "
        warning_message+="requires; qpb will stop the job if a mode falls "
        warning_message+="short of it. The job is submitted."
        echo "WARNING: $warning_message" >&2
        log "WARNING" "$warning_message"
    fi

    echo "$modes_file"
    return 0
}


write_kernel_modes_description() {
:   '
    Function: write_kernel_modes_description

    Description:
    Writes the description file of a submitted "kernel-modes" job, next to the
    modes file it is to write. The file is written whole under a temporary
    name and then renamed.

    Parameters:
    1. description_file: The description file path.
    2. parameters_file: The filled qpb parameters file of the job.
    3. gauge_shifts_rule: "auto" or "fixed".
    4. configuration_label: The gauge links configuration label.
    5. qcd_beta_value: The beta value of the ensemble.
    6. job_id: The SLURM job ID.
    7. main_program_executable: The path of the executable.

    Returns:
    - 0 on success.
    - 1, with an error message, on failure.
    '

    local description_file="$1"
    local parameters_file="$2"
    local gauge_shifts_rule="$3"
    local configuration_label="$4"
    local qcd_beta_value="$5"
    local job_id="$6"
    local main_program_executable="$7"

    local description
    description=$(kernel_modes_description_from_parameters_file \
                        "$parameters_file" "$gauge_shifts_rule") || return 1

    local temporary_file="${description_file}.tmp"
    {
        echo "# Description of the kernel modes file"\
            "'$(basename "${description_file%.txt}.dat")', written by"\
            "QPB-runner's scan.sh when its job was submitted."
        echo "KERNEL_MODES_FILE=$(basename "${description_file%.txt}.dat")"
        echo "GAUGE_LINKS_CONFIGURATION_LABEL=${configuration_label}"
        echo "QCD_BETA_VALUE=${qcd_beta_value}"
        echo "$description"
        echo "SLURM_JOB_ID=${job_id}"
        echo "SUBMISSION_DATE=$(date '+%Y-%m-%d %H:%M:%S')"
        echo "PARAMETERS_FILE=${parameters_file}"
        echo "MAIN_PROGRAM_EXECUTABLE=$(realpath "$main_program_executable")"
    } > "$temporary_file" && mv "$temporary_file" "$description_file" || {
        termination_output "Could not write description file "\
"'${description_file}'."
        return 1
        }
}

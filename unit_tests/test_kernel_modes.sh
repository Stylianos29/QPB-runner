#!/bin/bash


######################################################################
# unit_tests/test_kernel_modes.sh - Unit tests of library/kernel_modes.sh
#
# Run from the "unit_tests" directory: ./test_kernel_modes.sh
######################################################################


# SOURCE DEPENDENCIES

LIBRARY_SCRIPTS_DIRECTORY_FULL_PATH="$(realpath ../library)"
# Source all custom functions scripts from "QPB-runner/library" using a
# loop avoiding this way name-specific sourcing and thus potential typos
for library_script in "$LIBRARY_SCRIPTS_DIRECTORY_FULL_PATH"/*;
do
    # Check if the current file in the loop is a regular file
    if [ -f "$library_script" ]; then
        source "$library_script"
    fi
done
unset LIBRARY_SCRIPTS_DIRECTORY_FULL_PATH

# COMMAND-LINE ARGUMENTS CHECKS

unittest_option_default_value="-v"
# Check if an argument is provided; if not, use the default value
unittest_option=${1:-$unittest_option_default_value}

# TEST FIXTURES

TEST_DIRECTORY=$(mktemp -d)
trap 'rm -rf "$TEST_DIRECTORY"' EXIT
# The functions log their warnings
export LOG_FILE_PATH="${TEST_DIRECTORY}/log.txt"

# Prints a filled "kernel-modes" parameters file; the arguments override rho
# and the gauge shifts
parameters_file_contents() {
    local rho="${1:-1.0}"
    local gauge_shifts="${2:-0 0 0 0}"
    cat <<EOF
Dimensions = 48 24 24 24;
Random seed = 99523696;
Conf = file;
Conf format = raw_32;
Conf file = /conf/conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200;
Conf smearing type = APE;
APE smearing iterations = 0;
APE smearing alpha = 0.72;
Gauge shifts = ${gauge_shifts};
rho = ${rho};
c_sw = 0;
Dslash operator = Standard;
BC in time = +1.0;
Number of modes = 64;
Kernel modes epsilon = 1e-8;   # a comment
Lanczos max vectors = 1024;
Kernel modes file = /modes/modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200.dat;
EOF
}

# Writes the description file of a modes file into the test directory
write_test_description() {
    local stem="$1"
    local rho="$2"
    local job_id="$3"
    local number_of_modes="${4:-64}"
    parameters_file_contents "$rho" > "${TEST_DIRECTORY}/params.ini"
    sed -i "s/^Number of modes = .*/Number of modes = ${number_of_modes};/" \
                                                "${TEST_DIRECTORY}/params.ini"
    write_kernel_modes_description "${TEST_DIRECTORY}/${stem}.txt" \
        "${TEST_DIRECTORY}/params.ini" "fixed" "0024200" "6.20" "$job_id" \
                                                                "/bin/true"
}

# UNIT TESTS

test_extract_qpb_parameter_value() {
    local parameters_file="${TEST_DIRECTORY}/extract.ini"
    parameters_file_contents > "$parameters_file"
    echo "rho = 2.0;" >> "${TEST_DIRECTORY}/duplicate.ini"
    echo "rho = 3.0;" >> "${TEST_DIRECTORY}/duplicate.ini"

    local output
    output=$(extract_qpb_parameter_value "$parameters_file" "Gauge shifts")
    [ "$output" == "0 0 0 0" ] || { echo "ERROR: Got '$output'."; return 1; }
    output=$(extract_qpb_parameter_value "$parameters_file" \
                                                    "Kernel modes epsilon")
    [ "$output" == "1e-8" ] || { echo "ERROR: Got '$output'."; return 1; }
    # "rho" must not match "Conf smearing type" or any other key
    output=$(extract_qpb_parameter_value "$parameters_file" "rho")
    [ "$output" == "1.0" ] || { echo "ERROR: Got '$output'."; return 1; }
    extract_qpb_parameter_value "$parameters_file" "mass" > /dev/null && {
        echo "ERROR: An absent key was found."; return 1; }
    extract_qpb_parameter_value "${TEST_DIRECTORY}/duplicate.ini" "rho" \
        > /dev/null && { echo "ERROR: A duplicate key was accepted."; return 1; }
    return 0
}


test_normalize_number() {
    test_input_values_list=("1.0" "+1.0" "1" "0.720" "1e-8" "1E-08" "-0.5" \
                                                            "1024" ".5")
    expected_output_values_list=("1" "1" "1" "0.72" "1e-08" "1e-08" "-0.5" \
                                                            "1024" "0.5")

    assert_multiple_function_outputs normalize_number \
                            test_input_values_list expected_output_values_list \
                                                                    || return 1

    local value
    for value in "abc" "" "1.0.0" "1e" "_RHO_VALUE_"; do
        normalize_number "$value" > /dev/null && {
            echo "ERROR: '$value' was accepted as a number."; return 1; }
    done
    return 0
}


test_kernel_modes_file_stem() {
    local output
    output=$(kernel_modes_file_stem \
                        "/conf/dir/conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200")
    [ "$output" == "modes_conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200" ] || {
        echo "ERROR: Got '$output'."; return 1; }
}


test_kernel_modes_description_from_parameters_file() {
    local parameters_file="${TEST_DIRECTORY}/description.ini"
    parameters_file_contents "1.0" "26  9 15 14" > "$parameters_file"

    local description expected
    description=$(kernel_modes_description_from_parameters_file \
                                        "$parameters_file" "auto") || return 1
    expected="GAUGE_LINKS_CONFIGURATION_FILE=/conf/conf_Nf0_b6p20_L24T48_apeN1a0p72.0024200
CONF_FORMAT=raw_32
LATTICE_DIMENSIONS=48 24 24 24
KERNEL_OPERATOR_TYPE=Standard
RHO_VALUE=1
CLOVER_TERM_COEFFICIENT=0
CONF_SMEARING_TYPE=APE
APE_ITERATIONS=0
APE_ALPHA=0.72
BC_IN_TIME=1
GAUGE_SHIFTS_RULE=auto
GAUGE_SHIFTS=26 9 15 14
NUMBER_OF_MODES=64
KERNEL_MODES_EPSILON=1e-08
KERNEL_MODES_LANCZOS_MAX_VECTORS=1024"
    [ "$description" == "$expected" ] || {
        echo "ERROR: Got:"; echo "$description"; return 1; }

    # Placeholders, as in a template, are left out
    sed -i -e 's/^Gauge shifts = .*/Gauge shifts = _GAUGE_SHIFTS_;/' \
        -e 's/^Conf file = .*/Conf file = _GAUGE_LINKS_CONFIGURATION_FILE_FULL_PATH_;/' \
                                                        "$parameters_file"
    description=$(kernel_modes_description_from_parameters_file \
                                        "$parameters_file" "auto") || return 1
    grep -q "^GAUGE_SHIFTS=\|^GAUGE_LINKS_CONFIGURATION_FILE=" \
        <<< "$description" && { echo "ERROR: Placeholder kept."; return 1; }

    # A value that is not a number is an error
    sed -i 's/^rho = .*/rho = one;/' "$parameters_file"
    kernel_modes_description_from_parameters_file "$parameters_file" \
            "auto" > /dev/null 2>&1 && { echo "ERROR: 'one' accepted."; \
                                                                    return 1; }
    return 0
}


test_kernel_modes_identity() {
    local fixed auto auto_other_shifts identity
    fixed=$(printf '%s\n' "KERNEL_OPERATOR_TYPE=Standard" "RHO_VALUE=1" \
            "CLOVER_TERM_COEFFICIENT=0" "CONF_SMEARING_TYPE=APE" \
            "APE_ITERATIONS=0" "APE_ALPHA=0.72" "BC_IN_TIME=1" \
            "GAUGE_SHIFTS_RULE=fixed" "GAUGE_SHIFTS=0 0 0 0" \
            "NUMBER_OF_MODES=64")
    auto=$(sed -e 's/=fixed/=auto/' -e 's/=0 0 0 0/=26 9 15 14/' <<< "$fixed")
    auto_other_shifts=$(sed 's/=26 9 15 14/=1 2 3 4/' <<< "$auto")

    identity=$(kernel_modes_identity "$fixed")
    # The number of modes is not part of the identity, the fixed shifts are,
    # and the APE alpha is not without APE iterations
    grep -q "^NUMBER_OF_MODES=" <<< "$identity" && {
        echo "ERROR: Number of modes in identity."; return 1; }
    grep -q "^GAUGE_SHIFTS=0 0 0 0$" <<< "$identity" || {
        echo "ERROR: Fixed shifts not in identity."; return 1; }
    grep -q "^APE_ALPHA=" <<< "$identity" && {
        echo "ERROR: APE alpha in identity without APE iterations."; return 1; }
    identity=$(kernel_modes_identity "$(sed 's/^APE_ITERATIONS=0/APE_ITERATIONS=1/' \
                                                            <<< "$fixed")")
    grep -q "^APE_ALPHA=0.72$" <<< "$identity" || {
        echo "ERROR: APE alpha not in identity with APE iterations."; return 1; }

    # With the rule "auto", the shifts are left out
    compare_kernel_modes_identities "$(kernel_modes_identity "$auto")" \
        "$(kernel_modes_identity "$auto_other_shifts")" > /dev/null || {
        echo "ERROR: Auto shifts compared."; return 1; }

    local differences
    differences=$(compare_kernel_modes_identities \
        "$(kernel_modes_identity "$fixed")" "$(kernel_modes_identity "$auto")")\
                    && { echo "ERROR: Fixed and auto found equal."; return 1; }
    [ "$differences" == "GAUGE_SHIFTS_RULE: 'fixed' vs 'auto'
GAUGE_SHIFTS: '0 0 0 0' vs '(none)'" ] || {
        echo "ERROR: Got differences:"; echo "$differences"; return 1; }
    return 0
}


# NOTE: These tests replace "slurm_job_is_active" by a fake, in which job 111
# is queued or running, so their bodies run in a subshell
test_kernel_modes_directory_name() {
    local identity output
    identity=$(printf '%s\n' "KERNEL_OPERATOR_TYPE=Standard" "RHO_VALUE=1" \
            "CLOVER_TERM_COEFFICIENT=0" "CONF_SMEARING_TYPE=APE" \
            "APE_ITERATIONS=0" "BC_IN_TIME=1" "GAUGE_SHIFTS_RULE=auto")
    output=$(kernel_modes_directory_name "$identity")
    [ "$output" == "Standard_rho1_cSW0_APEiters0_BCt1_shiftsAuto" ] || {
        echo "ERROR: Got '$output'."; return 1; }

    identity=$(printf '%s\n' "KERNEL_OPERATOR_TYPE=Brillouin" \
            "RHO_VALUE=1.5" "CLOVER_TERM_COEFFICIENT=1.2" \
            "CONF_SMEARING_TYPE=APE" "APE_ITERATIONS=10" "APE_ALPHA=0.72" \
            "BC_IN_TIME=-1" "GAUGE_SHIFTS_RULE=fixed" "GAUGE_SHIFTS=14 7 6 2")
    output=$(kernel_modes_directory_name "$identity")
    [ "$output" == \
    "Brillouin_rho1p5_cSW1p2_APEiters10_APEalpha0p72_BCt-1_shifts14-7-6-2" ] \
                            || { echo "ERROR: Got '$output'."; return 1; }

    # A missing value is an error
    kernel_modes_directory_name "$(sed 's/^RHO_VALUE=.*/RHO_VALUE=/' \
            <<< "$identity")" > /dev/null 2>&1 && {
        echo "ERROR: A missing value was accepted."; return 1; }
    return 0
}


test_check_kernel_modes_directory() (
    rm -f "$TEST_DIRECTORY"/modes_*
    slurm_job_is_active() { [ "$1" == "111" ]; }

    local identity
    parameters_file_contents "1.0" > "${TEST_DIRECTORY}/params.ini"
    identity=$(kernel_modes_identity "$(\
        kernel_modes_description_from_parameters_file \
                                "${TEST_DIRECTORY}/params.ini" "fixed")")

    # An empty directory
    check_kernel_modes_directory "$TEST_DIRECTORY" "$identity" \
                    2>/dev/null || { echo "ERROR: Empty directory."; return 1; }

    # Complete modes of the same kernel, with rho written differently
    write_test_description "modes_a" "1" "100"
    touch "${TEST_DIRECTORY}/modes_a.dat"
    check_kernel_modes_directory "$TEST_DIRECTORY" "$identity" \
                    2>/dev/null || { echo "ERROR: Same kernel."; return 1; }

    # A failed job of another kernel counts for nothing
    write_test_description "modes_b" "1.5" "222"
    check_kernel_modes_directory "$TEST_DIRECTORY" "$identity" \
                    2>/dev/null || { echo "ERROR: Failed job."; return 1; }

    # A running job of another kernel counts
    write_test_description "modes_b" "1.5" "111"
    check_kernel_modes_directory "$TEST_DIRECTORY" "$identity" \
            2>/dev/null && { echo "ERROR: Running job missed."; return 1; }

    # Complete modes of another kernel count
    write_test_description "modes_b" "1.5" "222"
    touch "${TEST_DIRECTORY}/modes_b.dat"
    check_kernel_modes_directory "$TEST_DIRECTORY" "$identity" \
            2>/dev/null && { echo "ERROR: Other kernel missed."; return 1; }

    rm -f "$TEST_DIRECTORY"/modes_*
    return 0
)


test_kernel_modes_job_is_needed() (
    rm -f "$TEST_DIRECTORY"/modes_*
    slurm_job_is_active() { [ "$1" == "111" ]; }
    local stem="${TEST_DIRECTORY}/modes_c"

    # Nothing there yet
    kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-8 \
                    2>/dev/null || { echo "ERROR: New job skipped."; return 1; }
    # Queued or running
    write_test_description "modes_c" "1.0" "111"
    kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-8 \
            2>/dev/null && { echo "ERROR: Running job resubmitted."; return 1; }
    # Failed
    write_test_description "modes_c" "1.0" "222"
    kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-8 \
            2>/dev/null || { echo "ERROR: Failed job not resubmitted."; \
                                                                    return 1; }
    # Complete, also with fewer or less accurate modes than requested
    touch "${stem}.dat"
    kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-8 \
            2>/dev/null && { echo "ERROR: Complete job resubmitted."; return 1; }
    write_test_description "modes_c" "1.0" "222" "20"
    local warning
    warning=$(kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-10 \
                                                                    2>&1) && {
        echo "ERROR: Job with fewer modes resubmitted."; return 1; }
    [[ "$warning" == *"already exists, with 20 modes, fewer than the 64 "\
"requested, and accurate to 1e-08 only, 1e-10 requested. Its job"* ]] || {
        echo "ERROR: Got warning '$warning'."; return 1; }
    # Complete, with no description
    rm -f "${stem}.txt"
    kernel_modes_job_is_needed "${stem}.dat" "${stem}.txt" 64 1e-8 \
            2>/dev/null && { echo "ERROR: Undescribed modes file replaced."; \
                                                                    return 1; }

    rm -f "$TEST_DIRECTORY"/modes_*
    return 0
)


test_write_kernel_modes_description() {
    rm -f "$TEST_DIRECTORY"/modes_*
    write_test_description "modes_d" "1.0" "4242" || return 1

    local description_file="${TEST_DIRECTORY}/modes_d.txt"
    [ -f "${description_file}.tmp" ] && {
        echo "ERROR: Temporary file left."; return 1; }
    local description
    description=$(< "$description_file")
    local expected_line
    for expected_line in "KERNEL_MODES_FILE=modes_d.dat" \
            "GAUGE_LINKS_CONFIGURATION_LABEL=0024200" "QCD_BETA_VALUE=6.20" \
            "RHO_VALUE=1" "SLURM_JOB_ID=4242" "GAUGE_SHIFTS_RULE=fixed" \
            "MAIN_PROGRAM_EXECUTABLE=$(realpath /bin/true)"; do
        grep -qxF "$expected_line" <<< "$description" || {
            echo "ERROR: Line '$expected_line' missing."; return 1; }
    done
    # Every line but the first comment is a "KEY=VALUE" line
    tail -n +2 "$description_file" | grep -qv '^[A-Z_]*=' && {
        echo "ERROR: A line is not 'KEY=VALUE'."; return 1; }

    rm -f "$TEST_DIRECTORY"/modes_*
    return 0
}


unittest $unittest_option

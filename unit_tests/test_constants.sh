#!/bin/bash


# TODO: Write description
######################################################################
# unit_tests/test_output.sh - Script for 
#
#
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

# CUSTOM CONSTANTS VALUES UNIT TESTS

test_BARE_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="BARE_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "KAPPA_VALUE")

    assert_arrays_equal "$tested_array" expected_array
}


test_BARE_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="BARE_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "KAPPA_VALUE" "SOLVER_EPSILON" "SOLVER_MAX_ITERATIONS")

    assert_arrays_equal "$tested_array" expected_array
}


test_BARE_EIGENS_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="BARE_EIGENS_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "KAPPA_VALUE" "EIGENSOLVER_EPSILON" "EIGENSOLVER_MAX_ITERATIONS")

    assert_arrays_equal "$tested_array" expected_array
}


test_KL_EIGENS_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="KL_EIGENS_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "KL_DIAGONAL_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "SCALING_FACTOR" \
            "EIGENSOLVER_EPSILON" "EIGENSOLVER_MAX_ITERATIONS")

    assert_arrays_equal "$tested_array" expected_array
}


test_EIGENS_ARRAYS_REGISTERED_IN_DICTIONARY() {

    local method label
    for method in Bare Chebyshev KL Neuberger Zolotarev; do
        label="${method}_eigens"
        [ -n "${ITERABLE_PARAMETERS_NAMES_DICTIONARY[$label]}" ] || {
            echo "ERROR: '$label' missing from dictionary."; return 1; }
        declare -n eigens_array="${ITERABLE_PARAMETERS_NAMES_DICTIONARY[$label]}"
        [[ " ${eigens_array[*]} " == *" EIGENSOLVER_EPSILON EIGENSOLVER_MAX_ITERATIONS " ]] || {
            echo "ERROR: '$label' lacks the eigensolver parameters."; return 1; }
        unset -n eigens_array
    done
}


test_KERNEL_MODES_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="${ITERABLE_PARAMETERS_NAMES_DICTIONARY["Kernel_modes"]}"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "APE_ITERATIONS" \
            "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "RHO_VALUE" \
            "NUMBER_OF_MODES" "KERNEL_MODES_EPSILON" \
            "KERNEL_MODES_LANCZOS_MAX_VECTORS")

    assert_arrays_equal "$tested_array" expected_array
}


test_CHEBYSHEV_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="CHEBYSHEV_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "NUMBER_OF_CHEBYSHEV_TERMS" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DELTA_MIN" "DELTA_MAX")

    assert_arrays_equal "$tested_array" expected_array
}


test_CHEBYSHEV_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="CHEBYSHEV_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "NUMBER_OF_CHEBYSHEV_TERMS" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DELTA_MIN" "DELTA_MAX" "SOLVER_EPSILON" \
            "SOLVER_MAX_ITERATIONS")

    assert_arrays_equal "$tested_array" expected_array
}


test_KL_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="KL_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "KL_DIAGONAL_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "SCALING_FACTOR" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DEFLATION_LANCZOS_MAX_VECTORS" \
            "DEFLATION_K")

    assert_arrays_equal "$tested_array" expected_array
}


test_KL_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="KL_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "KL_DIAGONAL_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "SCALING_FACTOR" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DEFLATION_LANCZOS_MAX_VECTORS" \
            "DEFLATION_K" "SOLVER_EPSILON" "SOLVER_MAX_ITERATIONS" \
            "PRECONDITIONER_EPSILON" "PRECONDITIONER_MSCG_EPSILON" \
            "PRECONDITIONER_MAX_ITERATIONS" "PRECONDITIONER_SCALING_FACTOR" \
            "NUMBER_OF_SPINORS")

    assert_arrays_equal "$tested_array" expected_array
}


test_NEUBERGER_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="NEUBERGER_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "KL_DIAGONAL_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "SCALING_FACTOR")

    assert_arrays_equal "$tested_array" expected_array
}


test_NEUBERGER_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="NEUBERGER_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "KL_DIAGONAL_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "SCALING_FACTOR" "SOLVER_EPSILON" \
            "SOLVER_MAX_ITERATIONS")

    assert_arrays_equal "$tested_array" expected_array
}


test_ZOLOTAREV_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="ZOLOTAREV_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "ZOLOTAREV_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DEFLATION_LANCZOS_MAX_VECTORS" \
            "DEFLATION_K" "DELTA_MIN" "DELTA_MAX")

    assert_arrays_equal "$tested_array" expected_array
}


test_ZOLOTAREV_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY() {

    local tested_array="ZOLOTAREV_INVERT_ITERABLE_PARAMETERS_NAMES_ARRAY"
    local expected_array=("GAUGE_LINKS_CONFIGURATION_LABEL" "NUMBER_OF_VECTORS"\
            "APE_ITERATIONS" "APE_ALPHA" "CLOVER_TERM_COEFFICIENT" "BARE_MASS" \
            "RHO_VALUE" "ZOLOTAREV_ORDER" "SOLVER_INNER_EPSILON" \
            "SOLVER_INNER_MAX_ITERATIONS" "LANCZOS_EPSILON" \
            "LANCZOS_MAX_ITERATIONS" "DEFLATION_LANCZOS_MAX_VECTORS" \
            "DEFLATION_K" "DELTA_MIN" "DELTA_MAX" "SOLVER_EPSILON" \
            "SOLVER_MAX_ITERATIONS" "PRECONDITIONER_EPSILON" \
            "PRECONDITIONER_MSCG_EPSILON" "PRECONDITIONER_MAX_ITERATIONS" \
            "NUMBER_OF_SPINORS")

    assert_arrays_equal "$tested_array" expected_array
}


unittest $unittest_option

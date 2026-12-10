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

# CUSTOM FUNCTIONS UNIT TESTS

test_replace_string_in_file_placeholder_substring() {
    # A placeholder that is a substring of a longer one ("_SCALING_FACTOR_"
    # inside "_PRECONDITIONER_SCALING_FACTOR_") must leave the longer one
    # intact, in whichever order the two are replaced.
    local temp_file
    temp_file=$(mktemp) || return 1
    local expected_content=$'Scaling factor = 2.0;\nPreconditioner scaling factor = 0.5;'
    local result=0

    for order in "short_first" "long_first"; do
        printf '%s\n%s\n' "Scaling factor = _SCALING_FACTOR_;" \
            "Preconditioner scaling factor = _PRECONDITIONER_SCALING_FACTOR_;" \
                                                                > "$temp_file"
        if [ "$order" == "short_first" ]; then
            replace_string_in_file "$temp_file" "_SCALING_FACTOR_" "2.0"
            replace_string_in_file "$temp_file" \
                                    "_PRECONDITIONER_SCALING_FACTOR_" "0.5"
        else
            replace_string_in_file "$temp_file" \
                                    "_PRECONDITIONER_SCALING_FACTOR_" "0.5"
            replace_string_in_file "$temp_file" "_SCALING_FACTOR_" "2.0"
        fi

        if [ "$(cat "$temp_file")" != "$expected_content" ]; then
            echo "ERROR: Order '${order}' gave: '$(cat "$temp_file")'."
            result=1
        fi
    done

    rm -f "$temp_file"
    return $result
}


unittest $unittest_option


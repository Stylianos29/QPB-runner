#!/bin/bash -l


################################################################################
# auxiliary.sh
#
# Description:
# This script is part of the "multiple_runs" project and contains a collection 
# of custom BASH functions that are not unit-tested due to their complexity 
# within the BASH context. These functions are primarily used to handle logging, 
# error handling, and file/directory validation in the project.
#
# Purpose:
# - This script serves as a library of auxiliary functions used by various 
#   scripts in the "multiple_runs" project.
# - These functions have been separated into this file for organizational 
#   clarity, ensuring that utility functions are grouped together and easy 
#   to locate when needed.
# - Unlike other library scripts in the project, the functions in this script 
#   are not unit-tested due to the challenging nature of testing such functions 
#   in a BASH environment.
#
# Usage:
# - Source this script in other BASH scripts within the "multiple_runs" project 
#   to access the defined custom functions.
# - Example: source /path/to/library/auxiliary.sh
#
# Note:
# - For unit-tested functions, refer to other library scripts in the "library" 
#   directory.
################################################################################


# MULTIPLE SOURCING GUARD

# Prevent multiple sourcing of this script by exiting if AUXILIARY_SH_INCLUDED
# is already set. Otherwise, set AUXILIARY_SH_INCLUDED to mark it as sourced.
[[ -n "${AUXILIARY_SH_INCLUDED}" ]] && return
AUXILIARY_SH_INCLUDED=1

# SOURCE DEPENDENCIES

LIBRARY_SCRIPTS_DIRECTORY_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Source all custom functions scripts from "QPB-runner/library" using a
# loop avoiding this way name-specific sourcing and thus potential typos
for library_script in "$LIBRARY_SCRIPTS_DIRECTORY_PATH";
do
    # Check if the current file in the loop is a regular file
    if [ -f "$library_script" ]; then
        source "$library_script"
    fi
done
unset LIBRARY_SCRIPTS_DIRECTORY_PATH

# FUNCTIONS DEFINITIONS

exclude_elements_from_array()
{
:   '
    Function: exclude_elements_from_array
    Description: Returns a new array with elements excluded based on the 
    provided indices array. The original main array remains unmodified.

    Parameters:
    - main_array_name (string): The name of the array from which elements will 
      be excluded. This array is passed by name.
    - indices_array_name (string): The name of the array containing the indices 
      of elements to be excluded. This array is passed by name, and each index 
      must be a non-negative integer corresponding to a valid index in the 
      main array.

    Returns:
    - A new array with the specified elements removed.

    Usage Example:
    MAIN_ARRAY=("apple" "banana" "cherry" "date")
    INDICES_TO_REMOVE=(1 3)
    reduced_array=$(exclude_elements_from_array MAIN_ARRAY INDICES_TO_REMOVE)
    echo "${reduced_array[@]}"  # Output: "apple cherry"

    Notes:
    - The function does not modify the original main array. Instead, it returns 
      a new array with the specified elements excluded.
    - Indices must be valid non-negative integers, and they must refer to valid 
      positions in the main array.
    - The function sorts indices in descending order to avoid shifting issues 
      during removal.
    '

    local main_array_name="$1"         # Name of the main array
    local indices_array_name="$2"      # Name of the indices array
    local -n main_array="$main_array_name"   # Reference to the main array
    local -n indices_array="$indices_array_name" # Reference to the indices array
    local result_array=()              # New array to store the reduced elements

    # Sort the indices array in descending order to avoid shifting issues
    mapfile -t indices_array < <(for i in "${indices_array[@]}"; do echo "$i"; done | sort -rn)

    # Create a copy of the main array
    result_array=("${main_array[@]}")

    # Remove elements at the specified indices
    for index in "${indices_array[@]}"; do
        if (( index >= 0 && index < ${#main_array[@]} )); then
            unset "result_array[$index]"
        else
            echo "Error: Index '$index' is out of range for array '$main_array_name'."
            return 1
        fi
    done

    # Compact the array to remove gaps created by 'unset'
    result_array=("${result_array[@]}")

    # Print the resulting array with excluded elements
    echo "${result_array[@]}"
    
    return 0
}


exclude_elements_from_modifiable_parameters_list_by_index()
{
:   '
    Function to construct a subarray by excluding specified indices from the
     global array MODIFIABLE_PARAMETERS_LIST.
    This function takes a space-separated list of indices as its argument. It 
    iterates over the global array MODIFIABLE_PARAMETERS_LIST and constructs a
     new subarray that excludes the elements at the specified indices.
    Parameters:
      $1 - A space-separated list of indices to exclude.
    Returns:
      The subarray with the specified elements removed, printed as a 
      space-separated string.
    Usage - Example:
      indices_to_exclude="1 3"
      exclude_indices_from_modifiable_parameters_list "${indices_to_exclude[@]}"
    Notes:
      - This function assumes that the global array MODIFIABLE_PARAMETERS_LIST 
      is already defined.
      - The indices in the list to exclude should be valid indices of the global
       array MODIFIABLE_PARAMETERS_LIST.
      - The function uses string comparison to ensure accurate matching of 
      indices.
    '

    local indices_to_be_excluded_list=("$@")
    local modifiable_parameters_sublist=()

    for index in "${!MODIFIABLE_PARAMETERS_LIST[@]}"; do
        # Spaces are necessary around $i in " $i " ensure that the index is 
        # matched exactly, preventing partial matches with other indices.
        if [[ ! " ${indices_to_be_excluded_list[@]} " =~ " ${index} " ]]; then
            modifiable_parameters_sublist+=(\
                                        "${MODIFIABLE_PARAMETERS_LIST[$index]}")
        fi
    done

    echo "${modifiable_parameters_sublist[@]}"
}


compare_no_common_elements()
{
    local -n array1="$1"    # First array (non-negative integers)
    local -n array2="$2"    # Second array (non-negative integers)

    local -A elements_seen  # Associative array to track elements
    local common_elements=() # Array to store common elements

    # Mark all elements in array1
    for elem in "${array1[@]}"; do
        elements_seen[$elem]=1
    done

    # Check for common elements in array2
    for elem in "${array2[@]}"; do
        if [[ -n "${elements_seen[$elem]}" ]]; then
            common_elements+=("$elem")  # Add common element to list
        fi
    done

    # If common elements were found, print an error
    if [ ${#common_elements[@]} -gt 0 ]; then
        error_message="No varying parameters values can be printed as constant."
        termination_output "${error_message}" "${SCRIPT_TERMINATION_MESSAGE}"
        return 1
    fi

    return 0
}


modify_decimal_format() {
    local input_string="$1"
    local modified_string="${input_string//./p}"
    echo "$modified_string"
}


modify_decimal_format_old() {
:   '
    Function to check if a value contains a decimal number and modify its format.
    Parameters:
        $1 - The string to be checked and modified
    Returns:
        Modified string with the decimal point in the number replaced by "p" 
        if a decimal number is found in the string.
    Usage:
        parameter_value=$(modify_decimal_format "$parameter_value")
    Explanation:
        - This function searches for a decimal number in the input string.
        - If found, it replaces the decimal point in the number with "p".
        - If no decimal number is found, the function returns the original string.
    '

    local value="$1"

    # Use regex to match a decimal number in the string and replace only the decimal point
    echo "$value" | sed -E 's/([0-9]+)\.([0-9]+)/\1p\2/'
}


modify_decimal_format_old_old()
{
:   '
    Function to check if a value is a decimal number and modify its format.
    Parameters:
        $1 - The value to be checked and modified
    Returns:
        Modified value with the decimal point replaced by "p" if it is a decimal
         number, otherwise returns the original value.
    Usage:
        parameter_value=$(modify_decimal_format "$parameter_value")
    Explanation:
        - This function takes one argument and checks if it is a decimal number.
        - A decimal number is defined as an optional minus sign, followed by 
          one or more digits, followed optionally by a decimal point and one 
          or more digits.
        - If the value matches the pattern, the function replaces the decimal 
          point with the letter "p".
        - If the value does not match the pattern, the function returns the 
          original value unchanged.
    '

    local value="$1"

    if [[ $value =~ ^-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?$ ]]; then
        echo "${value//./p}"
    else
        echo "$value"
    fi
}


trim_whitespace()
{
:   '
    Function: trim_whitespace

    Description:
    Trims leading and trailing whitespace from a given string. This function 
    is useful for cleaning up strings that may have extra spaces at the 
    beginning or end, which can interfere with string comparisons and other 
    operations.

    Parameters:
    1. var: The input string that needs to be trimmed of leading and trailing 
    whitespace.

    Output:
    Prints the trimmed string without leading or trailing whitespace.

    Usage:
    trimmed_string=$(trim_whitespace "  example string  ")

    Example:
    input_string="   some text with spaces   "
    trimmed_string=$(trim_whitespace "$input_string")
    # trimmed_string now contains "some text with spaces"

    Notes:
    - This function uses Bash string manipulation techniques to remove 
    whitespace.
    - The function does not modify the original string but outputs the trimmed 
    result.
    '

    local var="$*"
    
    # Remove leading and trailing whitespace
    var="${var#"${var%%[![:space:]]*}"}"
    var="${var%"${var##*[![:space:]]}"}"
    
    echo -n "$var"
}


find_index()
{
:   '
    Function: find_index
    This function searches for an element in a given array and returns the 
    index of the first occurrence of that element.

    Parameters:
    - element (string): The element to search for in the array.
    - array (array): The array in which to search for the element. The array 
      should be passed as individual arguments.

    Returns:
    - If the element is found, the function prints the index of the first 
      occurrence of the element and returns 0.
    - If the element is not found, the function prints -1 and returns 1.

    Usage:
    find_index element "${array[@]}"

    Example:
    my_array=("apple" "banana" "cherry" "date")
    element_to_find="cherry"
    index=$(find_index "$element_to_find" "${my_array[@]}")

    if [[ $index -ne -1 ]]; then
        echo "Element '$element_to_find' found at index $index."
    else
        echo "Element '$element_to_find' not found in the array."
    fi

    Notes:
    - This function uses a loop to iterate through the array and compare each 
      element with the target element.
    - The function prints the index of the first match found and returns 0.
    - If no match is found, the function prints -1 and returns 1.
    '
    
    local element="$1"
    shift
    local array=("$@")

    for i in "${!array[@]}"; do
        if [[ "${array[$i]}" == "$element" ]]; then
            echo "$i"
            return 0
        fi
    done

    echo "-1"  # Return -1 if the element is not found
    return 1
}


# Not unit-tested yetf
################################################################################

range_of_gauge_configurations_file_paths_generator() {
:   '
    Function: range_of_gauge_configurations_file_paths_generator

    Description:
    Generates the configuration labels of a range of gauge links configuration
    files, selected by their 1-based positions in the alphabetically sorted
    listing of the "GAUGE_LINKS_CONFIGURATIONS_DIRECTORY" directory.
    
    Usage: range_of_gauge_configurations_file_paths_generator <start> <end> <step>
    Arguments:
    * start: The starting position (1-based) of the range.
    * end: The ending position (1-based) of the range, inclusive.
    * step: The step between positions (positive or negative, not zero).
    Output:
    The configuration labels of the selected files, separated by spaces.
    Notes:
    - The upper bound of the range (end for a positive step, start for a
        negative one) is clamped to the number of files in the directory, with
        a warning, so that e.g. "[1 20 1]" with 12 files selects positions
        1 to 12.
    - It is an error, reported through "termination_output" with a return
        value of 1 and no output, if: the step is zero; any argument is not an
        integer; the lower bound is below 1 or beyond the number of files; the
        step points away from the end; the directory has no files; or a
        selected file yields no configuration label.
    - The directory is specified by the global variable 
        "GAUGE_LINKS_CONFIGURATIONS_DIRECTORY".
    '

    local start="$1"
    local end="$2"
    local step="$3"
    local error_message

    # Check that all three arguments are integers
    if ! is_integer "$start" || ! is_integer "$end" || ! is_integer "$step"
    then
        error_message="Gauge links configurations range '[$start $end $step]' "
        error_message+="must consist of integer positions."
        termination_output "$error_message"
        return 1
    fi

    # Check if step is zero
    if [ "$step" -eq 0 ]; then
        termination_output "Gauge links configurations range step cannot be "\
"zero."
        return 1
    fi

    # Check that the step points from start towards end
    if { [ "$step" -gt 0 ] && [ "$start" -gt "$end" ]; } \
                        || { [ "$step" -lt 0 ] && [ "$start" -lt "$end" ]; }; then
        error_message="Gauge links configurations range '[$start $end $step]' "
        error_message+="is empty: its step points away from its end."
        termination_output "$error_message"
        return 1
    fi

    # Use the global directory variable
    local directory="$GAUGE_LINKS_CONFIGURATIONS_DIRECTORY"

    # Get the list of files in the directory (empty if there are none)
    local files=()
    local entry
    for entry in "$directory"/*; do
        [ -e "$entry" ] && files+=("$entry")
    done
    local num_files=${#files[@]}
    if [ "$num_files" -eq 0 ]; then
        termination_output "No files found in the gauge links configurations "\
"directory '$directory'."
        return 1
    fi

    # The lower and upper bounds of the range, whatever the step direction
    local lower=$(( start < end ? start : end ))
    local upper=$(( start > end ? start : end ))

    # The lower bound must select an existing file
    if [ "$lower" -lt 1 ] || [ "$lower" -gt "$num_files" ]; then
        error_message="Gauge links configurations range '[$start $end $step]' "
        error_message+="selects no files: its positions must start between 1 "
        error_message+="and the number of files, $num_files."
        termination_output "$error_message"
        return 1
    fi

    # Clamp the upper bound to the number of files, with a warning
    if [ "$upper" -gt "$num_files" ]; then
        local warning_message="Gauge links configurations range "
        warning_message+="'[$start $end $step]' reaches position $upper, but "
        warning_message+="there are only $num_files files; positions up to "
        warning_message+="$num_files are used instead."
        echo "WARNING: $warning_message" >&2
        if [ -n "$LOG_FILE_PATH" ]; then
            log "WARNING" "$warning_message"
        fi
        if [ "$step" -gt 0 ]; then
            end="$num_files"
        else
            start="$num_files"
        fi
    fi

    local range=()
    local index label

    # Generate the range of configuration labels
    for ((index = start - 1; \
        (step > 0 && index <= end - 1) || (step < 0 && index >= end - 1); \
                                                        index += step)); do
        label=$(extract_configuration_label_from_file "${files[index]}") \
                                                                    || return 1
        range+=("$label")
    done

    # Print the range of configuration labels
    echo "${range[@]}"
}


constant_parameters_update() {
:   '
    Function: constant_parameters_update
    Description: Updates constants with new values based on input data. The 
    array of updated constants is passed by name.

    Parameters:
    - list_of_updated_constant_values_name (string): The name of the array
      containing key-value pairs in the format "KEY=VALUE". These pairs
      represent constants and their updated values.

    Returns: None

    This function reads a list of updated constants from the array passed by
    name. Each item in the array is expected to be a string in the format
    "KEY=VALUE", where KEY is the name of the constant to be updated and VALUE
    is its new value. The function splits each item into KEY and VALUE using
    the '=' delimiter and updates the corresponding constant using indirect
    reference with `eval`.

    It also ensures that only one of the variables 'BARE_MASS' and 
    'KAPPA_VALUE' is updated at a time. If both are passed for update, the 
    function returns an error message and stops execution.

    Usage Example:
    # Define an array of constants to update
    LIST_OF_UPDATED_CONSTANT_VALUES=( 
        "NUMBER_OF_CHEBYSHEV_TERMS=3"
        "RHO_VALUE=0.3"
        "BARE_MASS=1.2"
    )
    # Call the function to update constants
    constant_parameters_update LIST_OF_UPDATED_CONSTANT_VALUES

    Notes:
    - An updated "GAUGE_LINKS_CONFIGURATION_LABEL" is only assigned here; it
      is matched to its configuration file, and checked, by the caller.
    - Indirect referencing is used with `eval` to dynamically update constants.
    - Simultaneous updating of "BARE_MASS" and "KAPPA_VALUE" is not allowed.
      If both are present in the updates, the function prints an error and 
      exits early.
    '

    local list_of_updated_constant_values_name="$1" # Name of the array
    # Array reference
    local -n list_of_updated_constant_values="$list_of_updated_constant_values_name"

    # Track if either BARE_MASS or KAPPA_VALUE has been updated
    local bare_mass_updated=false
    local kappa_value_updated=false

    # Loop through updated constants
    for item in "${list_of_updated_constant_values[@]}"; do
        # Split the key-value pair
        IFS='=' read -r key value <<< "$item"
        
        eval "$key='$value'"

        # Check for BARE_MASS and KAPPA_VALUE updates
        if [[ "$key" == "BARE_MASS" ]]; then
            if [ "$kappa_value_updated" = true ]; then
                error_message="Cannot update both 'BARE_MASS' and "
                error_message+="'KAPPA_VALUE' at the same time."
                termination_output "${error_message}" \
                                "${script_termination_message}"
                return 1
            fi
            bare_mass_updated=true
            KAPPA_VALUE=$(calculate_kappa_value_from_bare_mass "$value")
        elif [[ "$key" == "KAPPA_VALUE" ]]; then
            if [ "$bare_mass_updated" = true ]; then
                error_message="Cannot update both 'BARE_MASS' and "
                error_message+="'KAPPA_VALUE' at the same time."
                termination_output "${error_message}" \
                                                "${script_termination_message}"
                return 1
            fi
            kappa_value_updated=true
            BARE_MASS=$(calculate_bare_mass_from_kappa_value "$value")
        fi

    done

    return 0
}


generate_parameter_range_of_values() {
:   '
    Function: generate_parameter_range_of_values

    Description:
    Generates the set of values of an iterable parameter from a range string
    "[start end step]", using the range generator function that the
    "MODIFIABLE_PARAMETERS_RANGE_OF_VALUES_GENERATORS_DICTIONARY" assigns to
    that parameter.

    Parameters:
    1. parameter_name: The name of the iterable parameter, e.g. "BARE_MASS".
    2. range_string: The range, in the format "[start end step]", as checked
        by "is_range_string".

    Output:
    The generated values, separated by spaces.

    Returns:
    0 on success. 1, with no output, if the parameter has no range generator or
    the generator fails; the error is reported through "termination_output",
    by the generator itself where it does so.

    Example:
    values=$(generate_parameter_range_of_values "BARE_MASS" "[0.1 0.3 0.1]")
    # values is "0.1 0.2 0.3"
    '

    local parameter_name="$1"
    local range_string="$2"

    local generator="${MODIFIABLE_PARAMETERS_RANGE_OF_VALUES_GENERATORS_DICTIONARY[$parameter_name]}"
    if [ -z "$generator" ]; then
        termination_output "No range of values generator is defined for "\
"'${parameter_name}'; pass an explicit set of values instead."
        return 1
    fi

    # Strip the square brackets and split into start, end, and step
    local start end step
    read -r start end step <<< "${range_string//[\[\]]/}"

    local output
    output=$("$generator" "$start" "$end" "$step") || return 1

    # Normalize the whitespace between the values
    echo $output
}


general_range_of_values_generator() {
:   '
    Function to construct a range of values (integer or float) given a start, 
    end, and step.
    Usage: general_range_of_values_generator $start $end $step
    Arguments:
        * start: The starting value of the range (integer or float).
        * end: The ending value of the range (integer or float).
        * step: The increment (positive or negative) between consecutive values 
        in the range (integer or float).
    Output:
        A space-separated string of values representing the range from start 
        to end, inclusive, incremented by step. If step is zero, the function 
        prints an error message and returns 1.
    Example:
        range=$(general_range_of_values_generator 1 10 2)
        This sets range to "1 3 5 7 9".
    Notes:
        - The function handles both positive and negative steps.
        - If start is less than or equal to end, the function generates an 
        increasing sequence.
        - If start is greater than or equal to end, the function generates a 
        decreasing sequence.
        - The function supports both integer and floating-point values, 
        including those in exponential form.
    '

    # Helper function
    trim_whitespace()
    {
    :   '
        Function: trim_whitespace

        Description:
        Trims leading and trailing whitespace from a given string. This function 
        is useful for cleaning up strings that may have extra spaces at the 
        beginning or end, which can interfere with string comparisons and other 
        operations.

        Parameters:
        1. var: The input string that needs to be trimmed of leading and trailing 
        whitespace.

        Output:
        Prints the trimmed string without leading or trailing whitespace.

        Usage:
        trimmed_string=$(trim_whitespace "  example string  ")

        Example:
        input_string="   some text with spaces   "
        trimmed_string=$(trim_whitespace "$input_string")
        # trimmed_string now contains "some text with spaces"

        Notes:
        - This function uses Bash string manipulation techniques to remove 
        whitespace.
        - The function does not modify the original string but outputs the trimmed 
        result.
        '

      local var="$*"
      
      # Remove leading and trailing whitespace
      var="${var#"${var%%[![:space:]]*}"}"
      var="${var%"${var##*[![:space:]]}"}"
      
      echo -n "$var"
    }

    local start="$1"
    local end="$2"
    local step="$3"

    local range=()
    local is_exponential=FALSE

    if awk -v step="$step" 'BEGIN { exit !(step + 0 == 0) }'; then
        termination_output "Range '[$start $end $step]' step cannot be zero."
        return 1
    fi

    # Check if any of the arguments are in exponential form
    if [[ "$start" == *[eE]* || "$end" == *[eE]* || "$step" == *[eE]* ]]; then
        is_exponential=TRUE

        # Convert exponential form to decimal format
        start=$(awk -v num="$start" 'BEGIN { printf "%.25f", num }')
        end=$(awk -v num="$end" 'BEGIN { printf "%.25f", num }')
        step=$(awk -v num="$step" 'BEGIN { printf "%.25f", num }')
    fi

    # Determine precision
    local precision
    if [ "$is_exponential" == FALSE ]; then
        # If not exponential, calculate precision based on step
        precision=$(echo "$step" | awk -F. '{ if (NF==1) print 0; else print length($2) }')
    else
        # For exponential form, use precision based on the smallest of start, end, and step
        # smallest_value=$(awk 'BEGIN { print ('"$start"' < '"end"' ? ('"$start"' < '"step"' ? '"start"' : '"step"') : ('"$end"' < '"step"' ? '"end"' : '"step"')) }')
        # precision=$(echo "$smallest_value" | awk -F. '{ if (NF==1) print 0; else print length($2) }')

        # For exponential form, use precision based on the smaller of start and end
        smallest_value=$(awk 'BEGIN { print ('"$start"' < '"end"' ? '"start"' : '"end"') }')
        precision=$(echo "$smallest_value" | awk -F. '{ if (NF==1) print 0; else print length($2) }')

    fi


    # Use awk to generate the range of values
    if [ "$is_exponential" == FALSE ]; then
        range=$(awk -v start="$start" -v \
                            end="$end" -v step="$step" -v precision="$precision" '
        BEGIN {
            format = "%." precision "f"
            # Count the steps instead of accumulating them: repeated floating
            # point additions overshoot the end, e.g. 0.1 + 0.1 + 0.1 > 0.3,
            # which would drop the end value of an inclusive range
            n = int((end - start) / step + 1e-9)
            for (k = 0; k <= n; k++) {
                printf format " ", start + k * step
            }
        }')

    else
    # for (i = start; (step > 1 ? i <= end : i >= end); i *= step) {
        range=$(awk -v start="$start" -v \
                            end="$end" -v step="$step" -v precision="$precision" '
        BEGIN {
            format = "%." precision "f"
            for (i = start; (start < end ? i <= end : i >= end); i *= step) {
                printf format " ", i
            }
        }')
    fi

    # Convert to exponential form if originally in exponential form
    if [ "$is_exponential" == TRUE ]; then
        range=$(echo "$range" | awk -v precision="$precision" '{
            for (i = 1; i <= NF; i++) {
                printf "%." precision "e ", $i
            }
        }')
    fi

    echo $(trim_whitespace "$range")
}


exponential_range_of_values_generator() {
    : '
    Function: exponential_range_of_values_generator

    Description:
      Generates a range of values in exponential form, based on integer exponents.
      Expects inputs in the form "1e{exponent}", with all exponents being integers.
      If the inputs deviate from this form, the function returns 1.

    Arguments:
      - start: Starting value in the form "1e{start_exponent}"
      - end: Ending value in the form "1e{end_exponent}"
      - step: Step value in the form "1e{step_exponent}"

    Output:
      A space-separated list of values in exponential notation (e.g., "1e-2 1e-4 1e-6"),
      representing the range from start to end, inclusive.

    Example:
      exponential_range_of_values_generator "1e1" "1e3" "1e1"
      Output: "1e+01 1e+02 1e+03"

    Returns:
      0 on success, 1 on failure, reported through "termination_output": an
      input not of the form "1e{exponent}", a zero step exponent, or a step
      exponent pointing away from the end.
    '

    # Helper function to validate and extract exponent from "1e{exponent}" form
    extract_exponent() {
        local value="$1"
        if [[ "$value" =~ ^1e(-?[0-9]+)$ ]]; then
            echo "${BASH_REMATCH[1]}"
        else
            return 1  # Invalid format
        fi
    }

    # Extract exponents or return 1 if any argument is invalid
    local start_exponent end_exponent step_exponent
    if ! start_exponent=$(extract_exponent "$1") \
            || ! end_exponent=$(extract_exponent "$2") \
            || ! step_exponent=$(extract_exponent "$3"); then
        termination_output "Exponential range '[$1 $2 $3]' must consist of "\
"values of the form '1e{integer}', e.g. '[1e-6 1e-10 1e-1]'."
        return 1
    fi

    # Without these checks the loops below would never end
    if (( step_exponent == 0 )); then
        termination_output "Exponential range '[$1 $2 $3]' step cannot be "\
"'1e0'."
        return 1
    fi
    if (( (end_exponent - start_exponent) * step_exponent < 0 )); then
        termination_output "Exponential range '[$1 $2 $3]' is empty: its step "\
"points away from its end."
        return 1
    fi

    # Generate range of values based on direction
    local range=()
    # The direction is set by the step, which the checks above have matched to
    # the order of start and end; deciding it by that order alone would loop
    # forever when start equals end and the step is negative
    if (( step_exponent > 0 )); then
        for (( exp=start_exponent; exp<=end_exponent; exp+=step_exponent )); do
            range+=("1e$exp")
        done
    else
        for (( exp=start_exponent; exp>=end_exponent; exp+=step_exponent )); do
            range+=("1e$exp")
        done
    fi

    # Output the range as a space-separated string
    echo "${range[@]}"
    return 0
}


# TO BE RETIRED
################################################################################

# TODO: What about a general integer numbers range function?
construct_number_of_Chebyshev_terms_range() {
:   '
    Function to construct a range of integer values given a start, end, and step
    Usage: construct_range $start $end $step
    Arguments:
        * start: The starting integer of the range.
        * end: The ending integer of the range.
        * step: The increment (positive or negative) between consecutive 
        integers in the range.
    Output:
        A space-separated string of integers representing the range from start 
        to end, inclusive, incremented by step. If step is zero, the function 
        prints an error message and returns 1.
    Example:
        range=$(construct_range 1 10 2)
        This sets range to "1 3 5 7 9".
    Notes:
        - The function handles both positive and negative steps.
        - If start is less than or equal to end, the function generates an 
        increasing sequence.
        - If start is greater than or equal to end, the function generates a 
        decreasing sequence.
    '
 
    local start="$1"
    local end="$2"
    local step="$3"
    local range=()

    if [ "$step" -eq 0 ]; then
        echo "Step cannot be zero."
        return 1
    fi

    if [ "$step" -gt 0 ]; then
        for ((i = start; i <= end; i += step)); do
            range+=("$i")
        done
    else
        for ((i = start; i >= end; i += step)); do
            range+=("$i")
        done
    fi

    echo "${range[@]}"
}


check_lattice_dimensions() {
:   '
    Function: check_lattice_dimensions
    This function checks if the given lattice dimensions match any value 
    in the predefined list of lattice dimensions.

    Parameters:
    - lattice_dimensions (string): The lattice dimensions to be checked, 
    passed as a single string.

    Global Variables:
    - LATTICE_DIMENSIONS_LIST: An array containing predefined lattice dimensions
       as strings.

    Usage:
    - Call this function with the lattice dimensions to check. Example:
      check_lattice_dimensions "24 12 12 12"

    Returns:
    - 0 if the lattice dimensions match any value in LATTICE_DIMENSIONS_LIST.
    - 1 if the lattice dimensions do not match any value in 
      LATTICE_DIMENSIONS_LIST.

    Output:
    - Echoes 0 if the lattice dimensions are found in the list.
    - Echoes 1 if the lattice dimensions are not found in the list.

    Example:
    LATTICE_DIMENSIONS_LIST=("24 12 12 12" "32 16 16 16" "40 20 20 20" 
    "48 24 24 24")
    check_lattice_dimensions "24 12 12 12"
    # Output: 0
    check_lattice_dimensions "30 15 15 15"
    # Output: 1

    Notes:
    - The function uses a for loop to iterate through the 
      LATTICE_DIMENSIONS_LIST and compares each element with the input 
      lattice dimensions.
    - If a match is found, it echoes 0 and returns 0.
    - If no match is found, it echoes 1 and returns 1.
    '
    local lattice_dimensions="$@"

    for listed_lattice_dimensions in "${LATTICE_DIMENSIONS_LIST[@]}"; do
        if [[ "$listed_lattice_dimensions" == "$lattice_dimensions" ]]; then
            echo 0
            return 0
        fi
    done

    echo 1
    return 1
}


# TODO: The output of this function is not that useful
lattice_dimensions_range_of_strings_generator() {
:   '
    Function: lattice_dimensions_range_of_strings_generator

    Description:
    This function generates a range of lattice dimension strings from the 
    LATTICE_DIMENSIONS_LIST array based on the specified start, end, and step 
    indices.

    Parameters:
    1. start: The starting index (0-based) of the range.
    2. end: The ending index (0-based) of the range.
    3. step: The step (increment) between consecutive indices.

    Output:
    An array of lattice dimension strings corresponding to the specified range 
    of indices, echoed as a space-separated string.

    Example Usage:
    range=$(lattice_dimensions_range_of_strings_generator 1 5 2)
    This sets range to "32 16 16 16 24 16 16 16 30 24 24 24".

    Notes:
    - The function checks if the step is zero and prints an error message if so.
    - The function ensures that the indices are within the valid range of 
      LATTICE_DIMENSIONS_LIST array.
    '

    local start="$1"
    local end="$2"
    local step="$3"
    local range=()

    # Check if step is zero
    if [ "$step" -eq 0 ]; then
        echo "Step cannot be zero."
        return 1
    fi

    # Validate indices
    local list_length="${#LATTICE_DIMENSIONS_LIST[@]}"
    if [ "$start" -lt 0 ] || [ "$end" -lt 0 ] || [ "$start" -ge "$list_length" ] || [ "$end" -ge "$list_length" ]; then
        echo "Indices are out of range."
        return 1
    fi

    # Generate the range of lattice dimension strings
    for ((i = start; (step > 0 ? i <= end : i >= end); i += step)); do
        range+=("${LATTICE_DIMENSIONS_LIST[$i]}")
    done

    # Echo the range as a space-separated string
    echo "${range[@]}"
}


parameter_range_of_values_generator_old() {
:   '
    Description:
    Generates a range of parameter values using the specified helper function.
    Assumes the validity of the range string format "[start end step]".

    Parameters:
    1. helper_function: The name of the function that generates the parameter 
    range.
    2. range_string: String specifying the range in the format 
    "[start end step]".

    Output:
    Prints the generated range of values as output from the helper function.

    Example:
    parameter_range_of_values_generator parameter_range_generator "[1 10 2]"
    '

    local helper_function="$1"
    local range_string="$2"

    # Remove square brackets from range_string and extract start, end, and step
    range_string="${range_string//[\[\]]/}"
    # Extract start, end, and step from the range_string
    IFS=' ' read -r start end step <<< "${range_string}"

    # Call the helper function with start, end, and step arguments
    output_array=($("$helper_function" "$start" "$end" "$step"))

    # Print each value in the output_array
    # printf '%s\n' "${output_array[@]}"
    echo "${output_array[@]}"
}


apply_gauge_shifts() {
:   '
    Function: apply_gauge_shifts

    Description:
    Replaces the "_GAUGE_SHIFTS_" placeholder inside a parameters file with the
    working gauge shifts value. If "GAUGE_SHIFTS" was set to "auto", the value
    is derived from the passed gauge links configuration label; otherwise the
    explicit value of "GAUGE_SHIFTS" is used as is.

    Parameters:
    1. parameters_file_full_path: Full path to the parameters file to fill.
    2. configuration_label: The gauge links configuration label of the run the
       parameters file corresponds to. Only used in the "auto" case.

    Global Variables:
    - GAUGE_SHIFTS: Either "auto" or an explicit "s_t s_x s_y s_z" value.
    - LATTICE_DIMENSIONS: Used by the derivation in the "auto" case.

    Returns:
    - 0 on success.
    - 1 if the shifts could not be derived or the replacement failed.

    Usage Example:
    apply_gauge_shifts "$TEMPLATE_PARAMETERS_FILE_FULL_PATH" "0024200"

    Notes:
    - This function is called from two places in "scan.sh": once on the
      template, for runs whose shifts are the same for every job, and once per
      job inside the loops, for runs in which the configuration label varies
      and the shifts are derived. Keeping the logic here ensures the two paths
      cannot drift apart.
    '

    local parameters_file_full_path="$1"
    local configuration_label="$2"

    local gauge_shifts_value="$GAUGE_SHIFTS"

    if [ "$gauge_shifts_value" == "auto" ]; then
        gauge_shifts_value=$(gauge_shifts_from_configuration_label \
                                                "$configuration_label") || {
            local error_message="Could not derive gauge shifts from "
            error_message+="configuration label '${configuration_label}'."
            termination_output "$error_message"
            return 1
            }
    fi

    replace_string_in_file "$parameters_file_full_path" "_GAUGE_SHIFTS_" \
                                                    "$gauge_shifts_value"
}

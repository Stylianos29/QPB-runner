#!/bin/bash

################################################################################
# update.sh - Script for updating a deployed invert solutions batch processing
# directory
#
# Description: Copies the latest "batch_process_invert_solutions.sh",
# "_params.ini_", and this "update.sh" script from QPB-runner into the
# directory this script is located in, and sets the default invert solutions
# directory of the copied "batch_process_invert_solutions.sh".
#
# Layout (standard, assumed as is):
# - This script is located in
#   "<main program>/mesons/batch_processing_invert_solutions/", e.g.
#   "~/qpb/mainprogs/overlap-kl-pfrac/mesons/batch_processing_invert_solutions/".
# - The invert runner of the same main program, set up by QPB-runner's
#   "setup.sh", is located in "<main program>/invert/runner/". Its "update.sh"
#   holds the "MAIN_SCRIPTS_DIRECTORY=" path of QPB-runner, from which the
#   latest files are copied.
#
# Usage:
# - First deployment: copy this whole directory from
#   "QPB-runner/main_scripts/batch_processing_invert_solutions/" to
#   "<main program>/mesons/", then run from there:
#       ./update.sh -p /path/to/invert_solutions
# - Later updates:
#       ./update.sh             (keeps the current default solutions directory)
#       ./update.sh -p <path>   (also sets a new default solutions directory)
# - To display usage information: ./update.sh -u
#
# Options:
# - -p, --path: The default invert solutions directory of the copied
#   "batch_process_invert_solutions.sh", that is its
#   "DEFAULT_INVERT_SOLUTIONS_DIRECTORY=" value. It is stored as an absolute
#   path and it does not need to exist yet. Without "-p", the value of the
#   currently deployed "batch_process_invert_solutions.sh" is kept, or else the
#   one of QPB-runner's original.
################################################################################


# Display usage information
show_usage() {
    echo "Usage: $0 [options]"
    echo "Options:"
    echo "  -p, --path      Set the default invert solutions directory of the"\
" copied 'batch_process_invert_solutions.sh'"
    echo "  -u, --usage     Show this usage information"
    exit 0
}

# Print an error message and exit
error_exit() {
    echo "ERROR: $1" >&2
    echo "Exiting..." >&2
    exit 1
}

# Parse command-line arguments
while [[ "$#" -gt 0 ]]; do
    case $1 in
        -p|--path)
            [ -n "$2" ] || error_exit "'$1' needs a path value."
            NEW_DEFAULT_INVERT_SOLUTIONS_DIRECTORY="$2"
            shift 2
            ;;
        -u|--usage)
            show_usage
            ;;
        *)
            echo "Unknown option: $1"
            show_usage
            ;;
    esac
done

# DESTINATION AND SOURCE DIRECTORIES

# The destination is the directory this script is located in
DESTINATION_DIRECTORY=$(dirname "$(realpath "$0")")

# QPB-runner's "main_scripts" directory, as recorded by "setup.sh" in the
# "update.sh" script of the invert runner of the same main program
INVERT_RUNNER_UPDATE_SCRIPT="${DESTINATION_DIRECTORY}/../../invert/runner/update.sh"
[ -f "$INVERT_RUNNER_UPDATE_SCRIPT" ] || error_exit "Cannot find the invert "\
"runner's '$(realpath -m "$INVERT_RUNNER_UPDATE_SCRIPT")'. This script must be "\
"run from '<main program>/mesons/batch_processing_invert_solutions/', with the "\
"invert runner of the same main program set up in "\
"'<main program>/invert/runner/'."
MAIN_SCRIPTS_DIRECTORY=$(sed -n \
    's/^MAIN_SCRIPTS_DIRECTORY="\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' \
                                    "$INVERT_RUNNER_UPDATE_SCRIPT" | head -n 1)
[ -n "$MAIN_SCRIPTS_DIRECTORY" ] || error_exit "No 'MAIN_SCRIPTS_DIRECTORY=' "\
"path set in '$(realpath "$INVERT_RUNNER_UPDATE_SCRIPT")'."

SOURCE_DIRECTORY="${MAIN_SCRIPTS_DIRECTORY}/batch_processing_invert_solutions"
[ -d "$SOURCE_DIRECTORY" ] || error_exit "QPB-runner directory "\
"'$SOURCE_DIRECTORY' does not exist."
SOURCE_DIRECTORY=$(realpath "$SOURCE_DIRECTORY")
[ "$SOURCE_DIRECTORY" != "$DESTINATION_DIRECTORY" ] || error_exit "This is "\
"QPB-runner's original directory; run the deployed copy instead."

BATCH_SCRIPT_NAME="batch_process_invert_solutions.sh"
FILES_TO_COPY=("$BATCH_SCRIPT_NAME" "_params.ini_" "update.sh")
for file in "${FILES_TO_COPY[@]}"; do
    [ -f "${SOURCE_DIRECTORY}/${file}" ] || error_exit "Original "\
"'${SOURCE_DIRECTORY}/${file}' file cannot be located."
done

# DEFAULT INVERT SOLUTIONS DIRECTORY

# Value of the "DEFAULT_INVERT_SOLUTIONS_DIRECTORY=" line, as written in the
# script (right-hand side kept verbatim, e.g. with "${HOME}" unexpanded)
DEFAULT_LINE_PATTERN='^DEFAULT_INVERT_SOLUTIONS_DIRECTORY='
if [ -n "$NEW_DEFAULT_INVERT_SOLUTIONS_DIRECTORY" ]; then
    # Store as an absolute path, quoted for safe use in the script
    absolute_path=$(realpath -m "$NEW_DEFAULT_INVERT_SOLUTIONS_DIRECTORY")
    default_value=$(printf '%q' "$absolute_path")
    default_source="'-p' option"
    if [ ! -d "$absolute_path" ]; then
        echo "WARNING: Invert solutions directory '$absolute_path' does not"\
" exist yet."
    fi
elif [ -f "${DESTINATION_DIRECTORY}/${BATCH_SCRIPT_NAME}" ]; then
    # Keep the value of the currently deployed script
    default_value=$(grep -m 1 "$DEFAULT_LINE_PATTERN" \
                "${DESTINATION_DIRECTORY}/${BATCH_SCRIPT_NAME}")
    default_value="${default_value#*=}"
    default_source="currently deployed '$BATCH_SCRIPT_NAME'"
    if [ -z "$default_value" ]; then
        # A deployed script predating the "DEFAULT_..." line: take its default
        # assignment, the one inside 'if [ -z "$INVERT_SOLUTIONS_DIRECTORY" ]'
        default_value=$(grep -E '^[[:space:]]+INVERT_SOLUTIONS_DIRECTORY=' \
                "${DESTINATION_DIRECTORY}/${BATCH_SCRIPT_NAME}" \
                                        | grep -v '="\$2"' | head -n 1)
        default_value="${default_value#*=}"
    fi
fi
if [ -z "$default_value" ]; then
    default_value=$(grep -m 1 "$DEFAULT_LINE_PATTERN" \
                                "${SOURCE_DIRECTORY}/${BATCH_SCRIPT_NAME}")
    default_value="${default_value#*=}"
    default_source="QPB-runner's original '$BATCH_SCRIPT_NAME'"
    echo "WARNING: No default invert solutions directory was set; QPB-runner's"\
" default $default_value is used. Pass '-p <path>' to set one."
fi

# COPY THE LATEST FILES

# NOTE: Each file is first copied to a temporary file in the destination
# directory and then renamed over the old one. The rename keeps this running
# "update.sh" intact while its replacement is put in place.
WARNING_MESSAGE="\n#=======================================================================\
\n# This script is auto-generated by \"update.sh\" and should not be modified\
\n# manually: it is overwritten by the next update.\
\n#=======================================================================\n"
for file in "${FILES_TO_COPY[@]}"; do
    temporary_file=$(mktemp "${DESTINATION_DIRECTORY}/.${file}.XXXXXX") \
        || error_exit "Could not create a temporary file in "\
"'$DESTINATION_DIRECTORY'."
    if [[ "$file" == *.sh ]]; then
        # Copy, inserting the auto-generated warning right after the shebang
        {
            head -n 1 "${SOURCE_DIRECTORY}/${file}"
            printf '%b' "$WARNING_MESSAGE"
            tail -n +2 "${SOURCE_DIRECTORY}/${file}"
        } > "$temporary_file" \
            || { rm -f "$temporary_file"; error_exit "Copying '$file' failed."; }
        chmod 755 "$temporary_file"
    else
        cp "${SOURCE_DIRECTORY}/${file}" "$temporary_file" \
            || { rm -f "$temporary_file"; error_exit "Copying '$file' failed."; }
        chmod 644 "$temporary_file"
    fi

    if [ "$file" == "$BATCH_SCRIPT_NAME" ]; then
        # Set the default invert solutions directory; the "|" delimiter and the
        # escaping of "\", "&", and "|" keep any path intact
        escaped_value=$(printf '%s' "$default_value" | sed 's/[\\&|]/\\&/g')
        sed -i "s|${DEFAULT_LINE_PATTERN}.*|DEFAULT_INVERT_SOLUTIONS_DIRECTORY=\
${escaped_value}|" "$temporary_file" \
            || { rm -f "$temporary_file"; error_exit "Setting the default "\
"invert solutions directory failed."; }
    fi

    mv -f "$temporary_file" "${DESTINATION_DIRECTORY}/${file}" \
        || { rm -f "$temporary_file"; error_exit "Replacing '$file' failed."; }
    echo "Updated '$file'."
done

echo "Default invert solutions directory: $default_value (from the "\
"$default_source)."
echo "Update of '$DESTINATION_DIRECTORY' from '$SOURCE_DIRECTORY' complete!"

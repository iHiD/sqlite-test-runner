#!/usr/bin/env sh

# Synopsis:
# Run the program that bin/build-program.sh prepared, once, connected to a caller
# on the other end of two named pipes.

# Arguments:
# $1: path to the program's directory

# Environment:
# INTEROP_CALLS: path of the pipe that takes the program's calls
# INTEROP_REPLIES: path of the pipe that the replies come back on
# The program's library uses both. This script only passes them on.

# Output:
# The program's output, error output and exit code are those of sqlite3,
# which stops at the first statement that fails.

# SQL has no statement that ends the sqlite3 shell. To end the run early with an exit
# code of its choice, the program's library writes the code to .build/exit-code and
# makes the running statement fail. This script then exits with that code, and
# leaves the message of that failure out of the error output.

# Example:
# INTEROP_CALLS=calls INTEROP_REPLIES=replies ./bin/run-program.sh path/to/program

if [ "$#" -ne 1 ]; then
    echo "usage: ./bin/run-program.sh path/to/program" >&2
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\n' >&9
fi

cd "$1" || exit 1

if [ ! -f .build/main.sql ]; then
    echo "The program hasn't been built. Run bin/build-program.sh first." >&2
    exit 1
fi

if [ -e .build/exit-code ]; then
    rm .build/exit-code
fi

# The program's error output goes through awk, and its output goes straight to this script's.
{
    {
        sqlite3 -bail < .build/main.sql 2>&1 >&3 3>&-
        echo "$?" > .build/sqlite-exit-code
    } | awk '
        /: EDITOR returned non-zero$/ && (getline code < ".build/exit-code") > 0 { next }
        { print; fflush() }
    ' >&2 3>&-
} 3>&1

if [ -e .build/exit-code ]; then
    exit "$(cat .build/exit-code)"
fi
exit "$(cat .build/sqlite-exit-code)"

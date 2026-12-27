#!/usr/bin/env sh

# Synopsis:
# Prepare a program once, and leave the file that bin/run-program.sh runs.

# Arguments:
# $1: path to the program's directory, which holds main.sql

# Output:
# Writes the file to run to <program-dir>/.build/main.sql.

# Example:
# ./bin/build-program.sh path/to/program

if [ "$#" -ne 1 ]; then
    echo "usage: ./bin/build-program.sh path/to/program" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\n' > "${INTEROP_CALLS}"
fi

cd "$1" || exit 1

if [ ! -f main.sql ]; then
    echo "The program's directory has no main.sql." >&2
    exit 1
fi

mkdir -p .build

# The caller's library can rewrite the program, for example to give each call its line number.
# With no preprocess.awk, the program runs as it was written.
if [ -f preprocess.awk ] && awk -f preprocess.awk main.sql > .build/rewritten.sql; then
    mv .build/rewritten.sql .build/main.sql
else
    cp main.sql .build/main.sql
fi

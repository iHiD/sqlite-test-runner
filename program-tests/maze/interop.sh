# SQL can't open a file, and the sqlite3 shell has one function that runs a command: edit(text, command).
# It writes the text to a file, runs the command with the file's name, and gives back what the file then holds.
# The build writes each call to one of the library's functions as an edit() that runs this file, as
#   sh interop.sh <file>
# The file holds the function's name, the line of the call and the arguments, with tabs between them.

# Sends the call in a file to the caller and leaves the reply's value in the file.
# It stops the program if the caller replies with an error, or says the scenario is complete.
exec_interop() {
    if [ -z "$INTEROP_CALLS" ] || [ -z "$INTEROP_REPLIES" ]; then
        echo "INTEROP_CALLS and INTEROP_REPLIES must name the two pipes." >&2
        exit 1
    fi

    IFS= read -r call < "$1"
    # The caller holds both pipes open for the whole run, so opening one for each call loses nothing.
    printf '%s\n' "$call" > "$INTEROP_CALLS"
    IFS= read -r reply < "$INTEROP_REPLIES"

    case $reply in
        ok) : > "$1" ;;
        "ok	"*) printf '%s' "${reply#ok	}" > "$1" ;;
        done | "done	"*) stop 0 ;;
        *) stop 1 ;;
    esac
}

# SQL has no statement that ends the sqlite3 shell.
# So this leaves the exit code for the test runner's bin/run-program.sh, and fails.
# That makes edit() fail, and the shell stops at the first statement that fails.
stop() {
    echo "$1" > .build/exit-code
    exit 1
}

exec_interop "$1"

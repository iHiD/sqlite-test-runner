#!/usr/bin/env sh

# Synopsis:
# Test bin/build-program.sh and bin/run-program.sh.
# A helper stands in for the caller: it holds the two named pipes, records each
# call the program makes and answers it with the next reply the test chose.

# Example:
# ./bin/run-program-tests.sh

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
exit_code=0
tab=$(printf '\t')
launched="@launched${tab}tests.results_per_test${tab}tests.task_ids${tab}programs.stdout"

# $1: name of the test, $2: main.sql, $3: the replies, one for each line
run_program() {
    dir="${work}/$1"
    mkdir -p "${dir}"
    cp "${root}/program-tests/maze/interop.sh" "${root}/program-tests/maze/preprocess.awk" \
        "${root}/program-tests/maze/maze.sql" "${dir}"
    printf '%s\n' "$2" > "${dir}/main.sql"
    printf '%s\n' "$3" > "${dir}/replies.txt"
    : > "${dir}/calls.txt"
    mkfifo "${dir}/calls" "${dir}/replies"

    "${root}/bin/build-program.sh" "${dir}" || return

    (
        exec 3<> "${dir}/calls" 4<> "${dir}/replies"
        while IFS= read -r reply; do
            # An event such as @launched gets no reply, so the reply goes to the next call.
            while IFS= read -r call <&3; do
                printf '%s\n' "${call}" >> "${dir}/calls.txt"
                case "${call}" in @*) ;; *) break ;; esac
            done
            printf '%s\n' "${reply}" >&4
        done < "${dir}/replies.txt"
        # A reply that nobody has read yet is lost if both ends of its pipe close.
        sleep 10
    ) &
    caller=$!

    INTEROP_CALLS="${dir}/calls" INTEROP_REPLIES="${dir}/replies" \
        "${root}/bin/run-program.sh" "${dir}" > "${dir}/stdout.txt" 2> "${dir}/stderr.txt"
    echo "$?" > "${dir}/exit.txt"

    kill "${caller}" 2> /dev/null
    wait "${caller}" 2> /dev/null
}

# $1: name of the test, $2: file, $3: what it should hold
check() {
    if [ "$(cat "${work}/$1/$2")" = "$3" ]; then
        echo "ok: $1: $2"
    else
        echo "FAILED: $1: $2"
        echo "expected:"
        echo "$3"
        echo "got:"
        cat "${work}/$1/$2"
        exit_code=1
    fi
}

run_program complete "$(cat "${root}/program-tests/maze/main.sql")" "ok
ok
ok
ok${tab}true
ok
ok${tab}false
ok
ok${tab}true
done"
check complete calls.txt "${launched}
move${tab}1
move${tab}4
move${tab}4
can_move${tab}10
move${tab}10
can_move${tab}10
turn_left${tab}11
can_move${tab}10
move${tab}10"
check complete stdout.txt "
hello"
check complete stderr.txt ""
check complete exit.txt "0"

run_program refused "SELECT move();
SELECT
    move();
SELECT 'never printed';" "ok
error${tab}There is a wall."
check refused calls.txt "${launched}
move${tab}1
move${tab}3"
check refused stdout.txt ""
check refused stderr.txt ""
check refused exit.txt "1"

run_program syntax-error "SELECT move();
SELECT 'hello'
SELECT move();" "ok
ok"
check syntax-error calls.txt "${launched}
move${tab}1"
check syntax-error exit.txt "1"
if grep -q "^Parse error near line 2: " "${work}/syntax-error/stderr.txt"; then
    echo "ok: syntax-error: stderr.txt"
else
    echo "FAILED: syntax-error: stderr.txt"
    cat "${work}/syntax-error/stderr.txt"
    exit_code=1
fi

run_program run-time-error "SELECT move();
SELECT * FROM missing;
SELECT move();" "ok
ok"
check run-time-error calls.txt "${launched}
move${tab}1"
check run-time-error stdout.txt ""
check run-time-error stderr.txt "Parse error near line 2: no such table: missing"
check run-time-error exit.txt "1"

mkdir -p "${work}/not-built"
printf 'SELECT 1;\n' > "${work}/not-built/main.sql"
"${root}/bin/run-program.sh" "${work}/not-built" > /dev/null 2> "${work}/not-built/stderr.txt"
echo "$?" > "${work}/not-built/exit.txt"
check not-built stderr.txt "The program hasn't been built. Run bin/build-program.sh first."
check not-built exit.txt "1"

exit "${exit_code}"

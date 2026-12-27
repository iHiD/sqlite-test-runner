# SQL has no statement that defines a function, and no way to learn the line a call is on.
# So the test runner's build runs this over main.sql, from the program's folder, as
#   awk -f preprocess.awk main.sql > the file it will run
# It writes each call to one of the library's functions as a call to the sqlite3 shell's edit(),
# which runs interop.sh. move() on line 7 becomes
#   nullif(edit(concat_ws(char(9),'move',7),'sh interop.sh'),'')
# Every line keeps its number.

BEGIN {
  # The library describes each function in a comment, such as
  #   -- function can_move() returns boolean
  while (("ls" | getline file) > 0)
    if (file ~ /\.sql$/ && file != ARGV[1])
      read_functions(file)
  close("ls")

  quote = "'"
  mode = ""
  depth = 0
  calls = 0
}

function read_functions(file,    text, name, list, parts, pair, count, i) {
  while ((getline text < file) > 0) {
    if (text !~ /^-- function [a-z_][a-z0-9_]*\(.*\)( returns [a-z]+)?$/)
      continue
    sub(/^-- function /, "", text)
    name = text
    sub(/\(.*$/, "", name)
    list = text
    sub(/^[^(]*\(/, "", list)
    sub(/\).*$/, "", list)
    known[name] = 1
    returns[name] = ""
    if (text ~ /\) returns [a-z]+$/) {
      returns[name] = text
      sub(/^.*\) returns /, "", returns[name])
    }
    count = split(list, parts, /, */)
    for (i = 1; i <= count; i++) {
      split(parts[i], pair, " ")
      type[name, i] = pair[2]
    }
  }
  close(file)
}

# What goes in front of a call's arguments and after them, so that SQL gets a value of the right type.
function before(name,    start) {
  start = "edit(concat_ws(char(9)," quote name quote "," NR
  if (returns[name] == "boolean" || returns[name] == "number")
    return "(" (returns[name] == "number" ? "0+" : "") start
  if (returns[name] == "")
    return "nullif(" start
  return start
}

function after(name,    end) {
  end = ")," quote "sh interop.sh" quote ")"
  if (returns[name] == "boolean")
    return end "=" quote "true" quote ")"
  if (returns[name] == "number")
    return end ")"
  if (returns[name] == "")
    return end "," quote quote ")"
  return end
}

# The caller reads a yes or no as the word true or false, and SQL has 1 and 0.
function before_argument(name, i) {
  return type[name, i] == "boolean" ? "iif(" : ""
}

function after_argument(name, i) {
  return type[name, i] == "boolean" ? "," quote "true" quote "," quote "false" quote ")" : ""
}

{
  rest = $0
  out = ""
  while (rest != "") {
    if (mode == "*") {
      end = index(rest, "*/")
      if (end) {
        take(end + 1)
        mode = ""
      } else {
        take(length(rest))
      }
    } else if (mode != "") {
      # A string or a quoted name. Two quotes in a row are one quote inside it.
      end = index(rest, mode)
      if (!end) {
        take(length(rest))
      } else if (mode != "]" && substr(rest, end + 1, 1) == mode) {
        take(end + 1)
      } else {
        take(end)
        mode = ""
      }
    } else if (match(rest, /^[ \t]+/)) {
      take(RLENGTH)
    } else if (rest ~ /^--/) {
      take(length(rest))
    } else if (rest ~ /^\/\*/) {
      take(2)
      mode = "*"
    } else if (rest ~ /^\)/ && calls && depth == opened[calls]) {
      # The end of a call to one of the library's functions.
      name = called[calls]
      if (argument[calls])
        out = out after_argument(name, argument[calls])
      out = out after(name)
      rest = substr(rest, 2)
      calls--
      depth--
    } else if (rest ~ /^,/ && calls && depth == opened[calls]) {
      name = called[calls]
      out = out after_argument(name, argument[calls]) "," before_argument(name, argument[calls] + 1)
      argument[calls]++
      rest = substr(rest, 2)
    } else {
      if (calls && depth == opened[calls] && !argument[calls]) {
        # The first argument starts here.
        argument[calls] = 1
        out = out "," before_argument(called[calls], 1)
      }
      if (rest ~ /^['"`]/) {
        mode = substr(rest, 1, 1)
        take(1)
      } else if (rest ~ /^\[/) {
        mode = "]"
        take(1)
      } else if (match(rest, /^[A-Za-z_][A-Za-z0-9_$]*/)) {
        name = tolower(substr(rest, 1, RLENGTH))
        following = substr(rest, RLENGTH + 1)
        if (name in known && match(following, /^[ \t]*\(/)) {
          out = out before(name)
          rest = substr(following, RLENGTH + 1)
          depth++
          calls++
          called[calls] = name
          opened[calls] = depth
          argument[calls] = 0
        } else {
          take(length(name))
        }
      } else {
        if (rest ~ /^\(/)
          depth++
        else if (rest ~ /^\)/)
          depth--
        take(1)
      }
    }
  }
  print out
}

function take(count) {
  out = out substr(rest, 1, count)
  rest = substr(rest, count + 1)
}

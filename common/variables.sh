print_info() {
    printf '\n\033[93m=== %s ===\033[0m\n\n' "$1"
}

print_msg() {
    printf '\n\033[93m%s\033[0m\n\n' "$1"
}

# shell_quote: POSIX replacement for printf '%q '
shell_quote() {
    for arg in "$@"; do
        printf "'"
        printf '%s' "$arg" | sed "s/'/'\\\\''/g"
        printf "' "
    done
}

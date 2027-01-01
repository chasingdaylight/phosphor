# shellcheck shell=bash
# Sourced by ci.yml, from the repository root. After skein's changes.sh.

# shipped_changes TAG: the files changed since TAG that change the released
# program. The version line of build.zig.zon alone does not count.
shipped_changes() {
    local f pat line='^\s*\.version = "'
    while IFS= read -r f; do
        [ -z "$f" ] && continue
        if [ "$f" = build.zig.zon ] \
            && diff <(git show "$1:$f" | grep -vE "$line") <(grep -vE "$line" "$f") > /dev/null; then
            continue
        fi
        while IFS= read -r pat; do
            # shellcheck disable=SC2254
            case "$f" in $pat) continue 2 ;; esac
        done < <(grep -vE '^\s*(#|$)' .github/workflows/not-shipped.txt)
        echo "$f"
    done < <(git diff --name-only "$1" HEAD)
}

# version: build.zig.zon's, with a qualifier such as -rc.1 if it has one
version() {
    sed -nE 's/^    \.version = "([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?)",$/\1/p' build.zig.zon
}

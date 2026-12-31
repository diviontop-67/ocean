#!/usr/bin/env bash
# Validation-only bounded command runner. Never fall back to unbounded execution
# or a Windows system TIMEOUT utility with an unrelated command-line contract.
is_gnu_timeout() {
  local path="$1" version
  [ -n "$path" ] && [ -x "$path" ] || return 1
  version="$("$path" --version 2>/dev/null)" || return 1
  [[ "$version" == *"(GNU coreutils)"* ]]
}

find_gnu_timeout() {
  local path
  # Prefer the POSIX utility supplied by native Git Bash/Linux; the Windows
  # System32 timeout.exe is not a command supervisor. gtimeout supports hosts
  # where GNU coreutils is already installed under a prefixed name.
  for path in /usr/bin/timeout /bin/timeout "$(command -v gtimeout || true)" "$(command -v timeout || true)"; do
    if is_gnu_timeout "$path"; then
      printf '%s\n' "$path"
      return 0
    fi
  done
  return 1
}

valid_timeout_seconds() {
  [[ "$1" =~ ^([0-9]+([.][0-9]+)?|[.][0-9]+)$ && "$1" =~ [1-9] ]]
}

run_with_timeout() {
  local secs="$1"
  shift
  if ! valid_timeout_seconds "$secs" || [ -z "${TIMEOUT_BIN:-}" ]; then
    printf '%s\n' 'FAIL: a positive timeout and verified GNU coreutils timeout runner are required; command was not run' >&2
    return 125
  fi
  # SIGTERM gives the test time to clean up. If it refuses to finish, GNU
  # timeout sends the hard-stop signal five seconds later.
  "$TIMEOUT_BIN" --kill-after=5s -- "${secs}s" "$@"
}

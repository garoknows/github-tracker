#!/bin/bash
# Tests scripts/remove-ui-test-helper.sh against a pretend simulator tool that records every call.
# No simulator is touched. Runs on macOS and Linux.
set -u

here="$(cd "$(dirname "$0")" && pwd)"
script="$here/remove-ui-test-helper.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

HELPER="io.github.garoknows.tracker.uitests.xctrunner"
A="11111111-AAAA-4BBB-8CCC-000000000001"   # running, helper installed
B="22222222-AAAA-4BBB-8CCC-000000000002"   # running, helper not installed
C="33333333-AAAA-4BBB-8CCC-000000000003"   # shut down, helper installed

# The pretend tool. FAKE_BOOTED: IDs that are running. FAKE_INSTALLED: IDs that hold the helper.
# FAKE_LIST_FAILS=1: the list command fails. FAKE_UNINSTALL_FAILS=1: uninstalling fails.
# FAKE_HANGS=<subcommand>: that subcommand never returns (a stuck simulator service).
cat > "$work/xcrun" <<'FAKE'
#!/bin/bash
echo "$*" >> "$FAKE_LOG"
[ "$1" = "simctl" ] || exit 64
if [ "${FAKE_HANGS:-}" = "$2" ]; then exec sleep 600; fi
case "$2" in
  list)
    [ "${FAKE_LIST_FAILS:-0}" = "1" ] && exit 1
    [ "$3 $4" = "devices booted" ] || exit 64
    echo "== Devices =="
    echo "-- iOS 27.2 --"
    n=0
    for id in $FAKE_BOOTED; do n=$((n + 1)); echo "    Pretend Phone $n ($id) (Booted)"; done
    exit 0 ;;
  get_app_container)
    case " $FAKE_INSTALLED " in *" $3 "*) echo "/pretend/$3/$4.app"; exit 0 ;; esac
    exit 2 ;;
  uninstall)
    [ "${FAKE_UNINSTALL_FAILS:-0}" = "1" ] && exit 1
    exit 0 ;;
esac
exit 64
FAKE
chmod +x "$work/xcrun"

checks=0
failures=0
check() {  # check "<what>" <command…>
  checks=$((checks + 1))
  local what="$1"; shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; failures=$((failures + 1)); fi
}

run() {  # run <args…>: sets $out and $code, fills $FAKE_LOG
  : > "$work/log"
  out="$(XCRUN="$work/xcrun" FAKE_LOG="$work/log" bash "$script" "$@" 2>&1)"
  code=$?
}
uninstalls() { grep -c '^simctl uninstall ' "$work/log"; }
logged() { grep -Fqx "$1" "$work/log"; }
says() { printf '%s\n' "$out" | grep -Fq "$1"; }
only_helper_uninstalled() { ! grep '^simctl uninstall ' "$work/log" | grep -Fv " $HELPER" | grep -q .; }

# 1. Two running simulators, one with the helper; a third is shut down and also holds it.
export FAKE_BOOTED="$A $B" FAKE_INSTALLED="$A $C"
run
check "exit 0 on a normal run" [ "$code" -eq 0 ]
check "the helper is uninstalled from the running simulator that has it" logged "simctl uninstall $A $HELPER"
check "exactly one uninstall" [ "$(uninstalls)" -eq 1 ]
check "nothing but the helper's bundle ID is ever uninstalled" only_helper_uninstalled
check "the simulator without the helper is left alone" says "$B: the UI test helper is not installed"
check "the shut-down simulator is never touched" bash -c "! grep -q '$C' '$work/log'"
check "it says how many" says "removed from 1 simulator(s)"

# 2. Nothing running.
export FAKE_BOOTED="" FAKE_INSTALLED="$C"
run
check "no running simulator: exit 0" [ "$code" -eq 0 ]
check "no running simulator: no uninstall" [ "$(uninstalls)" -eq 0 ]
check "no running simulator: it says so" says "no running simulator"

# 3. The simulator tool can't list (as inside a sandbox).
export FAKE_BOOTED="$A" FAKE_INSTALLED="$A" FAKE_LIST_FAILS=1
run
check "list fails: exit 0, so a test run never fails because of this" [ "$code" -eq 0 ]
check "list fails: no uninstall" [ "$(uninstalls)" -eq 0 ]
check "list fails: it says nothing was removed" says "nothing removed"
unset FAKE_LIST_FAILS

# 4. Uninstalling fails: said plainly, not counted as removed.
export FAKE_BOOTED="$A" FAKE_INSTALLED="$A" FAKE_UNINSTALL_FAILS=1
run
check "uninstall fails: exit 0" [ "$code" -eq 0 ]
check "uninstall fails: it says so" says "$A: could not remove the UI test helper"
check "uninstall fails: counted as 0 removed" says "removed from 0 simulator(s)"
unset FAKE_UNINSTALL_FAILS

# 5. One simulator named by its ID: only that one, without listing.
export FAKE_BOOTED="$A $B" FAKE_INSTALLED="$A $B"
run "$B"
check "one ID: only that simulator is uninstalled from" logged "simctl uninstall $B $HELPER"
check "one ID: exactly one uninstall" [ "$(uninstalls)" -eq 1 ]
check "one ID: the list is not asked for" bash -c "! grep -q '^simctl list' '$work/log'"

# 6. Arguments that are not a simulator ID are refused before anything is called: a bundle ID,
#    a path, an option, "booted", two arguments.
two_lines="$A
booted"
for bad in "io.github.garoknows.tracker" "../../somewhere" "--all" "booted" "$two_lines" "$A " "$A extra"; do
  # shellcheck disable=SC2086
  if [ "$bad" = "$A extra" ]; then run $bad; else run "$bad"; fi
  check "refused with exit 2: '$bad'" [ "$code" -eq 2 ]
  check "nothing called for: '$bad'" [ ! -s "$work/log" ]
done

# 7. One ID of a simulator that is not running (or does not have the helper): nothing uninstalled,
#    and the line does not claim to know which of the two it is.
export FAKE_BOOTED="$A" FAKE_INSTALLED="$A"
run "$C"
check "one ID, not running: no uninstall" [ "$(uninstalls)" -eq 0 ]
check "one ID, not running: says it may not be running" says "not installed, or this simulator is not running"

# 8. A stuck simulator tool can't hold the test run open: each call is given up after the limit.
export FAKE_BOOTED="$A" FAKE_INSTALLED="$A" REMOVE_HELPER_LIMIT_SECONDS=2
for stuck in list get_app_container uninstall; do
  export FAKE_HANGS="$stuck"
  started=$(date +%s)
  run
  took=$(( $(date +%s) - started ))
  check "stuck '$stuck': the script returns within a few seconds (took ${took}s)" [ "$took" -le 15 ]
  check "stuck '$stuck': exit 0" [ "$code" -eq 0 ]
  check "stuck '$stuck': not counted as removed" bash -c "! printf '%s' \"\$0\" | grep -q 'removed from 1'" "$out"
done
unset FAKE_HANGS REMOVE_HELPER_LIMIT_SECONDS

# 9. The script holds exactly one bundle ID, and it is the helper's.
ids="$(grep -Eo 'io\.github\.garoknows\.[a-z.]+' "$script" | sort -u)"
check "the script names no bundle ID but the helper's" [ "$ids" = "$HELPER" ]

echo "$checks checks, $failures failed"
[ "$failures" -eq 0 ]

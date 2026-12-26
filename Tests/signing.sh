#!/bin/bash
# Test identity selection with synthetic fingerprints and fake macOS tools.
set -euo pipefail
signer="$(cd "$(dirname "$0")/.." && pwd)/sign-mac-app.sh"
testdir="$(mktemp -d "${TMPDIR:-/tmp}/test-sign.XXXXXXXX")"
trap 'rm -rf "$testdir"' EXIT
cd "$testdir"
mkdir -p bin "Test App.app/Contents/MacOS" Installed.app
export PATH="$testdir/bin:/usr/bin:/bin"
unset MAC_TOOLS_ADHOC MAC_TOOLS_SIGN_IDENTITY
export TEST_A TEST_B TEST_LOCAL
test_sha() { printf '%s' "$1" | shasum | awk '{print toupper($1)}'; }
TEST_A="$(test_sha A)"
TEST_B="$(test_sha B)"
TEST_LOCAL="$(test_sha local)"
cat > bin/security <<'MOCK'
#!/bin/bash
if [[ "$1" == verify-cert ]]; then exit "${CERT_STATUS:-0}"; fi
echo " 1) $TEST_A \"Apple Development: Test\" ${A_STATUS:-}"
echo " 2) $TEST_B \"Apple Development: Test\" ${B_STATUS:-}"
echo " 3) $TEST_LOCAL \"Local\" (CSSMERR_TP_NOT_TRUSTED)"
MOCK
cat > bin/codesign <<'MOCK'
#!/bin/bash
case "$1" in
    -dv) if [[ -n "${OLD:-}" ]]; then printf '%s' "$OLD" > "${2#*=}0"; else echo Signature=adhoc; fi ;;
    --force) echo "$3" >> signed; exit "${SIGN_STATUS:-0}" ;;
    -d) printf '%s' "${LEAF:-A}" > "${2#*=}0" ;;
    --verify) if [[ "$2" == -R=* && "${LEAF:-A}" == local ]]; then exit 1; fi ;;
    *) exit 99 ;;
esac
MOCK
printf '%s\n' '#!/bin/bash' 'echo "${PIN:-}"' > bin/defaults
printf '%s\n' '#!/bin/bash' 'echo com.example.test' > bin/plutil
printf '%s\n' '#!/bin/bash' 'exit "${SELF_STATUS:-0}"' > bin/openssl
chmod +x bin/*

check() {
    local expected="$1"
    shift
    : > signed
    if env "$@" /bin/bash "$signer" 'Test App.app' Installed.app --helper sidecar >log 2>&1; then
        [[ "$expected" != reject && "$(cat signed)" == "$(printf '%s\n%s' "$expected" "$expected")" ]] ||
            { echo "Unexpected signer for $*"; exit 1; }
    else
        [[ "$expected" == reject ]] || { cat log; exit 1; }
    fi
}

revoked='(CSSMERR_TP_CERT_REVOKED)'
check reject
check "$TEST_A" "B_STATUS=$revoked"
check "$TEST_B" OLD=B LEAF=B
check reject OLD=B "B_STATUS=$revoked"
check reject OLD=A MAC_TOOLS_ADHOC=1
check - MAC_TOOLS_ADHOC=1
check reject MAC_TOOLS_SIGN_IDENTITY=ABC
check reject "MAC_TOOLS_SIGN_IDENTITY=$TEST_A" "A_STATUS=$revoked"
check "$TEST_A" "PIN=$TEST_A" MAC_TOOLS_ADHOC=1
check "$TEST_B" LEAF=B "PIN=$TEST_A" "MAC_TOOLS_SIGN_IDENTITY=$(echo "$TEST_B" | tr A-F a-f)"
check "$TEST_LOCAL" LEAF=local "PIN=$TEST_LOCAL"
check reject LEAF=local "PIN=$TEST_LOCAL" SELF_STATUS=1
check reject LEAF=B "PIN=$TEST_A"
check reject "PIN=$TEST_A" SIGN_STATUS=1
check reject "PIN=$TEST_A" CERT_STATUS=1
echo "Signing policy tests passed."

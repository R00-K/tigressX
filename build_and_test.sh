#!/usr/bin/env bash
#
# Generic Tigress iterative virtualization pipeline.
# Usage: ./build_and_test.sh [source.c]
#
# Every function definition in the supplied source is virtualized in source
# order. Each successful pass consumes the previous pass's complete source.
# Optional environment variables:
#   MINGW_LIBS       Space-separated libraries; defaults to -lws2_32 for the
#                    original client, but it may be set to an empty string.
#   EXPECTED_MARKERS Pipe-separated output markers to require under Wine.
#   WINE_ENV         Environment assignment for Wine, default WINEDEBUG=+seh,-all.

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

step() { printf '\n=== %s ===\n' "$1"; }
die()  { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
info() { printf 'INFO: %s\n' "$1"; }

SOURCE_C="${1:-client_single.c}"
[ -f "$SOURCE_C" ] || die "missing $SOURCE_C - run from the project directory."

[ -x "$PROJECT_DIR/ccwrap/x86_64-w64-mingw32-gcc" ] || die "missing ccwrap/x86_64-w64-mingw32-gcc"
[ -f "$PROJECT_DIR/compat/x86intrin.h" ] || die "missing compat/x86intrin.h"
[ -f "$PROJECT_DIR/compat/emmintrin.h" ] || die "missing compat/emmintrin.h"
command -v tigress >/dev/null || die "'tigress' not found on PATH."
command -v x86_64-w64-mingw32-gcc >/dev/null || die "'x86_64-w64-mingw32-gcc' not found on PATH."
command -v wine >/dev/null || die "'wine' not found on PATH."
command -v python3 >/dev/null || die "'python3' not found on PATH."
command -v perl >/dev/null || die "'perl' not found on PATH."

RUN_ID="$(date +%Y%m%d_%H%M%S)"
BUILD_DIR="$PROJECT_DIR/build/$RUN_ID"
mkdir -p "$BUILD_DIR"
info "Build directory: $BUILD_DIR"
info "Source file:     $SOURCE_C"

# Scan only the supplied source file, avoiding functions from headers or
# generated Tigress output. This handles common GCC/MinGW C definitions.
discover_functions() {
    perl -0777 -ne '
        while (/(?:^|[{};\n])\s*
               (?!if\b|for\b|while\b|switch\b|catch\b|else\b|do\b)
               (?:(?:static|inline|extern|const|volatile|unsigned|signed|long|short|__inline|__forceinline)\s+)*
               [A-Za-z_]\w*(?:\s*\*\s*)*
               (?:[A-Za-z_]\w*\s+)*
               ([A-Za-z_]\w*)\s*\([^;{}]*\)\s*\{/gx) {
            print "$1\n";
        }
    ' "$1" | awk '!seen[$0]++'
}

mapfile -t FUNCTIONS < <(discover_functions "$SOURCE_C")
[ "${#FUNCTIONS[@]}" -gt 0 ] || die "could not discover any function definitions in $SOURCE_C"
info "Discovered ${#FUNCTIONS[@]} function(s): ${FUNCTIONS[*]}"

MINGW_OPT="${MINGW_OPT:--O0}"
read -r -a MINGW_LIB_ARRAY <<< "${MINGW_LIBS--lws2_32}"

run_tigress() {
    PATH="$PROJECT_DIR/ccwrap:$PATH" tigress \
        --Environment=x86_64:Windows:Gcc \
        --Compiler=x86_64-w64-mingw32-gcc \
        --Transform=Virtualize \
        --Functions="$2" \
        --out="$3" \
        "$1" >"$4" 2>&1
}

run_patch() {
    python3 "$PROJECT_DIR/patch_pointer_width.py" "$1" "$2" "$3" >"$4" 2>&1
}

run_compile() {
    x86_64-w64-mingw32-gcc "$MINGW_OPT" -o "$2" "$1" "${MINGW_LIB_ARRAY[@]}" >"$3" 2>&1
}

current_src="$SOURCE_C"
virtualized=()
skipped=()
fn_index=0

for fn in "${FUNCTIONS[@]}"; do
    fn_index=$((fn_index + 1))
    step "$fn_index/${#FUNCTIONS[@]} Virtualizing: $fn"

    fn_dir="$BUILD_DIR/fn_${fn_index}_${fn}"
    mkdir -p "$fn_dir"
    raw_c="$fn_dir/${fn}.raw.c"
    patched_c="$fn_dir/${fn}.patched.c"
    tigress_log="$fn_dir/tigress.log"
    patch_log="$fn_dir/patch.log"
    compile_log="$fn_dir/compile.log"
    test_exe="$fn_dir/test_${fn}.exe"

    info "  [A] Running Tigress on '$fn'..."
    if ! run_tigress "$current_src" "$fn" "$raw_c" "$tigress_log"; then
        info "  SKIP: Tigress failed for '$fn'"
        tail -5 "$tigress_log" | sed 's/^/      /' || true
        skipped+=("$fn:tigress_failed")
        continue
    fi
    if [ ! -s "$raw_c" ]; then
        info "  SKIP: Tigress produced empty output for '$fn'"
        skipped+=("$fn:empty_output")
        continue
    fi
    if ! grep -q "_TIG_VZ_[A-Za-z0-9]*_1_${fn}_" "$raw_c"; then
        info "  SKIP: no VZ symbols for '$fn' in Tigress output"
        skipped+=("$fn:not_virtualized")
        continue
    fi
    info "  [A] OK: $(wc -l < "$raw_c") lines generated, '$fn' virtualized."

    info "  [B] Applying patch_pointer_width.py..."
    working_c="$raw_c"
    if run_patch "$raw_c" "$patched_c" "$fn" "$patch_log"; then
        info "  [B] $(head -1 "$patch_log" 2>/dev/null || true)"
        [ -s "$patched_c" ] && working_c="$patched_c"
    else
        info "  [B] Patch failed; compiling raw output."
    fi

    info "  [C] Compiling..."
    compile_ok=0
    if run_compile "$working_c" "$test_exe" "$compile_log"; then
        compile_ok=1
    elif [ "$working_c" = "$patched_c" ]; then
        info "  [C] Patched compile failed; retrying raw output..."
        if run_compile "$raw_c" "$test_exe" "$compile_log"; then
            working_c="$raw_c"
            compile_ok=1
        fi
    fi

    if [ "$compile_ok" -eq 1 ]; then
        info "  [C] OK: compiled successfully."
        current_src="$working_c"
        virtualized+=("$fn")
    else
        info "  SKIP: compile failed for '$fn'."
        tail -20 "$compile_log" | sed 's/^/      /' || true
        skipped+=("$fn:compile_failed")
    fi
done

step "Virtualization Summary"
echo "Virtualized (${#virtualized[@]}): ${virtualized[*]:-none}"
echo "Skipped     (${#skipped[@]}):     ${skipped[*]:-none}"
[ "${#virtualized[@]}" -gt 0 ] || die "No functions were virtualized. Cannot continue."

SOURCE_BASENAME="$(basename "$SOURCE_C")"
SOURCE_STEM="${SOURCE_BASENAME%.*}"
FINAL_C="$BUILD_DIR/${SOURCE_STEM}_vz_final.c"
FINAL_EXE="$BUILD_DIR/${SOURCE_STEM}_vz.exe"
FINAL_COMPILE_LOG="$BUILD_DIR/final-compile.log"

step "Final Compile"
cp "$current_src" "$FINAL_C"
info "Final source: $FINAL_C ($(wc -l < "$FINAL_C") lines)"
if ! run_compile "$FINAL_C" "$FINAL_EXE" "$FINAL_COMPILE_LOG"; then
    tail -40 "$FINAL_COMPILE_LOG" >&2
    die "Final compile failed - see $FINAL_COMPILE_LOG"
fi
grep -qE ': (fatal )?error:' "$FINAL_COMPILE_LOG" \
    && { cat "$FINAL_COMPILE_LOG" >&2; die "Compiler reported errors despite exit 0."; }
[ -x "$FINAL_EXE" ] || die "$FINAL_EXE was not produced."
info "OK: compiled ($(grep -ci warning "$FINAL_COMPILE_LOG" || true) warnings)."

step "PE Sanity Check"
FILE_OUT="$(file "$FINAL_EXE")"
echo "$FILE_OUT"
case "$FILE_OUT" in
    *"PE32+"*"x86-64"*"MS Windows"*) : ;;
    *) die "unexpected file type: $FILE_OUT" ;;
esac
OBJDUMP_OUT="$(x86_64-w64-mingw32-objdump -p "$FINAL_EXE")"
if [[ "$OBJDUMP_OUT" == *"DLL Name:"* ]]; then
    echo "$OBJDUMP_OUT" | grep 'DLL Name:' | sed 's/^/  /'
else
    info "No imported DLLs reported."
fi
info "OK: PE32+ x86-64 executable."

step "Wine Test"
WINE_LOG="$BUILD_DIR/wine-run.log"
set +e
WINE_OUT="$(env ${WINE_ENV:-WINEDEBUG=+seh,-all} timeout 60 wine "$FINAL_EXE" </dev/null 2>"$WINE_LOG")"
WINE_STATUS=$?
set -e
WINE_OUT="$(printf '%s' "$WINE_OUT" | tr -d '\r')"
echo "--- Wine output ---"
echo "$WINE_OUT"
echo "--- Wine exit: $WINE_STATUS ---"
[ "$WINE_STATUS" -eq 0 ] || { cat "$WINE_LOG" >&2; die "wine exited $WINE_STATUS (expected 0)."; }

if [ -n "${EXPECTED_MARKERS:-}" ]; then
    IFS='|' read -r -a markers <<< "$EXPECTED_MARKERS"
    for marker in "${markers[@]}"; do
        [[ "$WINE_OUT" == *"$marker"* ]] || die "expected output marker not found: '$marker'"
    done
    info "All expected output markers found."
fi

echo
echo "PASS: $SOURCE_C - ${#virtualized[@]} of ${#FUNCTIONS[@]} functions virtualized."
echo "Virtualized: ${virtualized[*]}"
[ "${#skipped[@]}" -gt 0 ] && echo "Skipped:     ${skipped[*]}"
echo
echo "Build directory: $BUILD_DIR"
echo "NOTE: tested under Wine only. Native Windows compatibility not verified."

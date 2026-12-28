#!/usr/bin/env bash
# run-screenshot-tests.sh — change 073: specclaw-screenshot captures through Playwright's Node API
# with --no-zygote, decides exit 3 from the failure's structure, and prints the whole log.
# A fake `playwright` module stands in for the real one, so no browser is needed.
# shellcheck disable=SC2016,SC2034,SC2329  # check() evals its single-quoted condition (and ERR) later, by design
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHOT="$PLUGIN_DIR/bin/specclaw-screenshot"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

command -v node >/dev/null 2>&1 || { echo "SKIP: node is not on PATH"; exit 0; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Hermetic lookup: an empty global npm root, no NODE_PATH. Only $TMP/proj/node_modules can resolve.
export NPM_CONFIG_PREFIX="$TMP/empty-prefix" NODE_PATH=""
mkdir -p "$TMP/empty-prefix" "$TMP/bare" "$TMP/proj/install-guide" "$TMP/proj/node_modules/playwright"
printf '<h1>hi</h1>\n' > "$TMP/proj/install-guide/index.html"
export FAKE_PW_ARGS="$TMP/launch.json"

# FAKE_PW: ok | crash (navigation crashes) | noexe (browser binary missing) | nofile (writes nothing).
cat > "$TMP/proj/node_modules/playwright/index.js" <<'JS'
const fs = require('fs');
const mode = process.env.FAKE_PW;
exports.chromium = {
  launch: async (opts) => {
    fs.writeFileSync(process.env.FAKE_PW_ARGS, JSON.stringify(opts || {}));
    if (mode === 'noexe') throw new Error("browserType.launch: Executable doesn't exist at /ms-playwright/chromium-1260/chrome\nPlease run: npx playwright install");
    return {
      newPage: async () => ({
        goto: async () => { if (mode === 'crash') throw new Error('page.goto: Target crashed\nCall log:\n  - navigating to file:///proj/install-guide/index.html\nFAKE-LAST-LINE'); },
        screenshot: async ({ path }) => { if (mode !== 'nofile') fs.writeFileSync(path, 'png'); },
      }),
      close: async () => fs.writeFileSync(process.env.FAKE_PW_ARGS + '.closed', ''),
    };
  },
};
JS

# shot <dir> <mode> <target> <out>: runs the helper from <dir>; sets RC and ERR.
shot() {
  rm -f "$FAKE_PW_ARGS" "$FAKE_PW_ARGS.closed"
  ERR="$(cd "$1" && FAKE_PW="$2" "$SHOT" "$3" "$4" 2>&1 >"$TMP/stdout")"; RC=$?
}

# AC1/AC2: a crash on a page under install-guide/ is a capture failure with the whole log.
shot "$TMP/proj" crash "install-guide/index.html" "$TMP/crash.png"
check "AC1 crash under an 'install' path exits 1, not 3 (got $RC)" '[ "$RC" -eq 1 ]'
check "AC2 stderr carries the whole multi-line log" 'printf "%s" "$ERR" | grep -q "Target crashed" && printf "%s" "$ERR" | grep -q FAKE-LAST-LINE'
check "AC2 the browser is closed after a failed capture" '[ -f "$FAKE_PW_ARGS.closed" ]'

# AC1 for a URL target containing 'install'.
shot "$TMP/proj" crash "http://localhost:1/install/not found" "$TMP/crash2.png"
check "AC1 crash on an 'install' URL exits 1, not 3 (got $RC)" '[ "$RC" -eq 1 ]'

# AC3: a good capture writes the file, prints its path and launches with --no-zygote.
shot "$TMP/proj" ok "install-guide/index.html" "$TMP/out/ok.png"
check "AC3 capture exits 0 and writes the file (got $RC)" '[ "$RC" -eq 0 ] && [ -s "$TMP/out/ok.png" ] && grep -q "ok.png" "$TMP/stdout"'
check "AC3 launch received --no-zygote" 'grep -q -- "--no-zygote" "$FAKE_PW_ARGS"'

# A run that "succeeds" without writing the file is a failure that says so.
shot "$TMP/proj" nofile "install-guide/index.html" "$TMP/nofile.png"
check "AC3 no file written exits 1 with a message (got $RC)" '[ "$RC" -eq 1 ] && printf "%s" "$ERR" | grep -q "wrote no file"'

# AC4: no module from the current directory or the global root is exit 3, naming the lookup.
# Node also searches node_modules above $TMP; a playwright there would make this case meaningless.
cp "$TMP/proj/install-guide/index.html" "$TMP/bare/page.html"
if (cd "$TMP/bare" && node -e 'require.resolve("playwright", { paths: [process.cwd()] })' 2>/dev/null); then
  echo "SKIP: AC4 playwright resolves from a parent of $TMP"
else
  shot "$TMP/bare" ok "page.html" "$TMP/bare.png"
  check "AC4 no playwright module exits 3 (got $RC)" '[ "$RC" -eq 3 ] && printf "%s" "$ERR" | grep -qi "module"'
fi

# AC5: Playwright's own missing-browser launch error is exit 3.
shot "$TMP/proj" noexe "install-guide/index.html" "$TMP/noexe.png"
check "AC5 missing browser executable exits 3 (got $RC)" '[ "$RC" -eq 3 ] && printf "%s" "$ERR" | grep -q "Executable doesn"'

echo
[ "$FAILS" -eq 0 ] && echo "All screenshot tests passed." || echo "$FAILS failure(s)."
exit $((FAILS > 0))

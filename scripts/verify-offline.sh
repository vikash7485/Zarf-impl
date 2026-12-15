#!/usr/bin/env bash
# Verify a release with no network access at all.
#
# Every check runs inside a container started with --network none, using only the files
# in dist/: the Zarf package, its provenance bundle and the Sigstore trusted root.
# Positive checks must pass; negative checks (wrong signer, tampered file) must fail.
set -uo pipefail

: "${IDENTITY:?set IDENTITY to the expected signer identity}"
ISSUER="https://token.actions.githubusercontent.com"
PKG=$(ls dist/zarf-package-*.tar.zst)
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
failures=0

offline() {
  docker run --rm --network none -e HOME=/tmp -e GH_TOKEN=unused \
    -v "$PWD:/w" -w /w \
    -v "$(command -v zarf):/usr/local/bin/zarf:ro" \
    -v "$(command -v gh):/usr/local/bin/gh:ro" \
    ubuntu:24.04 "$@"
}

expect() { # expect pass|fail "description" command...
  local want=$1 desc=$2; shift 2
  local log; log=$(mktemp)
  echo "::group::${desc}"
  if "$@" >"$log" 2>&1; then got=pass; else got=fail; fi
  cat "$log"
  echo "::endgroup::"
  if [[ "$got" == "$want" ]]; then mark="OK"; else mark="UNEXPECTED"; failures=$((failures + 1)); fi
  printf '| %s | expected %s, got %s | %s |\n' "$desc" "$want" "$got" "$mark" >> "$SUMMARY"
  # Also report as an annotation, so the result is visible on the run page.
  local tail; tail=$(tail -c 600 "$log" | tr '\n' ' ' | sed 's/%/%25/g')
  if [[ "$mark" == "OK" ]]; then
    echo "::notice title=${desc}::expected ${want}, got ${got}. ${tail}"
  else
    echo "::error title=${desc}::expected ${want}, got ${got}. ${tail}"
  fi
  rm -f "$log"
}

{
  echo "## Offline verification"
  echo
  echo "| Check | Result | |"
  echo "| :--- | :--- | :--- |"
} >> "$SUMMARY"

# 0. Make sure the container really is offline, or every result below means nothing.
expect fail "Container has no network" \
  offline bash -c 'exec 3<>/dev/tcp/1.1.1.1/443'

# 1. Zarf package signature (keyless), checked against the expected workflow identity.
expect pass "Zarf package signature, expected signer" \
  offline zarf package verify "$PKG" --no-color \
    --certificate-identity "$IDENTITY" --certificate-oidc-issuer "$ISSUER" \
    --trusted-root dist/trusted_root.json

# 2. Build provenance of the package file.
expect pass "Package build provenance" \
  offline gh attestation verify "$PKG" \
    --bundle dist/package.provenance.jsonl \
    --custom-trusted-root dist/trusted_root.jsonl \
    --owner vikash7485

# 3. A signature from anyone else must be rejected.
expect fail "Zarf package signature, wrong signer" \
  offline zarf package verify "$PKG" --no-color \
    --certificate-identity "https://github.com/someone-else/repo/.github/workflows/release.yml@refs/heads/main" \
    --certificate-oidc-issuer "$ISSUER" \
    --trusted-root dist/trusted_root.json

# 4. Extra bytes appended to the archive file.
#    The file digest changes, so file-level provenance must reject it.
#    Zarf verifies the files inside the package, which are unchanged, so it accepts it.
#    Both results are expected: they are two different kinds of integrity check.
cp "$PKG" dist/appended.tar.zst
printf 'tampered' >> dist/appended.tar.zst
expect fail "Provenance of a file with appended bytes" \
  offline gh attestation verify dist/appended.tar.zst \
    --bundle dist/package.provenance.jsonl \
    --custom-trusted-root dist/trusted_root.jsonl \
    --owner vikash7485
expect pass "Zarf verify of a file with appended bytes (contents unchanged)" \
  offline zarf package verify dist/appended.tar.zst --no-color \
    --certificate-identity "$IDENTITY" --certificate-oidc-issuer "$ISSUER" \
    --trusted-root dist/trusted_root.json
rm -f dist/appended.tar.zst

# Rebuild the package with one packaged file changed.
orig=$(mktemp -d)
tar --zstd -xf "$PKG" -C "$orig"
tamper_one() { # tamper_one <path inside package> <output file>
  local work; work=$(mktemp -d)
  cp -a "$orig/." "$work/"
  # Change bytes in place, keeping the size (appended bytes may never be read).
  local f="$work/$1" size
  size=$(stat -c %s "$f")
  if (( size >= 8 )); then
    printf 'XXXXXXXX' | dd of="$f" bs=1 seek=$(( size / 2 )) conv=notrunc status=none
  else
    printf 'X' | dd of="$f" bs=1 seek=0 conv=notrunc status=none
  fi
  (cd "$work" && tar --zstd -cf "$2" $(ls -A))
  rm -rf "$work"
}
verify_args=(--no-color --certificate-identity "$IDENTITY" --certificate-oidc-issuer "$ISSUER"
             --trusted-root dist/trusted_root.json)

# 5. The image layout file changed: Zarf must reject it.
tamper_one images/oci-layout "$PWD/dist/content-tampered.tar.zst"
expect fail "Zarf verify of a package with images/oci-layout changed" \
  offline zarf package verify dist/content-tampered.tar.zst "${verify_args[@]}"
rm -f dist/content-tampered.tar.zst

# 6. Sweep: change every file listed in checksums.txt, one at a time, and record
#    which changes zarf package verify does not detect. Informational only.
missed=()
while read -r _ path; do
  [[ -z "$path" ]] && continue
  tamper_one "$path" "$PWD/dist/sweep.tar.zst"
  if offline zarf package verify dist/sweep.tar.zst "${verify_args[@]}" >/dev/null 2>&1; then
    missed+=("$path")
  fi
  rm -f dist/sweep.tar.zst
done < "$orig/checksums.txt"
total=$(grep -c . "$orig/checksums.txt")
{
  echo
  echo "### Sweep: changing each packaged file"
  echo "Files listed in checksums.txt: ${total}. Changes not detected: ${#missed[@]}."
  for m in "${missed[@]}"; do echo "- \`$m\`"; done
} >> "$SUMMARY"
echo "::notice title=Sweep of packaged files::${total} files listed; changes not detected: ${#missed[@]}: ${missed[*]:-none}"
echo "::notice title=checksums.txt::$(awk '{print $2}' "$orig/checksums.txt" | tr '\n' ' ')"
rm -rf "$orig"

echo >> "$SUMMARY"
if (( failures > 0 )); then
  echo "**${failures} check(s) did not behave as expected.**" >> "$SUMMARY"
  exit 1
fi
echo "All checks behaved as expected." >> "$SUMMARY"

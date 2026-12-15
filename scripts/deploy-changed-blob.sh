#!/usr/bin/env bash
# Does `zarf package deploy` accept a correctly signed package in which an image blob
# was changed after signing? Tries two blobs: the largest layer and the image manifest.
# Results are recorded, not enforced, and the cluster is cleaned up after each try.
set -uo pipefail

: "${IDENTITY:?set IDENTITY to the expected signer identity}"
ISSUER="https://token.actions.githubusercontent.com"
PKG=$(ls dist/zarf-package-*.tar.zst)
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
args=(--confirm --no-color --timeout 3m --verify=always
      --certificate-identity "$IDENTITY" --certificate-oidc-issuer "$ISSUER"
      --trusted-root dist/trusted_root.json)

orig=$(mktemp -d)
tar --zstd -xf "$PKG" -C "$orig"
blobs="$orig/images/blobs/sha256"
manifest=$(jq -r '.manifests[0].digest' "$orig/images/index.json" | sed 's/^sha256://')
layer=$(ls -S "$blobs" | head -n 1)

{
  echo "## Deploying a signed package with a changed image blob"
  echo
  echo "| Blob changed | Deploy result |"
  echo "| :--- | :--- |"
} >> "$SUMMARY"

try() { # try <label> <blob file name>
  local label=$1 blob=$2 work log result
  work=$(mktemp -d); log=$(mktemp)
  cp -a "$orig/." "$work/"
  # Change bytes in place, keeping the size: readers limited to the blob's
  # recorded size would never see bytes appended at the end.
  local f="$work/images/blobs/sha256/$blob" size
  size=$(stat -c %s "$f")
  printf 'XXXXXXXX' | dd of="$f" bs=1 seek=$(( size / 2 )) conv=notrunc status=none
  (cd "$work" && tar --zstd -cf "$OLDPWD/dist/changed-blob.tar.zst" $(ls -A))
  if zarf package deploy dist/changed-blob.tar.zst "${args[@]}" >"$log" 2>&1; then
    result=accepted
  else
    result=rejected
  fi
  local why; why=$(grep -E 'ERR' "$log" | tail -n 2 | tr '\n' ' ' | cut -c1-500)
  echo "::group::${label} (${result})"; cat "$log"; echo "::endgroup::"
  echo "| ${label} | ${result} |" >> "$SUMMARY"
  echo "::notice title=Deploy with changed ${label}::${result}. ${why}"
  zarf package remove hello-verified --confirm --no-color >/dev/null 2>&1 || true
  kubectl delete namespace zarf-demo --ignore-not-found --wait=true >/dev/null 2>&1 || true
  rm -rf "$work" "$log" dist/changed-blob.tar.zst
}

try "largest layer blob" "$layer"
try "image manifest blob" "$manifest"
rm -rf "$orig"

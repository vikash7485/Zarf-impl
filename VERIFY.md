# Verifying a release (consumer guide)

This guide is written for the person who deploys a release. Follow it as written: if a step
does not work from these instructions alone, that is a bug in the release process.

## What a release contains

| File | What it is |
| :--- | :--- |
| `zarf-package-hello-verified-amd64-<version>.tar.zst` | The Zarf package: the image, manifests and SBOMs, signed keyless |
| `package.provenance.jsonl` | Sigstore bundle with SLSA build provenance for the package file |
| `trusted_root.json` | Sigstore trusted root for Zarf, needed to verify with no network |
| `trusted_root.jsonl` | The same trust material in the format the GitHub CLI reads |
| `image.sbom.spdx.json` | SBOM of the container image |
| `signer-identity.txt` | The workflow identity that signed this release |
| `SHA256SUMS` | SHA-256 of the package file |

Releases are also published to `oci://ghcr.io/vikash7485/hello-verified`.

## The signer you should trust

Every release is signed by this repository's release workflow, from a version tag:

- **Identity:** `https://github.com/vikash7485/Zarf-impl/.github/workflows/release.yml@refs/tags/v<version>`
- **Issuer:** `https://token.actions.githubusercontent.com`

Do not accept a signature from any other identity.

## 1. On a connected machine

Tools: [Zarf](https://github.com/zarf-dev/zarf/releases) v1.1.0 or later, and the
[GitHub CLI](https://cli.github.com/).

```bash
VERSION=0.1.0
PKG=zarf-package-hello-verified-amd64-${VERSION}.tar.zst
ID="https://github.com/vikash7485/Zarf-impl/.github/workflows/release.yml@refs/tags/v${VERSION}"

# Download the release files.
gh release download "v${VERSION}" --repo vikash7485/Zarf-impl

# Check the file digest and its build provenance.
sha256sum -c SHA256SUMS
gh attestation verify "$PKG" --owner vikash7485

# Check the package signature and the files inside it.
zarf package verify "$PKG" \
  --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## 2. Carry it into the airgapped environment

Copy all the release files from the table above, plus the Zarf binary and the Zarf init package
for your Zarf version. Nothing else is needed.

## 3. In the airgapped environment

```bash
# Package signature, checked against the trusted root you carried in.
zarf package verify "$PKG" \
  --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --trusted-root trusted_root.json

# Build provenance of the package file, with no network.
gh attestation verify "$PKG" --owner vikash7485 \
  --bundle package.provenance.jsonl \
  --custom-trusted-root trusted_root.jsonl

# Deploy. --verify=always refuses an unsigned or wrongly signed package.
zarf package deploy "$PKG" --confirm --verify=always \
  --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --trusted-root trusted_root.json
```

## Two kinds of integrity check

`sha256sum` and `gh attestation verify` check the exact bytes of the package file.
`zarf package verify` checks the package's signature and its own internal checksums. Run both:
the first proves you have the exact file that was released, the second proves its contents are
what the release workflow signed. See the [prototype results](README.md#prototype-results) for
a case where they give different answers.

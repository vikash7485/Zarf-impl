# Zarf: Secure Software Delivery for OpenSSF Projects

This repository holds my implementation plan for the **LFX Mentorship (Winter 2027)** project
[Zarf Mentorship Program: Secure software delivery for OpenSSF projects](https://mentorship.linuxfoundation.org/programs/e8f6ac3e-fd43-47d2-b0e0-a5ae4a7d3eaa).

**Read the full plan: [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)**

## The project in one paragraph

A release is where a project hands its software to the people who deploy it. Those people need to know
which artifacts belong to the release, where they came from, and how to verify them, even in an
environment with no internet access. This project designs a secure release process for OpenSSF
projects, builds two working reference workflows (one standalone, one that adds to an existing
pipeline), tests verification from the consumer's side including fully offline, and contributes the
improvements upstream. [Zarf](https://github.com/zarf-dev/zarf) shows how a downstream consumer carries
the release and its evidence into a deployment environment.

## How it fits together

```mermaid
graph LR
    A[Tagged source] --> B[Build]
    B --> C["Sign (cosign keyless)"]
    C --> D["SBOM + provenance"]
    D --> E[Signed Zarf package]
    E --> F[OCI registry]
    F --> G[Verify connected]
    G --> H["Carry package + trust material"]
    H --> I[Verify offline]
    I --> J[zarf package deploy]
```

## Prototype

Before applying, I built a small working version of reference workflow 1, to find out where the
hard parts are. Everything runs in GitHub Actions: [release.yml](.github/workflows/release.yml).

| Job | What it does |
| :--- | :--- |
| `release` | Builds a small Go service into an image, signs it with cosign keyless, attaches an SPDX SBOM and SLSA build provenance, packages the exact image digest with Zarf v1.1.0, signs the Zarf package keyless, attests the package file, collects the Sigstore trusted root, and publishes to GHCR |
| `verify-offline` | Runs every check inside a container started with `--network none`, using only the release files ([verify-offline.sh](scripts/verify-offline.sh)) |
| `deploy` | `zarf init` on a kind cluster, then `zarf package deploy --verify=always` with the expected signer identity |

Consumer instructions: [VERIFY.md](VERIFY.md).

### Prototype results

Offline checks, all run with no network access:

| Check | Expected | Result |
| :--- | :--- | :--- |
| Container really has no network | no connection | no connection |
| Zarf package keyless signature, right signer | pass | pass |
| SLSA provenance of the package file | pass | pass |
| Zarf package signature, wrong signer identity | reject | rejected |
| `images/oci-layout` inside the package changed | reject | rejected (checksum mismatch) |
| Extra bytes appended to the package file: provenance check | reject | rejected |
| Extra bytes appended to the package file: `zarf package verify` | see below | **passed** |

Deploy: `zarf init` on a kind cluster, then `zarf package deploy --verify=always` with the expected
signer identity and the carried trusted root. The signature was accepted, the app was deployed from the
package alone, and it answered over HTTP. Latest full run:
[49479717420](https://github.com/vikash7485/Zarf-impl/actions/runs/49479717420) (release [v0.1.1](https://github.com/vikash7485/Zarf-impl/releases/tag/v0.1.1)).

### What I learned

*   **Keyless works end to end, offline.** Zarf v1.1.0 can sign a package keyless from GitHub Actions and verify it with no network, as long as the Sigstore trusted root travels with the package.
*   **Two kinds of integrity give two different answers.** Appending bytes to the package file changes its digest, so the file's provenance check rejects it, but `zarf package verify` passes, because Zarf checks the package's signature and its own internal checksums, not the bytes of the archive file. Neither tool is wrong, but a consumer who runs only one of them is checking something different from one who runs the other. The release docs should say which to run and why: [VERIFY.md](VERIFY.md#two-kinds-of-integrity-check) asks for both.
*   **Trust material comes in two shapes.** `gh attestation trusted-root` writes a JSON Lines file with more than one trusted root, while Zarf takes a single `TrustedRoot` JSON, so the workflow picks out the Sigstore public-good root for Zarf. For now the release ships both files. Whether one file can serve both tools is the next thing to test, because every extra file is one more thing a consumer can forget to carry.

## Plan at a glance

| Phase | Weeks | Focus | Key deliverable |
| :--- | :--- | :--- | :--- |
| 1 | 1–2 | Learn & survey | Notes on Zarf and Sigstore, survey of how OpenSSF projects release today |
| 2 | 3–4 | Design | Best-practices draft, design of both workflows, first pilot chosen |
| 3 | 5–8 | Build & validate | Both workflows working, consumer verification and offline deploy tested |
| 4 | 9–12 | Upstream & deliver | Upstream issues and PRs, published guide and examples |

## About me

I'm Vikash K, a B.Tech Computer Science (AI/ML) student at Medhavi Skills University.
I contribute to [PipeCD](https://github.com/pipe-cd/pipecd), a CNCF continuous delivery project, with
[10 merged pull requests](https://github.com/pipe-cd/pipecd/pulls?q=is%3Apr+author%3Avikash7485).

- GitHub: [vikash7485](https://github.com/vikash7485)
- LinkedIn: [vikash-k-4660b0384](https://www.linkedin.com/in/vikash-k-4660b0384/)
- Email: vikashkrr73@gmail.com

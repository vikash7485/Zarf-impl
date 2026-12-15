## Zarf: Secure Software Delivery for OpenSSF Projects
**Applicant:** Vikash K  
**GitHub:** [vikash7485](https://github.com/vikash7485)  
**Email:** vikashkrr73@gmail.com  
**Term:** LFX Mentorship, Winter 2027 (Jan–Apr 2027)  
**Mentor:** Brandt Keller  
**Program page:** [LFX Mentorship – Zarf](https://mentorship.linuxfoundation.org/programs/e8f6ac3e-fd43-47d2-b0e0-a5ae4a7d3eaa)

This is the same plan as in my cover letter, kept here so it is easy to link and read on GitHub.

## Table of Contents
1. [Summary](#1-summary)
2. [Prior Work](#2-prior-work)
3. [Proof of Concept](#3-proof-of-concept)
4. [The Problem](#4-the-problem)
5. [Design](#5-design)
6. [Reference Workflow 1: A New Release Process](#6-reference-workflow-1-a-new-release-process)
7. [Reference Workflow 2: An Add-on for Existing Pipelines](#7-reference-workflow-2-an-add-on-for-existing-pipelines)
8. [What a Release Will Contain](#8-what-a-release-will-contain)
9. [How a User Will Verify It](#9-how-a-user-will-verify-it)
10. [Pilot Projects](#10-pilot-projects)
11. [Deliverables](#11-deliverables)
12. [12-Week Timeline](#12-12-week-timeline)
13. [Testing and Success Criteria](#13-testing-and-success-criteria)
14. [Risks](#14-risks)
15. [My View on the Open Design Questions](#15-my-view-on-the-open-design-questions)
16. [Staying in Touch](#16-staying-in-touch)

---

## 1. Summary

| | |
| :--- | :--- |
| **Open source** | Contributor to PipeCD (CNCF), with 10 merged pull requests in Go and TypeScript |
| **Proof of concept** | A working version of reference workflow 1: keyless signing of an image and a Zarf package, SBOM and SLSA provenance, offline verification, and deploy with `--verify=always` |
| **Plan** | Follows the project's 12-week outline, from learning Zarf to upstream pull requests |
| **Availability** | 25 hours a week, January to April 2027 |

---

## 2. Prior Work

I contribute to [PipeCD](https://github.com/pipe-cd/pipecd), a CNCF continuous delivery project, with **10 merged pull requests** and 2 in review ([all PRs](https://github.com/pipe-cd/pipecd/pulls?q=is%3Apr+author%3Avikash7485)). The ones closest to this project:

*   **Image references and registries:** fixed image parsing for registries that have a port, in the Lambda deployment ([#7613](https://github.com/pipe-cd/pipecd/pull/7613)). Then I found the same bug in the Cloud Run and Kubernetes code, fixed it there too, and added support for images pinned by digest ([#7633](https://github.com/pipe-cd/pipecd/pull/7633), in review).
*   **Deploy engine:** made each pipeline stage's timeout apply only to that stage in pipedv1 ([#7688](https://github.com/pipe-cd/pipecd/pull/7688)), and made pipedv1 report a failed deployment when it cannot prepare the deploy source, instead of failing silently ([#7649](https://github.com/pipe-cd/pipecd/pull/7649), in review).
*   **Web UI:** bug fixes and unit tests, for example [#7276](https://github.com/pipe-cd/pipecd/pull/7276) and [#7145](https://github.com/pipe-cd/pipecd/pull/7145).

Before applying, I also installed Zarf on a kind cluster, ran `zarf init`, deployed an example package, signed one with a cosign key and verified it before deploying.

---

## 3. Proof of Concept

This repository is a working version of reference workflow 1 ([README](README.md#prototype)). On every version tag, GitHub Actions:

*   builds a small Go web service into a container image and pushes it by digest,
*   signs the image with cosign keyless, and adds an SBOM (SPDX) and SLSA build provenance,
*   puts that exact image into a Zarf package, signs the package keyless, and publishes it to GHCR with all the evidence files on the release page,
*   in a second job, checks everything inside a container with **no network at all**, using only the release files,
*   in a third job, deploys the package to a kind cluster with `zarf package deploy --verify=always` and checks that the app answers.

**Results** from the [v0.1.1 run](https://github.com/vikash7485/Zarf-impl/actions/runs/49479717420):

| What I tested | Expected | Result |
| :--- | :--- | :--- |
| Verification container really has no network | no network | Confirmed |
| Zarf package signature, correct signer, offline | pass | Passed |
| SLSA provenance of the package, offline | pass | Passed |
| Same package, wrong signer identity | fail | Rejected |
| The `images/oci-layout` file inside the package changed | fail | Rejected |
| Extra bytes added to the package file | fail | Provenance rejected it, `zarf package verify` passed |
| Deploy with `--verify=always` on kind | app runs | App answered over HTTP |

![The checks as they show up in the run on GitHub](docs/images/checks.png)
*The checks as they show up in the run on GitHub. Each one prints what I expected and what actually happened.*

![The v0.1.1 run](docs/images/run.png)
*The v0.1.1 run: release, verify-offline and deploy all passed in under 4 minutes.*

### What the proof of concept taught me
*   **Two checks can disagree.** When I added bytes to the package file, the provenance check failed but `zarf package verify` passed, because Zarf checks the signature and its own checksums, not the whole file. A user who runs only one of them is checking something different, so the docs must say which to run.
*   **Offline keyless verification works only if you carry the trusted root.** And it comes in two shapes: the GitHub CLI wants several roots as JSON Lines, Zarf wants one JSON file. Every extra file is something a user can forget.
*   **Small details break things.** `--verify always` fails, it has to be written `--verify=always`. The image also needed a numeric user ID to run as non-root. Docs have to get these exactly right.

---

## 4. The Problem

Before someone deploys a release, they should be able to answer three questions:

1.  **Which files belong to this release?**
2.  **Were they built by the project's own pipeline?**
3.  **Can I check this myself, using only the project's docs, even without internet?**

From what I have seen, most projects only answer some of these. My goal is a release process that answers all three, and to help real OpenSSF projects start using it.

---

## 5. Design

The project side signs everything and publishes evidence. The user side verifies it, first online, then on a machine with no network, and only then deploys. My proof of concept already does all three rows for one small app. The mentorship is about making this work for real OpenSSF projects.

![From a project's release to a verified deploy in an airgapped environment](docs/images/design.png)

---

## 6. Reference Workflow 1: A New Release Process

For a project with no release process yet. It runs when a maintainer pushes a version tag. Each step below already works in my proof of concept. In the mentorship I will make it general and write it up properly.

| # | Step | How | Output |
| :--- | :--- | :--- | :--- |
| 1 | Work out version and signer | Version from the tag. Signer identity is the workflow path and ref, which is what Fulcio writes into the certificate. | version, signer identity |
| 2 | Build and push the image | `docker/build-push-action`, keep the digest, never deploy by tag only | `image@sha256` digest |
| 3 | Sign the image | `cosign sign --yes image@digest`, keyless with the GitHub OIDC token | signature in the registry |
| 4 | SBOM | Syft (`anchore/sbom-action`), SPDX JSON, attached with `actions/attest-sbom` | `image.sbom.spdx.json` |
| 5 | Build provenance | `actions/attest-build-provenance` for the image (SLSA) | attestation in the registry |
| 6 | Zarf package | Pin `zarf.yaml` to `image@digest`, then `zarf package create --keyless --identity-token` | signed `.tar.zst` package |
| 7 | Provenance of the package file | `actions/attest-build-provenance` on the `.tar.zst` file | `package.provenance.jsonl` |
| 8 | Trust material for offline | `gh attestation trusted-root`, plus the single Sigstore root Zarf needs | `trusted_root.json(l)` |
| 9 | Publish | `zarf package publish` to the OCI registry, and attach all files to the release page | OCI package + release page |

Permissions are kept to the minimum per job: `id-token: write` only where signing happens, `packages: write` only for publishing. Every action and tool is pinned to a version (Zarf v1.1.0 today), so a release can be rebuilt the same way later.

---

## 7. Reference Workflow 2: An Add-on for Existing Pipelines

Most OpenSSF projects already build and publish releases, and they will not rewrite that. So workflow 2 does not build anything. It starts from what the project already published:

*   **Input:** the release tag and the list of image references the project already pushed. The add-on resolves each one to a digest first, so everything after that points to exact bytes.
*   **Separate jobs** for signing, SBOM, provenance and the Zarf package. A project can turn on only signing first, and add the rest later, by setting inputs to true or false.
*   **Reusable:** written as a GitHub Actions reusable workflow (`workflow_call`), so a project adds it with a few lines after its own release job, without changing its build.
*   **Tested on the pilot** first on a fork of the pilot project, then proposed upstream as a small PR.

---

## 8. What a Release Will Contain

The guide will ask projects to publish this set of files. My [v0.1.1 release](https://github.com/vikash7485/Zarf-impl/releases/tag/v0.1.1) already has all of them:

| File | Why the user needs it |
| :--- | :--- |
| `zarf-package-<name>-<arch>-<version>.tar.zst` | The Zarf package: images by digest, manifests and SBOMs, signed keyless |
| `package.provenance.jsonl` | Sigstore bundle with SLSA provenance of the package file, for offline checks |
| `trusted_root.json` | The Sigstore trusted root in the shape Zarf reads, needed with no network |
| `trusted_root.jsonl` | The same trust material in the shape the GitHub CLI reads |
| `image.sbom.spdx.json` | SBOM of each image, so users can see what is inside |
| `signer-identity.txt` | The only workflow identity the user should accept |
| `SHA256SUMS` | Digest of the package file, the simplest first check |

![The v0.1.1 release page](docs/images/release.png)

One open question I want to settle with my mentor: whether the trusted root should also travel inside the Zarf package, so there are fewer loose files to forget.

### Metadata that changes after the release
Signatures, SBOMs and provenance are fixed on the day of the release. Some supply chain metadata is not. A vulnerability scan is only true for the day it ran, and a VEX document can change later when the project finds out a CVE does not actually affect it. The guide will cover this kind of metadata too:

*   Publish it as a signed attestation attached to the image digest, so it can be updated without making a new release.
*   Show the user how to fetch the latest scan and VEX for a release before carrying it into an airgap, and how to check who signed them.
*   Work out with my mentor how Zarf should carry this metadata, and what an airgapped user should do when it is out of date.

---

## 9. How a User Will Verify It

These are the commands my proof of concept runs today. The guide will explain each line. See [VERIFY.md](VERIFY.md) for the full version.

**On a connected machine:**
```bash
ID="https://github.com/<org>/<repo>/.github/workflows/release.yml@refs/tags/v${VERSION}"
sha256sum -c SHA256SUMS
gh attestation verify "$PKG" --owner <org>
zarf package verify "$PKG" \
  --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

**In the airgapped environment, with no network:**
```bash
zarf package verify "$PKG" --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --trusted-root trusted_root.json
gh attestation verify "$PKG" --owner <org> \
  --bundle package.provenance.jsonl --custom-trusted-root trusted_root.jsonl
zarf package deploy "$PKG" --confirm --verify=always \
  --certificate-identity "$ID" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --trusted-root trusted_root.json
```

The guide will say clearly why both kinds of check are needed: `sha256sum` and `gh attestation verify` prove you have the exact file that was released, and `zarf package verify` proves its contents are what the workflow signed.

---

## 10. Pilot Projects

In weeks 1–2 I will look at 3–4 OpenSSF projects that ship container images or Helm charts. For each one I will record: what it ships, whether it is signed, whether it publishes SBOMs and provenance, whether it has verification docs, and whether those steps work offline. We pick the first pilot from that table.

*   **Good pilot:** active maintainers, releases at least every few months, ships images, and is missing one or two pieces (for example signs images but publishes no SBOM or verify steps).
*   **How I approach maintainers:** an issue first that shows the exact gap and a small proposal, linked to the guide. No large PR without agreement.
*   **Small PRs:** one PR per step (signing, then SBOM, then provenance, then docs), so each one is easy to review and safe to merge alone.

---

## 11. Deliverables

| Deliverable | What it is |
| :--- | :--- |
| 1. Secure release guide | A short guide: versioning, what to sign and how, what evidence to publish, where to publish it, how to handle metadata that changes after a release (vulnerability scans, VEX), and how to write verification steps for users. Not tied to one tool. |
| 2. Reference workflow 1 | A full release process for projects that don't have one yet. Built from my proof of concept, cleaned up so other projects can copy it. |
| 3. Reference workflow 2 | An add-on for projects that already release. It runs after their existing build and adds signing, SBOM, provenance and a Zarf package, one step at a time. |
| 4. User verification guide | Step-by-step checks, online and fully offline, plus a list of exactly which files must travel together into an airgap. |
| 5. Upstream contributions | Issues and pull requests in at least one OpenSSF pilot project. |

---

## 12. 12-Week Timeline

Week 1 starts on 4 January 2027 and week 12 ends on 26 March, which leaves a month of buffer before the term ends on 30 April.

![Work plan by week](docs/images/timeline.png)

| Week | Work | Output |
| :--- | :--- | :--- |
| 1 | Read Zarf's package create, sign, publish and deploy code paths. Read Sigstore docs on bundles, trusted roots and offline verification. Agree how we work together. | Notes, working setup |
| 2 | Survey 3–4 OpenSSF projects: what they ship, sign, publish and document. Fill in the survey table. | Survey table with gaps |
| 3 | First draft of the secure release guide: versions and digests, what to sign, which evidence, where to publish, and how to handle metadata that changes after release, like vulnerability scans and VEX. | Guide draft v1 |
| 4 | Design both workflows step by step, with inputs and outputs. Choose the first pilot with my mentor. | Workflow designs, pilot chosen |
| 5 | Turn the proof of concept into reference workflow 1 in a public example repo. Pin all versions. | Workflow 1 running |
| 6 | Act as a new user: follow only the published docs to verify a release, fix every gap. Start offline tests early. | Docs-only check passed |
| 7 | Build workflow 2 as a reusable workflow. Run it on a fork of the pilot project. | Workflow 2 on the pilot fork |
| 8 | Full offline test with networking switched off: verify, then deploy. Write the list of files that must travel together. | Offline checklist |
| 9 | Open issues in the pilot project describing the gaps and the proposed steps. | Issues opened |
| 10 | First small upstream PR (for example signing), then respond to review. | PR 1 in review |
| 11 | Next PRs (SBOM, provenance, verify docs). Second pilot if time allows. | More PRs |
| 12 | Finish the guide, both examples and the user guide. Demo to the Zarf community. | Final guide, examples, demo |

---

## 13. Testing and Success Criteria

### How I will test it
*   **Docs only:** every user test follows only the published docs, never my own memory of how I built it.
*   **Things that must fail:** a changed package, a wrong signer and a missing trust file must all be rejected. My proof of concept already tests the first two.
*   **Real offline:** verify and deploy with the network really switched off, not just simulated.
*   **Pinned versions:** every tool and action is pinned, so anyone can repeat the results.

### How we will know it worked
*   A person who has never seen the project can verify a release using only the published docs.
*   Verification and deploy work in an environment with no network, using only the files in the release.
*   A changed package and a wrong signer are rejected, and the docs say exactly what each error means.
*   At least one OpenSSF project has merged, or is reviewing, a change from this work.

---

## 14. Risks

| Risk | What I will do |
| :--- | :--- |
| Pilot maintainers are busy and reviews are slow | Pick active projects, open issues early (week 9 at the latest), keep PRs small. If a PR stalls, show the result on a fork and keep the PR open. |
| Offline keyless verification is harder than expected | Start offline tests in week 6, not week 8. If keyless can't fully work offline, document key-based signing as the offline path. |
| The guide only makes sense for one tool | Write the guide around what to publish and why. Keep GitHub Actions and Zarf specifics in the examples. |
| Zarf, cosign or GitHub change during the term | Pin versions and write them down in every example. |

---

## 15. My View on the Open Design Questions

These are my starting points. I expect to change some of them after talking with my mentor.

*   **Choosing pilots:** projects that ship container images or Helm charts and have active maintainers. First record what each one publishes today, then suggest changes.
*   **How to sign:** keyless signing in CI, so maintainers have no long-lived key to protect. Key-based signing documented as a fallback.
*   **Where evidence lives:** next to the artifacts in the registry, and also inside the Zarf package, so both online and offline users have it.
*   **Offline trust:** ship the trusted root with the package, and document when users should refresh it.
*   **Adoption:** every step can be added on its own, after the existing build, without changing how the project builds.

---

## 16. Staying in Touch

I will send a short written update every week: what I finished, what is next, and where I am stuck. I will also share progress in the Zarf community channels and meetings, and change the plan wherever my mentor's experience says I should.

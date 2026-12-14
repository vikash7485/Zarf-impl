## Zarf: Secure Software Delivery for OpenSSF Projects
**Applicant:** Vikash Kumar  
**GitHub:** [vikash7485](https://github.com/vikash7485)  
**Email:** vikashkrr73@gmail.com  
**Term:** LFX Mentorship, Winter 2027 (Jan–Apr 2027)  
**Mentor:** Brandt Keller  
**Program page:** [LFX Mentorship – Zarf](https://mentorship.linuxfoundation.org/programs/e8f6ac3e-fd43-47d2-b0e0-a5ae4a7d3eaa)

## Table of Contents
1. [Prior Work](#1-prior-work)
2. [Understanding the Problem: Trusting a Release](#2-understanding-the-problem-trusting-a-release)
3. [Proposed Design: From Release to Verified Deployment](#3-proposed-design-from-release-to-verified-deployment)
4. [Action Plan: The Producer Side](#4-action-plan-the-producer-side)
5. [Action Plan: The Consumer Side](#5-action-plan-the-consumer-side)
6. [Action Plan: Working Upstream](#6-action-plan-working-upstream)
7. [12-Week Implementation Plan](#7-12-week-implementation-plan)
8. [Testing & Validation Strategy](#8-testing--validation-strategy)
9. [Risks and Mitigations](#9-risks-and-mitigations)
10. [Core Deliverables & Stretch Goals](#10-core-deliverables--stretch-goals)

---

## 1. Prior Work

### Open source delivery work
I contribute to [PipeCD](https://github.com/pipe-cd/pipecd), a CNCF continuous delivery project, with **10 merged pull requests** and 2 in review ([all PRs](https://github.com/pipe-cd/pipecd/pulls?q=is%3Apr+author%3Avikash7485)). The most relevant:

*   **Image references and registries:** Fixed container image parsing for registries with a port in the Lambda deployment ([#7613](https://github.com/pipe-cd/pipecd/pull/7613), merged), then followed the same bug into the Cloud Run and v0 Kubernetes code paths ([#7633](https://github.com/pipe-cd/pipecd/pull/7633), in review). Release artifacts are found through exactly these references, so getting them right matters for verification too.
*   **Deploy engine behaviour:** Scoped pipeline stage timeouts to their own stage in pipedv1 ([#7688](https://github.com/pipe-cd/pipecd/pull/7688), merged), and made pipedv1 report a failure when the planner cannot prepare the deploy source, instead of failing silently ([#7649](https://github.com/pipe-cd/pipecd/pull/7649), in review).
*   **Web UI fixes and tests:** Several bug fixes and unit tests in the PipeCD web UI, for example [#7276](https://github.com/pipe-cd/pipecd/pull/7276) and [#7145](https://github.com/pipe-cd/pipecd/pull/7145).

### Hands-on with Zarf
Before applying, I set up Zarf on a local kind cluster, ran `zarf init`, built and deployed one of the example packages from the Zarf repository, rebuilt it with a cosign signing key, verified the signed package with the public key before deploying it, and inspected the SBOM that Zarf generates.

### Prototype of reference workflow 1
I then built a [small working prototype](README.md#prototype) in this repository. A GitHub Actions workflow builds a Go service into an image, signs it with cosign keyless, attaches an SPDX SBOM and SLSA provenance, packages the exact image digest with Zarf v1.1.0, signs the Zarf package keyless, attests the package file and publishes it. A second job then verifies everything inside a container with **no network at all**, using only the release files, and checks that a wrong signer and a changed file are rejected.

### Gaps I Found
*   **Two integrity checks, two answers:** appending bytes to the package file makes its provenance check fail, but `zarf package verify` still passes, because Zarf checks the package's signature and its own internal checksums, not the bytes of the archive file. Changing `images/oci-layout` inside the package is rejected by Zarf. A consumer running only one of the two checks is checking something different, so release docs must say which to run and why.
*   **Trust material in two shapes:** `gh attestation trusted-root` writes several roots as JSON Lines, while Zarf takes one `TrustedRoot` JSON. The prototype ships both. Every extra file is one more thing to forget when carrying a release into an airgap.
*   **An easy flag mistake:** `zarf package deploy --verify always` fails with "accepts at most 1 arg(s)", because the flag's value is optional and must be written `--verify=always`. Consumer docs have to get this exact detail right.

### What this taught me
*   **Zarf can only carry what the upstream project publishes.** If a project does not sign its images or publish SBOMs and provenance, there is nothing for the consumer to verify, however good the packaging is.
*   **Verification has two layers.** The Zarf package can be signed as a whole, but each artifact inside it also has its own origin. A consumer needs to trust both: "this is the package the project released" and "each image in it was built by the project's pipeline".
*   **Offline changes what "verify" means.** Keyless signatures are normally checked against Sigstore's public services. In an airgapped environment, everything needed for that check has to be carried in with the release.

---

## 2. Understanding the Problem: Trusting a Release

A release is where a project hands its software to the people who deploy it. A single release may contain binaries, container images, Helm charts, SBOMs and signatures. The people deploying it need to answer three questions before they deploy:

1.  **What belongs together?** Which artifacts make up this release, at which exact versions and digests?
2.  **Where did it come from?** Was each artifact built by the project's own pipeline, from the expected source?
3.  **Can I check it myself?** Can I verify all of this using only the project's documentation, including in an environment with no internet access?

Today, many projects answer these questions partly or not at all, and each in its own way. This project produces a release process that answers all three, shows it working, and helps OpenSSF projects adopt it.

---

## 3. Proposed Design: From Release to Verified Deployment

```mermaid
graph TD
    subgraph SG1 [Producer: project release pipeline]
        SRC[Tagged source]
        BUILD[Build artifacts]
        SIGN["Sign artifacts (cosign keyless)"]
        EVID["Evidence: SBOM (Syft) + provenance (SLSA)"]
        PKG["Zarf package: artifacts + evidence"]
        PKGSIGN[Sign Zarf package]
        PUB[Publish to OCI registry + release page]
    end

    subgraph SG2 [Consumer: connected side]
        PULL[Pull package]
        VERIFY1[Verify package and artifact signatures]
        BUNDLE["Collect trust material: bundles + trusted root"]
    end

    subgraph SG3 [Consumer: airgapped side]
        CARRY[Carry package + trust material]
        VERIFY2[Verify offline]
        DEPLOY[zarf package deploy]
    end

    SRC --> BUILD --> SIGN --> EVID --> PKG --> PKGSIGN --> PUB
    PUB --> PULL --> VERIFY1 --> BUNDLE --> CARRY --> VERIFY2 --> DEPLOY
```

### The "Verify Using Only the Docs" Rule
Every step a consumer takes must be written in the project's own documentation. During testing I will follow only those documents, never my own knowledge of how the release was built. If a step cannot be done from the docs, that is a gap to fix.

---

## 4. Action Plan: The Producer Side

### 4.1 Reference Workflow 1: A New Release Process
For projects that do not yet have a release process, a GitHub Actions workflow that runs on a version tag and:

*   **Builds** the project's artifacts and pushes container images by digest, not only by tag.
*   **Signs** each artifact with Sigstore keyless signing, so the signature is tied to the workflow's identity (repository, workflow and ref) instead of a long-lived key that maintainers must protect.
*   **Records evidence:** an SBOM for each artifact with Syft, and SLSA build provenance with GitHub's attestation action.
*   **Packages** the artifacts into a Zarf package, signs the package, and publishes it to an OCI registry.
*   **Publishes** a release page that lists every artifact, its digest, and the exact commands to verify it.

### 4.2 Reference Workflow 2: An Add-on for Existing Pipelines
For projects that already build and publish releases:

*   **No change to how they build.** The add-on runs after the project's existing build-and-publish steps and works from the published digests.
*   **Small steps, one at a time.** Signing, SBOMs, provenance and the Zarf package are separate jobs, so a project can adopt one step and add the rest later.
*   **Pilot-tested.** The add-on is validated against at least one real OpenSSF project's pipeline before it is written up.

### 4.3 Secure Release Best Practices
A short guide, independent of any one tool, covering: versioning and immutable digests, what to sign and how, which evidence to publish, where to publish it, and how to document verification for consumers. Zarf is shown as one way a downstream consumer carries the release and its evidence into a deployment environment.

---

## 5. Action Plan: The Consumer Side

### 5.1 Connected Verification
Starting from a published release and its documentation only:

*   Find the release and the full list of artifacts that belong to it.
*   Verify the Zarf package signature, then each artifact's signature against the expected workflow identity.
*   Check the SBOM and provenance for each artifact.

### 5.2 Offline Verification and Deployment
The core experiment of the project: find out exactly what must travel together.

*   **Trust material:** the signature bundles (signature, certificate and transparency log proof) and the Sigstore trusted root needed to verify keyless signatures with no network.
*   **Test it for real:** move the package and trust material into an environment with networking switched off, verify there, and deploy with `zarf package deploy`.
*   **Write down the result:** a checklist of exactly which files are needed, which are optional, and what fails if one is missing.

---

## 6. Action Plan: Working Upstream

### 6.1 Choosing Pilots
*   Look for OpenSSF projects whose releases are used to deploy or run software, for example projects that ship container images or Helm charts.
*   For each candidate, record what it publishes today: artifacts, signatures, SBOMs, provenance and verification docs.
*   Choose the first pilot with the mentor, preferring a project whose maintainers are active and open to release changes.

### 6.2 Contributing Changes
*   **Issue first:** open an issue describing the concrete gap and the proposed change, following each project's contribution rules.
*   **Then pull requests:** covering release automation, published assets and evidence, and consumer documentation, including offline steps where they apply.
*   **Second pilot:** if time allows, take one with a different release model (for example a CLI binary rather than container images).

---

## 7. 12-Week Implementation Plan

Dates assume week 1 starts on 4 January 2027, which puts the end of week 12 on 26 March, leaving buffer before the term ends on 30 April.

```mermaid
gantt
    title Zarf Secure Delivery 12-Week Roadmap (2027)
    dateFormat YYYY-MM-DD
    axisFormat %d %b

    section Phase 1 Learn and Survey
    Zarf packaging and Sigstore deep dive :p1, 2027-01-04, 14d
    Survey OpenSSF release processes      :p1b, 2027-01-11, 7d

    section Phase 2 Design
    Best practices draft                  :p2, 2027-01-18, 14d
    Design both workflows                 :p2b, 2027-01-18, 14d

    section Phase 3 Build and Validate
    Standalone workflow                   :p3, 2027-02-01, 14d
    Consumer verification                 :p3b, 2027-02-08, 7d
    Add-on workflow and pilot             :p4, 2027-02-15, 14d
    Offline verify and deploy             :p4b, 2027-02-22, 7d

    section Phase 4 Upstream and Deliver
    Upstream issues and PRs               :p5, 2027-03-01, 21d
    Publish guide and examples            :p6, 2027-03-22, 5d
```

### Roadmap Summary

| Phase | Weeks | Focus Area | Key Deliverable |
| :--- | :--- | :--- | :--- |
| **Phase 1** | 1–2 | Learn & Survey | Zarf and Sigstore notes, and a survey of how 3–4 OpenSSF projects release today |
| **Phase 2** | 3–4 | Design | Draft best-practices guide and the design of both reference workflows |
| **Phase 3** | 5–8 | Build & Validate | Both workflows working, consumer verification tested, offline deploy proven |
| **Phase 4** | 9–12 | Upstream & Deliver | Upstream issues and PRs, published guide, examples and verification steps |

### Staying in Touch
*   **Weekly update:** a short written note to the mentor on what is done, what is next and what is blocked.
*   **Zarf community:** share progress in the Zarf community channels and meetings.

---

### Phase 1: Learn and Survey

#### Weeks 1–2: Zarf, Sigstore and Today's Releases
**Tasks:**
- Study Zarf's packaging model: how packages are created, signed, published to OCI and deployed. The prototype already runs, so this starts from working code.
- Study cosign keyless signing, signature bundles, trusted roots and offline verification.
- Survey how 3–4 OpenSSF projects publish releases today: what they sign, what evidence they publish, how they document verification.

**Deliverables:**
- Short notes on the Zarf and Sigstore features the workflows will use.
- A survey table of the chosen projects and their gaps.

### Phase 2: Design

#### Weeks 3–4: Best Practices and Workflow Design
**Tasks:**
- Draft the secure release best practices.
- Design both reference workflows, step by step.
- Agree the first pilot project with the mentor.

**Deliverables:**
- Best-practices draft for mentor review.
- Workflow designs, with diagrams.
- Chosen first pilot.

### Phase 3: Build and Validate

#### Weeks 5–6: Standalone Workflow and Consumer Check
**Tasks:**
- Build reference workflow 1 in a public example repository.
- Publish a test release and its Zarf package.
- Follow only the published docs to find, retrieve and verify the release.

**Deliverables:**
- Working standalone workflow.
- Consumer verification walkthrough, with any doc gaps fixed.

#### Weeks 7–8: Add-on Workflow, Pilot and Offline Test
**Tasks:**
- Build reference workflow 2 on top of an existing pipeline.
- Validate it against the pilot project's pipeline.
- Run the offline test: verify and deploy with networking switched off.

**Deliverables:**
- Working add-on workflow, validated with the pilot.
- Offline checklist: exactly which files must travel together.

### Phase 4: Upstream and Deliver

#### Weeks 9–11: Upstream Contributions
**Tasks:**
- Open issues in pilot projects describing concrete gaps and proposed changes.
- Submit pull requests for release automation, published evidence and consumer docs.
- Respond to maintainer feedback, and take on a second pilot if it uses a different release model.

**Deliverables:**
- Upstream issues and pull requests in at least one OpenSSF project.

#### Week 12: Publish
**Tasks:**
- Finalise the guide, both examples and the consumer verification steps.
- Present the results to the Zarf community.

**Deliverables:**
- Published guide, examples and verification steps.
- Final presentation.

---

## 8. Testing & Validation Strategy

1.  **Docs-only verification:** every consumer test follows only the published documentation.
2.  **Negative tests:** verification must fail on purpose for a tampered artifact, a wrong signer identity and a missing piece of trust material.
3.  **Real offline test:** verify and deploy with networking switched off, not just simulated.
4.  **Pinned versions:** pin tool and action versions in the workflows, so results can be repeated.
5.  **Mentor and maintainer review:** review the design and guidance before anything is proposed upstream.

---

## 9. Risks and Mitigations

### 9.1 Pilot Maintainers Have Little Time
*   **The Risk:** Upstream changes wait a long time for review.
*   **Mitigation:** Pick pilots with active maintainers, open issues early (by week 9 at the latest), and keep each pull request small.
*   **Fallback:** If a pilot stalls, show the add-on workflow on a fork of that project and document the result, while the upstream PR stays open.

### 9.2 Offline Verification Is Harder Than Expected
*   **The Risk:** Some tools still need network access during keyless verification, or the trust material is hard to package.
*   **Mitigation:** Start testing offline in week 6, not week 8, so problems show up early.
*   **Fallback:** Document key-based verification as the offline path and record exactly what keyless verification still needs.

### 9.3 Guidance Becomes Tied to One Tool
*   **The Risk:** The best practices only make sense for GitHub Actions or for Zarf.
*   **Mitigation:** Write the guide around what to publish and why, and keep tool-specific steps in the examples.

### 9.4 Tool Changes During the Term
*   **The Risk:** Zarf, cosign or GitHub's attestation features change between versions.
*   **Mitigation:** Pin versions and note them in every example.

---

## 10. Core Deliverables & Stretch Goals

### Core Deliverables
1.  **Secure Release Best Practices:** a published guide.
2.  **Reference Workflow 1:** a standalone release process, working end to end in a public repository.
3.  **Reference Workflow 2:** an add-on for an existing pipeline, validated with at least one OpenSSF pilot.
4.  **Consumer Verification Guide:** including fully offline verification and deployment.
5.  **Upstream Contributions:** issues and pull requests in at least one OpenSSF project.

### Stretch Goals
1.  **Second pilot:** a project with a different release model.
2.  **Reusable workflow:** package workflow 2 as a reusable GitHub Actions workflow that other projects can call in one line.

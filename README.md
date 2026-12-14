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

## Plan at a glance

| Phase | Weeks | Focus | Key deliverable |
| :--- | :--- | :--- | :--- |
| 1 | 1–2 | Learn & survey | Notes on Zarf and Sigstore, survey of how OpenSSF projects release today |
| 2 | 3–4 | Design | Best-practices draft, design of both workflows, first pilot chosen |
| 3 | 5–8 | Build & validate | Both workflows working, consumer verification and offline deploy tested |
| 4 | 9–12 | Upstream & deliver | Upstream issues and PRs, published guide and examples |

## About me

I'm Vikash Kumar, a second-year B.Tech Computer Science (AI/ML) student at Medhavi Skills University.
I contribute to [PipeCD](https://github.com/pipe-cd/pipecd), a CNCF continuous delivery project, with
[10 merged pull requests](https://github.com/pipe-cd/pipecd/pulls?q=is%3Apr+author%3Avikash7485).

- GitHub: [vikash7485](https://github.com/vikash7485)
- LinkedIn: [vikash-k-4660b0384](https://www.linkedin.com/in/vikash-k-4660b0384/)
- Email: vikashkrr73@gmail.com

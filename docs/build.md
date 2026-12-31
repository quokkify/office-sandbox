# 🔄 Build and release

> One workflow builds, tests and publishes `ghcr.io/quokkify/office-sandbox`.

- ✅ Native builds on `ubuntu-24.04` and `ubuntu-24.04-arm`
- ✅ Hub and pull request code run only with a read-only token
- ✅ Each pushed per-architecture image is byte-for-byte the tested one
- ✅ A new `:office` digest always means new content

[`.github/workflows/build.yml`](../.github/workflows/build.yml) runs on pull requests, pushes to `main`,
every Saturday at 03:00 UTC, and on manual dispatch (optional `force`).

---

## 🧱 Jobs

```text
meta → build-test (amd64, arm64) → publish (main only)
                    ↘ report-failure (on failure, main only)
```

| Job              | Permissions                    | What it does                                                                 |
| ---------------- | ------------------------------ | ---------------------------------------------------------------------------- |
| `meta`           | none                           | Picks the immutable tag and creation time once for both architectures        |
| `build-test`     | read                           | Builds, tests, measures and compares the candidate; uploads it on `main`     |
| `publish`        | `packages: write`              | Pushes tested archives by digest and moves the tags if the content changed   |
| `report-failure` | `issues: write`                | Opens or comments on a `build-failure` issue                                 |

### build-test

1. `tests/public-boundary.sh` and `tests/ci-publish.sh` (the publishing rules against a fake registry).
2. Build of the `office` target with `--pull` into one archive (a `docker load` tar that is also an OCI layout). Push, schedule and dispatch builds use no layer cache, so apt packages are refreshed.
3. Record the manifest and config digests before any hub code runs, then load the archive.
4. Hub contract test: `skills/productivity/office-sandbox/tests/contract.sh` from `quokkify/skills` at `HUB_REF`.
5. `office-selftest` under the reduced flag set a consumer uses (contract point 4).
6. `tests/composition.sh`: the composition shows every kind of change, and a new version label is not one.
7. Size budget.
8. Composition snapshot (contract settings, Dockerfile instructions, `dpkg-query -W`, `pip freeze`, and mode, owner and sha256 of everything under `/usr/local`), compared with the published `:office` pulled anonymously, kept as an artifact.
9. On `main` only: upload the tested archive. Nothing is pushed here.

### publish

- Runs no hub code, only the `ci/` scripts of its own commit.
- Stops without failing when its commit is no longer the head of `main`.
- Pushes each archive by digest with `skopeo copy --preserve-digests`: the archive must carry the recorded digests, the registry must serve the same ones, and both images must carry the run's version label.
- Moves the tags when the composition changed on any architecture, `force` is set, or `:office` does not exist yet: one `docker buildx imagetools create` builds the index and sets both tags.
- With no change it succeeds and leaves the tags alone.

---

## 🔐 Trust

- Pull request code and hub code only ever run with a read-only token.
- The registry write token exists only in `publish`.
- Outside pull requests, `main` and the hub at `HUB_REF` are trusted, so `HUB_REF` should point at a protected ref.
- Third-party actions are pinned by commit SHA with a version comment; `quokkify/ci-kit` workflows and actions follow the template's tag pin (`@v4.3.7`, as in the skills hub), moved by `ci-kit update`.

| Variable  | Default | Purpose                                                                   |
| --------- | ------- | ------------------------------------------------------------------------- |
| `HUB_REF` | `main`  | Hub ref for the contract test; a feature branch only until the hub change merges (currently `feat/office-sandbox`) |

---

## 🔁 Re-runs

| Action                               | Result                                                                                 |
| ------------------------------------ | -------------------------------------------------------------------------------------- |
| Re-run an old run                    | Publishes nothing: its commit is no longer the head of `main`                          |
| "Re-run failed jobs" on the latest   | Reuses the tested archives and version; works within one day (archive retention)       |
| Full re-run of the latest            | Rebuilds with new digests; same UTC day → nothing to publish, or fails at the dated tag |

The dated tag is never moved to another image. When the registry does not clearly answer whether
it exists, publishing stops, also with `force`.

---

## 🚀 First publication

`build-test` reads `:office` anonymously, so for a package that was never pushed it only learns "unknown".
`publish` decides after pushing the digests: "not found" for `:office` means "not published yet" and publishes.
A plain first push to `main` therefore publishes without `force`. Any other registry answer fails the build;
a manual run with `force` then publishes after the same checks.

> One-time step: set the package visibility to **public**. The launcher pulls `:office` anonymously,
> and until then the next build fails because `build-test` cannot read `:office`.

---

## 📏 Size budget

The unpacked image may be at most **750 MB**, measured by `ci/size-budget.sh` as `du -sxm /` run as root
inside the candidate (first measurement: 667 MB on arm64). Exceeding it fails the build.
Raising it is a deliberate pull request that changes `SIZE_BUDGET_MB` in the workflow.

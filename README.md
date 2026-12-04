# office-sandbox

A plain runtime image for reading, converting and checking office documents
(xlsx, docx, pptx, pdf) that may be untrusted. It holds packages and a little
shared glue, nothing else: no launcher, no agent logic, no network access at
run time. The isolation is applied from outside by the `office-run` launcher of
the `office-sandbox` skill in [`quokkify/skills`](https://github.com/quokkify/skills)
(`skills/productivity/office-sandbox`), which is the only place the
`docker run` flags live.

Published as `ghcr.io/quokkify/office-sandbox` for `linux/amd64` and `linux/arm64`.

## What is inside

- Debian `trixie-slim`, pinned by digest.
- Python 3 in a virtual environment at `/opt/venv` with the four direct
  libraries pinned to exact versions in [`requirements.txt`](requirements.txt):
  `openpyxl`, `python-docx`, `python-pptx`, `pypdf`. They are updated by pull
  request. Their own dependencies (such as `lxml` and `pillow`) and the Debian
  packages are not locked: the weekly rebuild refreshes them. Every change of
  either kind is part of the composition comparison below and is therefore
  visible.
- Headless LibreOffice (`calc`, `writer`, `impress`, the `-nogui` packages),
  installed without recommended packages and without Java.
- Fonts: Liberation, Carlito, Caladea, DejaVu.
- `pdftoppm` from `poppler-utils`, for rendering PDF pages to images.
- `/usr/local/bin/soffice`: a wrapper that runs LibreOffice headless with a
  throwaway profile in `/tmp`, so it works under any uid. The profile makes
  LibreOffice recalculate xlsx files on load (proved by the self-test); the
  same setting is applied to ods. Cells with volatile functions or external
  references get values computed at load time inside the sandbox.
- `/usr/local/bin/office-selftest`: decides whether the image is fit; no
  arguments, exit 0 means fit.

Everything that is not a package comes from [`rootfs/`](rootfs), copied as is.

## Image contract

The launcher relies on these properties; CI checks them on every build.

1. Works under any `uid:gid`, including one without an `/etc/passwd` entry, with
   a read-only root filesystem, no capabilities and no network; writes only to
   `/data` and `/tmp`.
2. The working directory is `/data`.
3. `PATH` has `python3` and `python` with the libraries from `requirements.txt`,
   and `soffice` (the wrapper).
4. `office-selftest` exits 0 under the launcher's flags and under the reduced
   set a consumer uses to vet a new image before switching to it.
5. OCI labels: `org.opencontainers.image.version` (the immutable tag, for
   example `office-20261205-r42`), `org.opencontainers.image.revision` (the
   commit), `org.opencontainers.image.created` and
   `org.opencontainers.image.source`.
6. The label `org.quokkify.office-sandbox.contract=<integer>`. It is raised only
   by a breaking change to points 1–4, and the launcher refuses an image whose
   number differs from its own.

A contract change takes two pull requests: first the image accepts both the old
and the new behaviour, then the launcher changes.

## Tags

| Tag | Property | Used for |
|---|---|---|
| `:office` | moving, always the latest tested image | the launcher and consumers |
| `:office-YYYYMMDD-rN` | immutable, one per real change; `N` is the workflow run number | rollback |

Both are multi-architecture indexes (amd64 and arm64). There is no `latest`.
The `core` build stage is not published.

## How the image is built

One workflow, [`.github/workflows/build.yml`](.github/workflows/build.yml), runs
on pull requests, on pushes to `main`, every Saturday at 03:00 UTC, and on
manual dispatch (with an optional `force`).

1. **meta** decides the run's immutable tag and creation time once, so both
   architectures and the index carry the same version.
2. **build-test**, once per architecture on a native runner (`ubuntu-24.04`,
   `ubuntu-24.04-arm`), with a read-only token on every event, because it runs
   code from the pull request and from the skills hub:
   - `tests/public-boundary.sh` (also on pull requests);
   - build of the `office` target with `--pull` into one archive (BuildKit's
     docker exporter: a `docker load` tar that is also an OCI image layout);
     scheduled, push and dispatch builds use no layer cache, so apt packages
     are refreshed;
   - the archive's manifest and config digests are recorded as job outputs
     before any hub code runs, then the archive is loaded for testing;
   - the hub's contract test, `skills/productivity/office-sandbox/tests/contract.sh`
     from `quokkify/skills` at the ref in the repository variable `HUB_REF`
     (default `main`), run against the candidate image;
   - `office-selftest` once more under the reduced flag set a consumer uses to
     vet a new image before switching to it (contract point 4);
   - the size budget (below);
   - a composition snapshot (`dpkg-query -W`, `pip freeze`, the sha256 of the
     `rootfs/` files and of every file under `/usr/local`, and the contract
     settings of the image config), compared with the same snapshot of the
     published `:office`, pulled anonymously, and kept as a run artifact;
   - outside pull requests, on `main`: the tested archive is uploaded as a run
     artifact. Nothing is pushed from this job.
3. **publish**, on `main` only, after both architectures passed. It is the only
   job with `packages: write`; it runs no hub code and only the `ci/` scripts
   of the run's own commit. It stops without publishing, and without failing,
   when the run's commit is no longer the head of `main`. Otherwise it pushes
   each tested archive by digest with `skopeo copy --preserve-digests` (the
   archive must carry the recorded digests, and the registry must then serve
   the same manifest and config digests), checks that both images carry the
   run's version label, and publishes when the composition changed on at least
   one architecture, or `force` was set, or `:office` does not exist yet: one
   `docker buildx imagetools create` builds the index and sets both tags. With
   no change it succeeds and leaves the tags untouched, so a new `:office`
   digest always means new content.
4. **report-failure**, when anything failed outside a pull request: opens an
   issue labelled `build-failure`, or comments on the open one.

A failure on either architecture publishes nothing: the index is always
complete and `:office` keeps pointing to the last good image. Re-running an old
run publishes nothing, since its commit is no longer the head of `main`.
"Re-run failed jobs" on the latest run reuses the tested archives and the run's
version; the tested archives are kept for one day, so this works only within a
day of the run. A full re-run of the latest run rebuilds without cache and gets new
digests: on the same UTC day it either finds nothing to publish or fails loudly
at the dated tag, which is never moved to other images.

**Trust.** Pull request code and hub code only ever run with a read-only token;
the registry write token exists only in `publish`, and `report-failure` holds
`issues: write` on `main` only. On events other than pull requests,
the code on `main` and the hub at `HUB_REF` are trusted, so `HUB_REF` should
point at a protected ref (it is a feature branch only until the hub change
merges).

**First publication.** build-test reads `:office` without credentials, so for a
package that was never pushed (or is private) it only learns "unknown". The
publish job decides: after it has pushed the digests, the package exists and
the registry answers "not found" for a missing `:office`, which counts as "not
published yet" and publishes. A plain first push to `main` therefore publishes
without `force`. Any other registry answer fails the build; a manual run with
`force` then publishes anyway, after the same tests and checks.

One-time step after the first publication: set the package's visibility to
**public** (new organisation packages are private). The launcher pulls
`:office` anonymously, and until the package is public the next push or
scheduled run fails, because build-test cannot read `:office` to compare.

**Pinning.** Third-party actions are pinned by commit SHA with a version
comment. The first-party `quokkify/ci-kit` reusable workflows and actions in
the template-generated workflows follow the template's tag pin (`@v4.3.7`), as
in the skills hub; `ci-kit update` moves them.

**`HUB_REF`.** The contract test lives in `quokkify/skills`. While it exists
only on a branch of the hub, set the repository variable `HUB_REF` to that
branch (currently `feat/office-sandbox`); without the variable `main` is used.

### Size budget

The unpacked image may be at most **750 MB**. It is measured as the output of
`du -sxm /` inside a container of the candidate, run as root so that nothing is
skipped (`ci/size-budget.sh`); the first measurement was 667 MB on arm64.
Exceeding the budget fails the build. Raising it is a deliberate pull request
that changes `SIZE_BUDGET_MB` in the workflow.

### Updates

| What | Who | How it arrives |
|---|---|---|
| Debian base digest, `requirements.txt` versions, action pins | Renovate | pull request, same checks, merged by hand |
| LibreOffice, fonts, system libraries from apt | the weekly build | published only if the composition changed |
| Package set, wrapper, self-test | a person or an agent | pull request |

Nothing is merged automatically, neither Renovate updates nor proposed
capabilities.

## Proposing a capability

When a task needs something the image lacks:

1. Add the package: a Debian package to the `apt-get install` list in the
   [`Dockerfile`](Dockerfile), or a PyPI package with an exact version
   (`name==version`) to [`requirements.txt`](requirements.txt).
2. Add a check to [`office-selftest`](rootfs/usr/local/bin/office-selftest) that
   fails without the package.
3. If agents need to know how to use it, add a paragraph to the skill's
   `SKILL.md` in `quokkify/skills` in a separate pull request.

Rules for the pull request, which is public and is never merged automatically:

- Search open pull requests and issues for the same package first; if one
  exists, add a comment that it was needed again instead of opening another.
- The pull request contains the package line and the self-test check, on a
  branch named `agent/<package>` when an agent opens it.
- The text describes only the capability: which package, and which class of
  tasks it opens. It never contains file names, names of people, document
  contents, or the names of chats or servers.
- Packages come only from Debian and PyPI. No other apt repositories, URLs,
  local files or arbitrary build commands.

The [pull request template](.github/pull_request_template.md) holds this
checklist, and `CODEOWNERS` names the owner as reviewer. The repository itself
does not enforce the review: `main` must be protected by a ruleset that
requires a pull request, both `build-test` checks and a code-owner approval,
and automated contributors must use an identity that is not a repository
administrator, otherwise the review requirement can be bypassed. The owner
applies these settings when the repository is created.

## Working locally

```sh
docker build --target office -t office-sandbox:dev .
docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
  --security-opt no-new-privileges --user 12345:12345 office-sandbox:dev office-selftest
sh ci/size-budget.sh office-sandbox:dev 750
sh tests/public-boundary.sh
# from a checkout of quokkify/skills:
OFFICE_SANDBOX_IMAGE=office-sandbox:dev sh skills/productivity/office-sandbox/tests/contract.sh
```

## Repository tooling

The repository scaffolding (validation, gitleaks, CodeQL for workflows, pull
request title contract, template updates, Renovate presets) comes from
[`quokkify/ci-kit`](https://github.com/quokkify/ci-kit) modules `core`,
`security` and `renovate`; see [`docs/ci-kit.md`](docs/ci-kit.md).

## License

[MIT](LICENSE).

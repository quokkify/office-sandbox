# 📄 office-sandbox

> A plain runtime image for reading, converting and checking untrusted office documents.

- ✅ Opens xlsx, docx, pptx and pdf with Python libraries and headless LibreOffice
- ✅ Runs under any uid, with a read-only root, no capabilities and no network
- ✅ Holds packages and a little glue: no launcher, no agent logic
- ✅ Rebuilt weekly and published only when its contents change
- ✅ Multi-architecture: `linux/amd64` and `linux/arm64`

[![Build](https://img.shields.io/github/actions/workflow/status/quokkify/office-sandbox/build.yml?branch=main&label=build)](https://github.com/quokkify/office-sandbox/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## ⚡ Quick start

```sh
docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
  --security-opt no-new-privileges --user 12345:12345 \
  ghcr.io/quokkify/office-sandbox:office office-selftest
```

In normal use the image is started by the `office-run` launcher of the
`office-sandbox` skill in [`quokkify/skills`](https://github.com/quokkify/skills)
(`skills/productivity/office-sandbox`). The `docker run` flags live there only.

---

## 📦 What is inside

| Component     | Details                                                                                                                         |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| Base          | Debian `trixie-slim`, pinned by digest                                                                                          |
| Python        | Virtual environment at `/opt/venv`; `openpyxl`, `python-docx`, `python-pptx`, `pypdf` pinned in [`requirements.txt`](requirements.txt) |
| LibreOffice   | Headless `calc`, `writer`, `impress` (`-nogui`), no Java, no recommended packages                                               |
| Fonts         | Liberation, Carlito, Caladea, DejaVu                                                                                            |
| PDF rendering | `pdftoppm` from `poppler-utils`                                                                                                 |
| `soffice`     | Wrapper: headless, throwaway profile in `/tmp`, works under any uid; recalculates xlsx (proved by the self-test) and ods on load, so volatile functions and external references are computed inside the sandbox |
| `office-selftest` | No arguments; exit 0 means the image is fit                                                                                 |

Everything that is not a package comes from [`rootfs/`](rootfs), copied as is.

> Only the four direct Python libraries and the base digest are pinned, and they are
> updated by pull request. Their dependencies and the Debian packages are refreshed by the weekly rebuild;
> every change shows up in the composition comparison.

---

## 📜 Image contract

The launcher relies on these properties; CI checks them on every build.

1. Works under any `uid:gid` (even without an `/etc/passwd` entry), with a read-only root, no capabilities and no network; writes only to `/data` and `/tmp`.
2. The working directory is `/data`.
3. `PATH` has `python3` and `python` with the libraries from `requirements.txt`, and `soffice` (the wrapper).
4. `office-selftest` exits 0 under the launcher's flags and under the reduced set a consumer uses to vet a new image.
5. OCI labels: `org.opencontainers.image.version` (the immutable tag, e.g. `office-20261205-r42`), `.revision` (the commit), `.created`, `.source`.
6. Label `org.quokkify.office-sandbox.contract=<integer>`, raised only by a breaking change to points 1–4. The launcher refuses an image whose number differs from its own.

A contract change takes two pull requests: first the image accepts both behaviours, then the launcher changes.

---

## 🏷️ Tags

| Tag                   | Property                                         | Used for                   |
| --------------------- | ------------------------------------------------ | -------------------------- |
| `:office`             | moving, always the latest tested image           | the launcher and consumers |
| `:office-YYYYMMDD-rN` | immutable, one per real change (`N` = run number) | rollback                   |

Both are multi-architecture indexes. There is no `latest`, and the `core` build stage is not published.

---

## 🔄 How it is built

```text
pull request / push to main / Saturday 03:00 UTC / manual
      ↓
build + test on amd64 and arm64 (read-only token)
      ↓
self-test, hub contract test, 750 MB size budget
      ↓
compare composition with the published :office
      ↓
on main: push tested digests; move both tags if changed, forced or new
```

A failure on either architecture publishes nothing: the index is always complete and `:office` keeps pointing to the last good image.
See [Build and release](docs/build.md) for jobs, trust, re-runs and first publication.

| What changes                                  | Who              | How it arrives                         |
| --------------------------------------------- | ---------------- | -------------------------------------- |
| Base digest, `requirements.txt`, action pins  | Renovate         | pull request, merged by hand           |
| LibreOffice, fonts, system libraries          | weekly build     | published only if composition changed  |
| Package set, wrapper, self-test               | a person or agent | pull request                          |

Nothing is merged automatically.

---

## ➕ Proposing a capability

1. Add the package: a Debian package to `apt-get install` in the [`Dockerfile`](Dockerfile), or `name==version` to [`requirements.txt`](requirements.txt).
2. Add a check to [`office-selftest`](rootfs/usr/local/bin/office-selftest) that fails without the package.
3. If agents need usage notes, update the skill's `SKILL.md` in `quokkify/skills` in a separate pull request.

Rules for the pull request (public, never merged automatically):

- Search open pull requests and issues first; if one exists, comment instead of opening another.
- Only the package line and the self-test check; branch `agent/<package>` when an agent opens it.
- Describe only the capability. Never file names, people, document contents, chats or servers.
- Packages come only from Debian and PyPI: no other repositories, URLs, local files or build commands.

The [pull request template](.github/pull_request_template.md) holds this checklist and `CODEOWNERS` names the reviewer.

> The repository does not enforce review by itself. When the repository is created, the owner protects `main`
> with a ruleset requiring a pull request, both `build-test` checks and a code-owner approval, and automated
> contributors use an identity that is not an administrator. Otherwise the review can be bypassed.

---

## 💻 Local development

```sh
docker build --target office -t office-sandbox:dev .
docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
  --security-opt no-new-privileges --user 12345:12345 office-sandbox:dev office-selftest
sh ci/size-budget.sh office-sandbox:dev 750
sh tests/composition.sh office-sandbox:dev
sh tests/ci-publish.sh
sh tests/public-boundary.sh
# from a checkout of quokkify/skills:
OFFICE_SANDBOX_IMAGE=office-sandbox:dev sh skills/productivity/office-sandbox/tests/contract.sh
```

---

## 🔍 Project documentation

- [Build and release](docs/build.md)
- [Security policy](SECURITY.md)
- [ci-kit onboarding](docs/ci-kit.md) — repository tooling from [`quokkify/ci-kit`](https://github.com/quokkify/ci-kit) (`core`, `security`, `renovate`)

---

## 📄 License

office-sandbox is available under the [MIT License](LICENSE).

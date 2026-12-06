# 🔐 Security policy

> The image opens untrusted office documents in a disposable container with no network,
> a read-only root, no capabilities and an unprivileged user. The isolation flags live
> in the launcher in the skills hub, not in this image.

---

## ✅ Supported versions

| Tag                   | Fixes                            |
| --------------------- | -------------------------------- |
| `:office`             | yes                              |
| `:office-YYYYMMDD-rN` | no; kept for rollback, never rebuilt |

---

## 🚨 Reporting a vulnerability

Use GitHub's private vulnerability reporting for this repository. Do not open a public issue
with exploit details, credentials or real documents.

Include:

- the image tag or digest;
- reproduction steps with a synthetic document;
- the impact and any suggested mitigation.

A report is acknowledged as soon as practical; disclosure is coordinated once a fixed image is published.

---

## 🚧 Public content boundary

This repository is public. Never commit credentials, IP addresses outside the documentation ranges,
home directory paths, personal names, chat identifiers, or the names, contents or origin of real documents.
CI enforces part of this with `tests/public-boundary.sh` and gitleaks; the rest is the reviewer's job.

<!--
This repository is public. The title and every section below are public text.
Title: `type(scope): summary`, for example `feat(office): add <package> for <class of tasks>`.
-->

## Release note

<!-- For feat and fix: one paragraph on what the image can do now, or what was
broken and how it showed. Describe the capability, never the task that needed it. -->

## Migration

<!-- Only when the image contract changes (label org.quokkify.office-sandbox.contract):
the steps the launcher side must take. Delete otherwise. -->

## Description

<!-- For reviewers: what changed, why, and how it was tested. -->

## Checklist

- [ ] Every new package comes from Debian (a line in `Dockerfile`) or from PyPI with an exact version (`name==version` in `requirements.txt`); no other repositories, URLs or local files.
- [ ] `office-selftest` has a check that fails without the new package, and it passes with it.
- [ ] This text, the commits and the diff contain no file names of real documents, no names of people, no document contents, and no names of chats or servers.
- [ ] No credentials, tokens, IP addresses or home directory paths; `sh tests/public-boundary.sh` passes.
- [ ] The image contract in `README.md` is unchanged, or the contract label is raised and the Migration section says what changes.

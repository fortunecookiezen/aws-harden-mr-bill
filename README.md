# aws-harden-mr-bill

![aws-harden-mr-bill icon](icon/icon-128.png)

## AI Skill for hardening an Organization Master Billing Account

A Claude skill that helps a security analyst check an AWS Organizations management account against CIS AWS Foundations v5.0, AWS Foundational Security Best Practices, Well-Architected Security, SOC 2 and ISO 27001:2022. Phase 1 only reads settings; it never changes the account.

- [SKILL.md](SKILL.md): what the skill does, step by step
- [docs/role-profile.md](docs/role-profile.md): create the read-only `MrBillAudit` role and CLI profile the skill asks for
- [docs/hardening-baseline.md](docs/hardening-baseline.md): the 60 checks, runnable by hand in AWS CloudShell
- [scripts/run-baseline.sh](scripts/run-baseline.sh): runs every check with one profile and saves the output to `evidence/`

The skill uses the [Agent Toolkit for AWS](https://github.com/aws/agent-toolkit-for-aws) when it is installed (for AWS documentation lookups and AWS skills), but doesn't need it.

## Releases

Analysts run the skill from a release tag. After merging changes to `main`, a maintainer tags a release:

```bash
./tag_release.sh 0.1.0    # creates and pushes v0.1.0
```

The script refuses to run with uncommitted or untracked files, or if the tag already exists, and tags the newest commit on `origin/main`. Bump the **minor** version for any change that can change a result (adding, removing or rewording a check's command or pass condition, or changing the runner), the **major** version for a change that makes earlier evidence or results checklists incomparable (renumbered check IDs, a changed results format), and the **patch** version for documentation-only changes.

## Security scanning and evidence protection

- **Secrets and misconfigurations:** the `scan` workflow runs Trivy on every push and pull request to `main` and weekly. Results appear in the repository's Security tab, and the workflow fails if a secret (an access key, token or private key) is committed.
- **Audit evidence:** `evidence/` holds real account data and is git-ignored. The `no-audit-evidence` workflow fails any push or pull request that tracks a file under `evidence/`, and a local pre-commit hook blocks such a commit before it is made. Enable the hook once per clone:

  ```bash
  git config core.hooksPath .githooks
  ```

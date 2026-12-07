# aws-harden-mr-bill

![aws-harden-mr-bill icon](icon/icon-128.png)

## AI Skill for hardening an Organization Master Billing Account

A Claude skill that helps a security analyst check an AWS Organizations management account against CIS AWS Foundations v5.0, AWS Foundational Security Best Practices, Well-Architected Security, SOC 2 and ISO 27001:2022. Phase 1 only reads settings; it never changes the account.

- [SKILL.md](SKILL.md): what the skill does, step by step
- [docs/setup-and-cleanup.md](docs/setup-and-cleanup.md): **start here.** Create the role and profile, run the skill, then archive the output and remove everything afterwards
- [docs/role-profile.md](docs/role-profile.md): create the read-only `MrBillSkill` role and CLI profile the skill asks for
- [templates/](templates/): sample CloudFormation and Terraform for the `MrBillSkill` role (IAM Identity Center permission set or IAM role)
- [docs/hardening-baseline.md](docs/hardening-baseline.md): the 60 checks, runnable by hand in AWS CloudShell
- [scripts/run-baseline.sh](scripts/run-baseline.sh): runs every check with one profile and saves the output to `evidence/`

Each run produces:

- `results/<run>/results.md`: the filled-in checklist (Pass, Fail, Review, Unable or N/A for each check), with a link from every result to its evidence
- `evidence/<run>/`: the raw output, one or more files per check, and the full run log `run.log`

`<run>` is the run's start date and time, for example `2026-12-06-170138`, so several runs on one day are kept separately.

When a fix can't be made straight away (it needs an administrator, hardware MFA keys, an approval or a console step), the skill offers to draft a **remediation plan**, `remediation/<ID>-remediation-plan.md`, for an administrator to carry out later. Each plan lists the steps with their commands and an undo for each, an estimate of what the change adds to the AWS bill, and how to check the result. The skill never makes the changes itself. Plans follow [templates/remediation-plan-template.md](templates/remediation-plan-template.md).

## Quick start

1. **Administrator:** create the read-only `MrBillSkill` role in the management account with one of the [templates](templates/), for example:

   ```bash
   aws cloudformation deploy --stack-name mrbill-skill \
     --template-file templates/cloudformation/mrbill-skill-role.yml \
     --capabilities CAPABILITY_NAMED_IAM --parameter-overrides AnalystArn=<analyst-arn>
   ```

2. **Analyst:** create the `mrbill-skill` CLI profile, then ask Claude Code to audit the management account with it, or run `scripts/run-baseline.sh mrbill-skill`.
3. **Analyst:** open `results/<run>/results.md`. The runner prints the exact path.
4. **Afterwards:** archive `results/` and `evidence/` to your evidence store, delete the local copy, remove the profile, and have the administrator delete the stack (`aws cloudformation delete-stack --stack-name mrbill-skill`).

[docs/setup-and-cleanup.md](docs/setup-and-cleanup.md) has the full commands for every step, for IAM Identity Center or IAM roles, in CloudFormation or Terraform.

The skill uses the [Agent Toolkit for AWS](https://github.com/aws/agent-toolkit-for-aws) when it is installed (for AWS documentation lookups and AWS skills), but doesn't need it.

## Releases

Analysts run the skill from a release tag. After merging changes to `main`, a maintainer tags a release:

```bash
./tag_release.sh 0.1.0    # creates and pushes v0.1.0
```

The script refuses to run with uncommitted or untracked files, or if the tag already exists, and tags the newest commit on `origin/main`. Bump the **minor** version for any change that can change a result (adding, removing or rewording a check's command or pass condition, or changing the runner), the **major** version for a change that makes earlier evidence or results checklists incomparable (renumbered check IDs, a changed results format), and the **patch** version for documentation-only changes.

## Security scanning and protecting audit output

- **Secrets and misconfigurations:** the `scan` workflow runs Trivy on every push and pull request to `main` and weekly. Results appear in the repository's Security tab, and the workflow fails if a secret (an access key, token or private key) is committed.
- **Audit output:** `evidence/`, `results/` and `remediation/` hold real account data and are git-ignored. The `no-audit-evidence` workflow fails any push or pull request that tracks a file under any of them, and a local pre-commit hook blocks such a commit before it is made. Enable the hook once per clone:

  ```bash
  git config core.hooksPath .githooks
  ```

# aws-harden-mr-bill

![aws-harden-mr-bill icon](icon/icon-128.png)

## AI Skill for hardening an Organization Master Billing Account

A Claude skill that helps a security analyst check an AWS Organizations management account against CIS AWS Foundations v5.0, AWS Foundational Security Best Practices, Well-Architected Security, SOC 2 and ISO 27001:2022. Phase 1 only reads settings; it never changes the account.

- [SKILL.md](SKILL.md): what the skill does, step by step
- [docs/role-profile.md](docs/role-profile.md): create the read-only `MrBillAudit` role and CLI profile the skill asks for
- [docs/hardening-baseline.md](docs/hardening-baseline.md): the 60 checks, runnable by hand in AWS CloudShell
- [scripts/run-baseline.sh](scripts/run-baseline.sh): runs every check with one profile and saves the output to `evidence/`

The skill uses the [Agent Toolkit for AWS](https://github.com/aws/agent-toolkit-for-aws) when it is installed (for AWS documentation lookups and AWS skills), but doesn't need it.

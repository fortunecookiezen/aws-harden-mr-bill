---
name: harden-mr-bill
description: Audit an AWS Organizations management account (the master billing account, "Mr. Bill") against CIS AWS Foundations v5.0, AWS Foundational Security Best Practices, Well-Architected Security, SOC 2 and ISO 27001:2022 using only read-only checks, produce a filled-in results checklist, and draft remediation plans for an administrator to carry out later. Use when someone asks to audit, assess, baseline or harden an AWS management, payer or master billing account, or an AWS Organization's security guardrails. Uses the Agent Toolkit for AWS when it is installed, but does not require it.
---

# Harden Mr. Bill: management account baseline

This skill helps a security analyst with little security operations experience check an AWS Organizations **management account** against a set of best practices. Phase 1, this skill, **only reads settings**. It never changes the account. It can **draft remediation plans**: documents an administrator follows later, each change with an undo (Step 6).

The checks live in [docs/hardening-baseline.md](docs/hardening-baseline.md) (60 checks, IDs `MB-…`). Setting up the role and profile is covered in [docs/role-profile.md](docs/role-profile.md).

## Ground rules

1. **Read only.** Run only the commands in `docs/hardening-baseline.md`, or other `get`, `list` and `describe` calls. Never run a command that creates, changes or deletes anything, even if the analyst asks during this phase. Instead, record the change as a recommended fix in the results, and offer to draft a remediation plan (Step 6). Plans contain change commands for an administrator to run; never run them yourself.
2. **Management account only.** Stop if the profile is not signed in to the organization's management account.
3. **Never ask for access keys or secrets.** Credentials come from an AWS CLI profile the analyst sets up. If a session has expired, the analyst signs in again themselves.
4. **Evidence is sensitive.** Output includes account IDs, email addresses, user names and policies. Keep raw output in `evidence/`, the checklist in `results/` and remediation plans in `remediation/`. Git ignores all three, and a pre-commit hook and a CI check block them. Never send them to any outside service, and never commit them.
5. **Explain in plain language.** The analyst may be new to this. Say what each finding means and why it matters, not just the control ID.

## Step 1: Ask for the role profile

1. List the profiles on this computer:

   ```bash
   aws configure list-profiles
   ```

2. Ask the analyst which profile is their **read-only audit profile for the management account**. Offer the listed names as choices, plus "I don't have one yet".
3. If they don't have one, walk them through [docs/role-profile.md](docs/role-profile.md). Recommend option A, an IAM Identity Center permission set named `MrBillSkill`. Creating the role needs an administrator. Don't do it yourself: it is a change to the account. Wait until the profile exists.
4. Check the profile:

   ```bash
   aws sts get-caller-identity --profile <profile>
   aws organizations describe-organization --profile <profile> --query 'Organization.MasterAccountId' --output text
   ```

   - **Expired session or token:** ask the analyst to run `aws sso login --profile <profile>`. If the `signing-in-to-aws` skill is available, use it to guide them.
   - **Account doesn't match the management account:** stop and say so.

5. **Check that the role is really read-only.** Use the role name from the caller ARN. For an IAM Identity Center role, that is the part after `assumed-role/`, for example `AWSReservedSSO_MrBillSkill_…`.

   ```bash
   aws iam list-attached-role-policies --profile <profile> --role-name <role-name> --query 'AttachedPolicies[].PolicyName'
   aws iam list-role-policies --profile <profile> --role-name <role-name>
   ```

   The second command lists inline policies. Identity Center names them `AwsSSOInlinePolicy`. Mention any you find, because they can grant extra permissions. If the list of attached policies includes `AdministratorAccess`, `PowerUserAccess`, `AWSCloudShellFullAccess` or any `*FullAccess` policy, tell the analyst. The skill still only runs read-only commands, but a dedicated read-only role is safer, and its use shows up clearly in CloudTrail. Ask whether to continue or set one up first.

## Step 2: Look for the Agent Toolkit for AWS (optional)

The [Agent Toolkit for AWS](https://github.com/aws/agent-toolkit-for-aws) adds AWS skills and an AWS MCP server (`aws-mcp`) to Claude Code. The skill works fully without it. When it is present, use it for the things listed below.

**Detect it.** Look at the tools and skills available in this session:

| Part | How to recognize it | Use it for |
| --- | --- | --- |
| AWS MCP server, documentation tools | Tools from the `aws-mcp` server named `aws___search_documentation` and `aws___read_documentation` (some versions list them without the `aws___` prefix) | Confirm current AWS guidance, control IDs and service names when a result is unclear or a service has changed. Cite the page in the results notes |
| AWS MCP server, API tools | `call_aws` or `aws___run_script` from the `aws-mcp` server | Only after the identity check below. Use them for read-only follow-up questions, not for the evidence run |
| `aws-security` skill | Listed in available skills | Explaining Security Hub CSPM, GuardDuty, Inspector and Macie findings |
| `aws-iam` skill | Listed in available skills | Reviewing trust policies and admin access found by MB-IAM-07 and MB-IAM-12 |
| `aws-audit` skill | Listed in available skills | Producing a Word report, if the analyst wants one in addition to the results checklist |
| `aws-well-architected-review` skill | Listed in available skills | A full Well-Architected review, if the analyst asks for more than this baseline |
| `signing-in-to-aws` skill | Listed in available skills | Expired or missing credentials (Step 1) |

Tell the analyst in one line which parts you found, for example: "Agent Toolkit found: documentation tools and the aws-security skill. AWS API tools not connected."

**If `aws-mcp` is configured but not connected** (for example the error `Executable not found in $PATH: uvx`), tell the analyst it needs the `uv` tool ([installation guide](https://docs.astral.sh/uv/getting-started/installation/)) and a restart of Claude Code. Then carry on without it. Don't install anything yourself.

**Identity check before any account API call through the toolkit.** The toolkit's MCP server picks its own credentials, from `AWS_PROFILE` or its `--profile` setting, and may send unsigned requests when it has none. Before you use `call_aws` or `aws___run_script` for anything about the account:

1. Call STS `GetCallerIdentity` through the toolkit.
2. Compare the ARN with the one from Step 1.
3. **Only if they match**, use the toolkit's API tools, and only for read-only calls. If they don't match, or the call fails or is unsigned, use the toolkit for documentation only. Tell the analyst they can start Claude Code with `AWS_PROFILE=<profile> claude` to line them up.

**Evidence always comes from the AWS CLI.** Audit evidence must be saved as files the analyst can hand to an auditor. Even when the toolkit is available, run the checks with the AWS CLI (Step 3). Results from `aws___run_script` stay in the conversation and run in an AWS-hosted sandbox, so they are not evidence.

## Step 3: Run the checks

Run all checks with the runner script:

```bash
scripts/run-baseline.sh <profile>
```

The script stops before running anything if the profile doesn't work, isn't in the management account, or if the document contains any command that could change settings. Each run gets its own folders, named by its start date and time (`<run>`, for example `2026-12-06-170138`), so runs on the same day never overwrite each other. It writes one file per check to `evidence/<run>/`, a full log to `evidence/<run>/run.log`, and creates `results/<run>/` for the checklist. The script prints the run's folder names. It loops over every enabled Region, so it takes several minutes. Run it in the background and tell the analyst it's running.

If the analyst would rather run checks one at a time, or wants to run them in AWS CloudShell, point them to the document. Every check there can be pasted on its own after the setup block and MB-PRE-01.

## Step 4: Write the results

1. Read the log and the evidence files. Decide each check's result from the **Pass when** text in `docs/hardening-baseline.md`:
   - **Pass** or **Fail**
   - **N/A**, when it doesn't apply
   - **Unable**, when the check is manual, needs the security account or the console, or was blocked by `AccessDenied`. Name the missing permission.
   - **Review**, when the document asks for a judgment rather than pass or fail
2. Separate problems with the checks from problems with the account. If a command itself failed (a syntax error, or a CLI option that has changed), say so, and suggest a fix to `docs/hardening-baseline.md`. Don't count it against the account.
3. Write `results/<run>/results.md` with:
   - the account, the role used, the release tag or commit of the checks document, and a link to the run log
   - a count of each result
   - a short **Fix first** list: organization-wide and admin-access problems first
   - the full checklist table from the document, with Result and Notes filled in, naming the specific users, roles, buckets, policies and Regions involved, and an **Evidence** column
4. **Link every result to its evidence.** Use paths relative to the results file, so the links work in any markdown viewer and in a zipped copy of both folders: `[con-02](../../evidence/<run>/con-02-alternate-contacts.txt)`. A check's evidence files start with its ID in lower case without `MB-`, for example MB-CON-02 → `con-02-*`. If a check reads another check's output (its **Check** line names the check or file, for example MB-LOG-02 reads `log-01-trails.json`), link that file. For a check with no evidence at all (a manual or console check), write "manual" and say in Notes what the analyst should keep, such as a screenshot.
5. Use the toolkit's documentation tools, when they are available, to confirm anything you're unsure about. Never guess a control ID.

## Step 5: Report to the analyst

Give a short summary in the conversation:

- the counts
- the **Fix first** items, each in one plain sentence
- what you couldn't check, and who can, for example "needs the security account" or "needs the console"
- the path to `results/<run>/results.md`, which links to every evidence file

Don't make any fixes. Offer to draft remediation plans (Step 6) for the **Fix first** items, or for any failed check the analyst picks.

## Step 6: Draft remediation plans

A remediation plan is a document an analyst can hand to an administrator, who carries it out later, for example once hardware MFA devices arrive or a change is approved. Drafting a plan changes nothing in the account.

**When to offer one.** Whenever a fix comes up that can't be done right away, offer to draft a plan for it. Don't wait to be asked. This includes when:

- the analyst asks you to fix something. This skill never makes changes, so a plan is always the way forward;
- a fix needs an administrator, because the analyst's profile is read-only;
- a fix needs something that isn't ready yet: hardware MFA keys, a team mailbox, an approval or change ticket, a maintenance window, or another fix done first (for example, a working break-glass user before removing the old one);
- a fix must be done in the console or as the root user;
- a follow-up investigation of a finding ends in a recommendation, for example "delete this role".

Offer in one line, naming the check and the file, for example: "This has to wait for the security keys. Shall I draft `remediation/MB-ROOT-03-remediation-plan.md` so an administrator can do it later?" If the analyst says yes, draft it. If they say no, record the recommendation in the results notes instead. If the analyst asks for plans in general, draft one for each such item, and list them with their order and what each is waiting on.

1. **One plan per check:** `remediation/<ID>-remediation-plan.md`, for example `remediation/MB-ROOT-03-remediation-plan.md`. If the analyst asks for a plan that covers several checks, file it under the check it mainly fixes and list the others under **Related plans**. If a plan with that name exists, update it rather than writing a second one, and say what changed. Supporting documents, such as a runbook, go in `remediation/` too.
2. **Follow [templates/remediation-plan-template.md](templates/remediation-plan-template.md).** Every plan has: the finding with the specific users, roles and Regions; the end state; the cost (rule 7); prerequisites; numbered steps, each with a command or console path **and its undo**; read-only commands to confirm the change; a full rollback; and an empty record table for the administrator to fill in.
3. **Make the first command of each step save the current state** (for example `aws iam get-role … > backup.json`), so the undo has something to restore from.
4. **Base every detail on what you read.** Look up current settings with read-only calls before writing a step, and name what you found. Don't guess resource names, IDs or ARNs. Mark anything the administrator must fill in as `<placeholder>`.
5. **Put console steps where the CLI can't do it**: registering MFA security keys, the root user, and settings with no API. Never put passwords or keys on a command line.
6. **Order the steps so nobody gets locked out.** For example, create and test the new break-glass access before removing the old one. Say so in the plan.
7. **Estimate the cost.** Every plan has a **Cost** row and section: what the change adds to the AWS bill, one-time and per month, plus anything to buy, such as security keys. Say "No charge" plainly when it is free.
   - Read the current price from the service's AWS pricing page, and give the page and the date read. Don't quote prices from memory.
   - Look up the quantities with read-only calls: accounts, Regions and resources affected.
   - Where the profile can read Cost Explorer (`aws ce get-cost-and-usage`), use today's spend on the same service to calibrate. Give today's monthly figure too.
   - Give a range when usage can't be known in advance, and name the assumptions. Mention free trials and free tiers, how to see the real figure before a trial ends, and options that lower the cost.
   - The estimate is a guide for the decision, not a quote.
8. **Set the Status to Draft**, and name what the plan is waiting on. Tell the analyst the path to each plan, and that the plans stay on this computer.
9. **After the administrator has made the changes,** run the related checks again (or the whole baseline), and update the plan's **Status** to show the result.

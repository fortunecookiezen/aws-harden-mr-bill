# <ID>: <short title> — remediation plan

<!--
Template for remediation plans drafted by the harden-mr-bill skill.
Save a filled-in copy as remediation/<ID>-remediation-plan.md (for example
remediation/MB-ROOT-03-remediation-plan.md). The remediation/ folder is git-ignored
and blocked from commits: plans name real users, roles and account IDs.
Delete these comments in the filled-in copy.
-->

| | |
| --- | --- |
| Check | <ID> <check title> ([docs/hardening-baseline.md](<link to the check>)) |
| Account | <account ID> (management account of `<organization ID>`) |
| Finding from | [results/<date>/results.md](../results/<date>/results.md) |
| Drafted | <date>, by the harden-mr-bill skill for <analyst> |
| Performed by | An administrator of the management account |
| Status | **Draft**: waiting on <prerequisite, or "approval"> |
| Change risk | Low / Medium / High: <one sentence on what could go wrong> |
| Related plans | <other IDs whose plans depend on or follow this one> |

## What's wrong and why it matters

<Two or three sentences in plain language: what the check found (name the users, roles, buckets, Regions) and the risk if it stays this way.>

## What will change

<A short list of the end state. One line per change.>

## Before you start

- [ ] <Prerequisites: devices, access, a team mailbox, an approval, a maintenance window>
- [ ] Signed in as an administrator of the management account (`aws sts get-caller-identity` shows account <account ID>)
- [ ] Told the people affected: <who, and what they'll notice>

## Steps

Each step has a command (or console path) and its undo. Run them in order. Stop if a step fails, and don't continue to the next one.

### 1. <Step>

```bash
# Save the current state first
<command that writes a backup file>
# Change
<command>
```

**Undo:** `<command>`

### 2. <Step>

<...>

## Check it worked

```bash
<read-only commands, and what a good result looks like>
```

Then run the skill again: check <ID> should show **Pass**.

## Roll back everything

<The undo steps in reverse order, or "run each step's Undo, last step first".>

## Record

| | |
| --- | --- |
| Performed by | |
| Date | |
| Change ticket | |
| Result | |
| Notes | |

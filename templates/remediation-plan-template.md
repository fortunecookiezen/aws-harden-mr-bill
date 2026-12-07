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
| Finding from | [results/<run>/results.md](../results/<run>/results.md) |
| Drafted | <date>, by the harden-mr-bill skill for <analyst> |
| Performed by | An administrator of the management account |
| Status | **Draft**: waiting on <prerequisite, or "approval"> |
| Change risk | Low / Medium / High: <one sentence on what could go wrong> |
| Cost | <"No charge", or the estimate: one-time and per month, for example "About $2–$5 a month". Details in **Cost**> |
| Related plans | <other IDs whose plans depend on or follow this one> |

## What's wrong and why it matters

<Two or three sentences in plain language: what the check found (name the users, roles, buckets, Regions) and the risk if it stays this way.>

## What will change

<A short list of the end state. One line per change.>

## Cost

<!--
What the change adds to the AWS bill, and anything else that must be bought.
State "No charge" plainly when the service or feature is free.
-->

| Item | One-time | Per month | Basis |
| --- | --- | --- | --- |
| <service or item> | <$ or —> | <$ or —> | <price and quantity, for example "$0.003 per configuration item × about 150 a month"> |
| **Total** | | | |

- **Today:** <current monthly spend on the services involved, from Cost Explorer, if it can be read>
- **Prices:** <pricing page(s) and the date read>
- **Assumptions:** <counts of accounts, Regions and resources the estimate rests on, and how uncertain it is>
- **Free trial or free tier:** <if any, and how to see the real figure before it ends>
- **To lower it:** <options, if the cost matters>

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

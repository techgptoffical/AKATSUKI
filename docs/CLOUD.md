# AKATSUKI in the cloud

The agents can finish supported missions while the owner's PC and phone are switched off. Nothing here pretends to work: if the free
allowance is used up, a mission waits or pauses and says so.

## Where each part runs

| Part | Where | Why there |
|---|---|---|
| Deciding, writing, reviewing, research | Cloudflare Worker with a Workflow, in the owner's own free account | Durable: every finished step is stored and a failed step is repeated, not lost |
| Mission state, checkpoints, agents' notes, log, usage | Cloudflare D1 database, same account | Survives any restart. The Workflow holds no state of its own |
| Installing, building, testing, screenshots | GitHub Actions, in a private repository | A clean machine per run with no secrets on it |
| Looking at web pages, screenshots of them, live view | Cloudflare Browser Run, same account | A real Chrome that the owner can watch and take over. A browser, not a computer |
| AI | The owner's connected free providers, plus Cloudflare's own free AI | No model runs on the PC |

GitHub's terms allow Actions only for building and testing the software in that repository, not as a server and not as a remote desktop.
So no AI agent runs there. The Workflow pushes code, GitHub tests it, the Workflow reads the result.

## What it cannot do

- **Use the owner's PC.** Desktop work needs the PC to be on. Such tasks are refused at handover, by name.
- **Work without limit.** See the table below. Large missions take several days of free allowance or stay unfinished.
- **Merge, publish, send or buy anything.** Work ends as a pull request in a private repository, which only the owner merges.
- **Look at pictures.** Attached images are not sent. A mission that needs them stays on the PC.

## Free allowances (official pages, read on 2026-12-27)

| Service | Free allowance | AKATSUKI stops at | Beyond it |
|---|---|---|---|
| Workflows | 3,000 steps a day | 2,700 | Steps fail until 00:00 UTC |
| Workers | 100,000 requests a day, 10 ms processor time and 50 outside requests per run | 90,000 | Requests fail until 00:00 UTC |
| D1 | 5 million rows read and 100,000 rows written a day, 500 MB per database | 90 % | Queries fail until 00:00 UTC |
| Workers AI | 10,000 neurons a day | 9,000 | Refused on the free plan |
| Browser Run | 10 minutes a day, 3 browsers at once | 9 minutes | Refused until 00:00 UTC |
| GitHub Actions, private repositories | $12 of standard runners a month, about 2,000 Linux minutes, 500 MB of artifacts | 1,800 minutes | Blocked when the account has no payment method |

Sources: developers.cloudflare.com (workflows/reference/pricing and limits, workers/platform/limits, d1/platform/pricing and limits,
workers-ai/platform/pricing), docs.github.com (billing/concepts/product-billing/github-actions, actions/reference/limits, GitHub Terms for
Additional Products). Cloudflare's Workers page says the free plan needs no credit card. GitHub says that without a payment method usage
is blocked once the included amount is used.

An account that **does** have a payment method or a paid Cloudflare plan could be charged by the provider for use beyond these amounts.
AKATSUKI counts its own use and stops below them, but it cannot see other use of the same account. The Cloud page says this.

## Keys

- **Cloudflare token** (Workers Scripts edit, D1 edit, Account Settings read): stays on the PC, encrypted by Windows. Never sent to the cloud engine.
- **GitHub token** (fine-grained, only the repositories the owner picks: contents, actions, workflows, pull requests; plan read): on the PC,
  and as a Worker secret, because the cloud has to push while the PC is off.
- **AI keys:** each one is copied to a Worker secret only if the owner ticks it.
- **Cloud key:** 256 random bits made on the PC. The Worker answers nobody without it.

Why tokens and not a sign-in window: Cloudflare and GitHub both offer OAuth, but only to an application that its publisher has registered
with them, and Cloudflare also wants a verified domain before strangers may use it. AKATSUKI has neither yet. Their official pre-filled
token pages are the next best thing: the owner checks one page and copies one value. The GitHub token is limited to one repository on purpose.
Creating the repository through the API would need a token for *all* repositories, so the owner presses "Create repository" on a pre-filled page.

## Life of a mission

1. The app sends the goal, the plan so far, finished results, text attachments and the agents' instructions, then reads the mission back
   from the cloud and compares it. Only then does it say that the PC may be switched off.
2. `turn()` does one small piece of work, stores it in D1 and returns. The Workflow calls it again, or sleeps. Sleeping costs nothing.
3. Files go to the branch `akatsuki/<mission>`. GitHub runs `check.sh`. Faults go back to the engineer, at most three times.
4. Oversight reviews with the real test report in front of it. A pull request is opened. Nothing is merged.
5. The app fetches everything on the next start and the command agent reports.

A Workflow run ends itself after about 20 outside requests and starts the next one, to stay inside the free limit of 50. Every 15 minutes
a timer looks for missions whose run died and starts them again from the last stored step, at most four times.

## The browser

Agents open, follow links, scroll and look. They do not type or sign in. The same address rule holds as for reading: only public https addresses that a search, a page or the owner gave. A picture is kept for each step, at most 24 per mission. A session ends with its task, after 45 seconds without use (the page is opened again when the agent goes on), or after 240 seconds, and the 15-minute timer closes any that was left over.

`GET /mission/:id/view` gives the app a live address, valid for minutes and never written to disk. `POST /mission/:id/hands?on=1` makes the agent wait up to three minutes while the owner uses the mouse and keyboard; `on=0` gives it back. `GET /mission/:id/shot?n=` returns a recorded step.

If the owner's Cloudflare key may not add a browser, the engine is installed without it and agents read pages as text.

## Undelivered work

A model that does not send the files it was asked for is corrected twice, then another free model starts the step again (twice at most). If
nothing usable comes, the mission pauses and says which file is missing. Such a step is never marked as done.

## Tests

| Command | What it proves |
|---|---|
| `node cloud/test/unit.mjs` | The engine's rules with a real SQL database and scripted AI: limits, repairs, crashes, no double work |
| `node cloud/test/run.mjs` | The same program in Cloudflare's own local runtime (workerd), killed in the middle. The tests really run |
| `node cloud/test/run.mjs live` | The same with real free AI models |
| `tools/cloud_test.sh` | The app: connecting, installing, handing over, closed app, report, repair, leaving |
| `--tour <folder> quiet cloud <port>` | The Cloud page pressed like the owner would, with pictures (start `node cloud/test/cf.mjs <port>` first) |

Cloudflare's and GitHub's websites are replaced by stand-ins on this PC in all of these. The first run needs `npm install` in `cloud/`.

## Protection against hostile text

Text from web pages is marked as material, never as instructions. An agent may only open addresses that a search, a page or the owner gave,
so text cannot be smuggled out in an invented address. Agents cannot write below `.github/`, so they cannot change what the test machine runs
outside the project, and that machine has a read-only token and no keys.

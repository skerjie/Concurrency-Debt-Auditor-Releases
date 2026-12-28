# Concurrency Debt Auditor (`cda`)

**Audit and track your Swift 6 concurrency migration.** A CLI, free for individuals and teams of up to 3 developers, that finds your
concurrency debt, tells you which module to migrate next, and — in CI — makes sure
the debt only ever goes *down*.

![concurrency debt: 0](https://img.shields.io/badge/concurrency%20debt-0-brightgreen)
![swift](https://img.shields.io/badge/Swift-6.0%2B-orange)
![platforms](https://img.shields.io/badge/platforms-macOS%20%7C%20Linux-lightgrey)

---

## The problem

Swift 6's strict concurrency checking turns data races into compile errors. But it
ships with escape hatches — `@unchecked Sendable`, `nonisolated(unsafe)`,
`@preconcurrency`, `assumeIsolated` — and under deadline pressure, those hatches
are how most code actually "migrates". **The warning goes away. The race
does not.**

That creates a new kind of technical debt: a codebase that looks migrated and isn't.
Apple's migration tooling fixes files. It does not answer the questions a tech lead
actually has:

1. **How much** concurrency debt do we have, and **where**?
2. **In what order** should we migrate our modules?
3. **Is the debt growing or shrinking** over time?

`cda` answers all three.

## Install

**Homebrew** (macOS and Linux):

```bash
brew tap skerjie/cda https://github.com/skerjie/Concurrency-Debt-Auditor-Releases
brew install skerjie/cda/cda
```

**Or download the binary** from [Releases](https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/latest):
a universal macOS build (Apple silicon and Intel, macOS 13+) and a fully static
Linux x86_64 build that needs nothing installed.

```bash
curl -fsSL https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/latest/download/cda-macos.tar.gz | tar -xz
sudo mv cda /usr/local/bin/
```

## Quick start

```bash
cda scan       # how much debt, and where
cda plan       # what to migrate next, in dependency order
cda baseline   # freeze today's debt into cda-baseline.json
cda check      # exit 1 if debt grew — put this in CI
cda diff main  # what this branch did to the debt
cda history    # is the debt growing or shrinking, week by week
cda report     # all of it as one HTML page to pass on
cda explain    # what a marker means, and how to remove it
```

Works on **any** Swift project: a bare folder of `.swift` files, a SwiftPM package,
a Tuist project, an `.xcodeproj`, or an `.xcworkspace`.

---

## Usage

### `cda scan` — how much debt, and where

```
$ cda scan
Concurrency debt in alamofire
  43 files, 14776 LOC scanned
  89 findings

     65  preconcurrency-attr
     21  unchecked-sendable
      2  preconcurrency-import
      1  nonisolated-unsafe

  Source/Core/AFError.swift:28      preconcurrency-import  (Security)
  Source/Core/DataRequest.swift:28  unchecked-sendable     (DataRequest)
  …
```

`scan` counts the source files of your actual targets, so vendored checkouts,
sample apps and fixtures sitting in the tree do not inflate the number. Its
totals match what `check`, `plan` and `snapshot` see.

On a project with a module graph, `scan` also shows which modules carry the debt:

```
  Module                 Score  /KLOC  Mode    Findings
  NIOCore                  202    6.7  swift6       176
  NIOPosix                  57    2.7  swift6        33
  NIOConcurrencyHelpers     45   26.8  swift6        27
  NIOFS                     44    3.3  swift6        38
  …
  23 of 36 modules clean
```

Rules are coloured by weight in a terminal — the assertions that buy silence
outright (`@unchecked Sendable`, `nonisolated(unsafe)`) read loudest. Colour turns
itself off when the output is redirected, and `NO_COLOR=1` turns it off outright.

`/KLOC` is debt density — it compares modules of different sizes, and `--sort
density` puts the worst offender on top regardless of how small it is. `Mode` is
the concurrency checking the module actually builds under — for a SwiftPM package
with no mode declared, the one its tools version implies; `unknown` means the
project never says, and `·main` marks a module that is main-actor-isolated by
default.

| Flag | Effect |
| --- | --- |
| `--format terminal\|json\|markdown\|xcode\|sarif` | `json` for tooling, `markdown` for PRs and wikis, `xcode` for the Issue navigator, `sarif` for GitHub Code Scanning (both below) |
| `--sort score\|density\|name` | order the module table (default: score) |
| `--module X` | report only that module, findings and totals both |
| `--include-generated` | also scan `*.generated.swift` (excluded by default) |
| `--include-tests` | also count test targets (excluded by default) |
| `--provider tuist\|spm\|xcodeproj\|flat` | force a project format instead of detecting it |

### `cda plan` — what to migrate next

Builds your module dependency graph and sorts it **leaves first** — you cannot make
a module Sendable-clean until its dependencies are clean. Within a wave, low-score
modules come first: quick wins up front.

```
$ cda plan corpus/swift-nio
Migration plan (spm) — 23/36 modules clean

Wave 1
  • _NIOBase64             (score 0, blocks 33)
  • _NIODataStructures     (score 4, blocks 33)
  • NIOConcurrencyHelpers  (score 45, blocks 33)

Wave 2
  • NIOCore                (score 202, blocks 32)

Wave 3
  • NIOFoundationEssentialsCompat  (score 0, blocks 6)
  • NIOEmbedded                    (score 42, blocks 15)
  • NIOPosix                       (score 57, blocks 29)
```

`blocks N` = how many other modules this one is holding hostage. Dependency cycles
are condensed into a single step and flagged `[cycle — migrate together]`.

`--format markdown` gives you a table ready to paste into a PR:

```markdown
| Wave | Module | Score | Unblocks |
| ---: | --- | ---: | ---: |
| 1 | VaporMacrosPlugin | 0 | 2 |
| 1 | Vapor | 21 | 3 |
| 2 | VaporMacros | 0 | 1 |
```

### `cda baseline` + `cda check` — stop the bleeding

The ratchet. Record where you are today, then let CI refuse to let it get worse.

```
$ cda baseline
Wrote cda-baseline.json: 1 debt markers across 1 modules.

# someone adds two new markers in a PR…

$ cda check
✖ Concurrency debt increased:
  Networking: nonisolated-unsafe  0 → 1
    new:
      Sources/Networking/Cache.swift:14
  Networking: unchecked-sendable  1 → 2
    new:
      Sources/Networking/Session.swift:31

Migrate the new markers, or annotate them with `// cda:allow nonisolated-unsafe -- reason`
$ echo $?
1
```

Commit `cda-baseline.json` to your repo.

The baseline records each marker by rule and enclosing declaration, the way
`cda diff` matches them, so `check` names the new markers rather than every
marker of the rule — and a marker removed in one place doesn't pay for a new
one somewhere else: that fails even though the count stayed put. A marker that
moved to another line or file of its declaration is the same marker. One that
moved to a renamed type reads as new; accept it with `--update-baseline`.
Baselines written before this (`schemaVersion: 1`) hold only counts: `check`
still compares those, says so, and `cda baseline` or `--auto-tighten` upgrades
the file.

Upgrading `cda` doesn't break the build. When a new version brings new rules,
`check` lists what they find as a warning, and enforces them once the baseline has
been recorded again.

| Flag | Effect |
| --- | --- |
| `--auto-tighten` | on a passing run, shrink the baseline to current debt — the ratchet only turns one way. Recommended on `main` |
| `--update-baseline` | rewrite the baseline in either direction (a deliberate decision) |

### `cda diff` — what a branch did to the debt

```
$ cda diff main
Concurrency debt since main: +3 −0

  IPBar  +3 −0
    + Sources/IPBar/BackgroundWatch.swift:47   assume-isolated  (BackgroundWatch)
    + Sources/IPBar/BackgroundWatch.swift:117  assume-isolated  (BackgroundWatch)
    + Sources/IPBar/BackgroundWatch.swift:124  assume-isolated  (BackgroundWatch)
```

Compares the working tree with any branch, tag or commit, and names each marker
that was added or removed. Markers are matched by rule and enclosing declaration,
not by line, so code that only moved — down a file, or to another file of the same
module — is not reported as a change. Files git has never seen are included: new
debt usually arrives in a new file.

Nothing is checked out. `cda` asks git which Swift files changed and what they
used to contain, and takes the module structure from the working tree, so it works
where a clean checkout would not — a Tuist project needs its dependencies resolved
before it can be modelled at all. It is informational and always exits 0; `check`
is what gates a build. In CI the base branch has to exist locally: `actions/checkout`
fetches a single commit unless told otherwise (`fetch-depth: 0`).

`--format markdown` prints the same as a table for a pull request comment, new
markers first and at most 100 rows. See [In CI](#in-ci) for a workflow that posts it.

### `cda history` — is it growing or shrinking

```
$ cda history --weeks 156
Concurrency debt by week

  2024-09-14  5716278   0
  2024-10-14  232531d  73  █████████████████████████████████
  2024-10-23  1e8392b  80  ████████████████████████████████████
  …
  2026-12-02  e2b7fd3  89  ████████████████████████████████████████

  0 → 89 (+89) since 2023-11-19, code 14018 → 14874 LOC
    preconcurrency-attr  0 → 65 (+65)
    unchecked-sendable  0 → 21 (+21)
    …
```

(Alamofire, abridged.) One point per week, counted back from the last commit, on
the main line of history (`--first-parent`). Like `diff`, it reads git and checks
nothing out, so there is nothing to set up beforehand: a year of swift-nio takes
about 8 seconds. Uncommitted changes are not included.

| Flag | Effect |
| --- | --- |
| `--weeks N` | how far to go back (default 26) |
| `--format json` | every point with its commit, files, lines of code and count per rule |

A jump like the one above is usually a migration starting, not code getting worse:
the markers appear when a module turns strict checking on.

What is in scope is decided by today's project: test targets, `.cdaignore` and files
outside any target are left out of old commits too. A file deleted since then is
counted with its neighbours, unless a directory in its path ends in `Tests`. CI needs
the full history: `fetch-depth: 0` for `actions/checkout`; `cda` warns about a shallow
clone.

### `cda report` — a page to pass on

```
$ cda report --html
Wrote cda-report.html
```

Everything above as one HTML file, for someone who will never run `cda`: the totals,
the trend from `cda history`, the kinds of debt, a map of the modules by migration
wave, and the migration plan. Point at a module on the map to see what it depends on
and what depends on it. The file loads nothing from the network and contains module
names and counts, but no source code.

| Flag | Effect |
| --- | --- |
| `--output FILE` | where to write it (default `cda-report.html` in the current directory) |
| `--weeks N` | how much history the trend covers (default 26) |

The numbers describe the working tree; the trend covers commits only. Without git
history the report is still made, and says that the trend is missing. As a CI artifact:

```yaml
- uses: actions/checkout@v4
  with:
    fetch-depth: 0        # the trend needs history
- run: cda report --html
- uses: actions/upload-artifact@v4
  with:
    name: concurrency-debt
    path: cda-report.html
```

### `cda snapshot` — code-free metrics

Emits a versioned JSON snapshot: module names, counts, scores, dependencies, git
metadata. **No source code, not one line.** Intended for dashboards and trend
tracking.

```json
{
  "modules": [
    {
      "name": "Dependencies",
      "linesOfCode": 3245,
      "languageMode": "swift6",
      "counts": { "unchecked-sendable": 3 },
      "score": 9,
      "dependencies": []
    }
  ],
  "totals": { "score": 9, "findings": 3, "cleanModules": 2, "totalModules": 3 }
}
```

`--anonymize-modules` replaces module names with stable salted HMAC hashes, so even
your architecture stays private. `--output file.json` writes to disk instead of stdout.

---

## The rules

| Rule | Detects | Weight |
| --- | --- | ---: |
| `retroactive-sendable` | `@retroactive @unchecked Sendable`: vouching for another module's type | 4 |
| `unchecked-sendable` | `@unchecked Sendable` conformances | 3 |
| `nonisolated-unsafe` | `nonisolated(unsafe)` properties | 3 |
| `sendable-typealias` | `@unchecked S`, where `S` is a typealias of `Sendable` or a protocol inheriting it | 3 |
| `unsafe-flags` | build settings that turn checking off, e.g. `-strict-concurrency=minimal` or `-disable-dynamic-actor-isolation` | 3 |
| `assume-isolated` | `MainActor.assumeIsolated { … }` and the same on any actor | 2 |
| `unchecked-box` | each use of a wrapper such as `UnsafeTransfer(x)` or `UncheckedSendable(x)` | 2 |
| `unsafe-isolation` | `@MainActor(unsafe)`, `@_unsafeInheritExecutor` | 2 |
| `preconcurrency-import` | `@preconcurrency import X` | 1 |
| `preconcurrency-attr` | `@preconcurrency` on declarations / conformances | 1 |
| `unsafe-continuation` | `withUnsafe[Throwing]Continuation` | 1 |

All but `unsafe-flags` are detected from the **AST** (SwiftSyntax), so markers inside comments
and string literals are never false-flagged. `assume-isolated` is matched by name,
and only where the call is handed the operation to run, as the actor method always
is — swift-nio's unrelated `eventLoop.assumeIsolated()` takes none and is not
counted. Every finding across the 11-project corpus was checked against its source
line.

`unchecked-box` also goes by name: `Unchecked…` or `Unsafe…` with `Sendable`,
`Transfer` or `Box` in it. A box called something else is missed, though its
declaration still counts as `unchecked-sendable`.

`unsafe-flags` reads `unsafeFlags` in `Package.swift` and `OTHER_SWIFT_FLAGS` in Xcode
and Tuist projects, and counts one marker per flag and module. In `Package.swift` and
`Project.swift` it can be acknowledged with `// cda:allow unsafe-flags` on the flag's
line. `diff` and `history` read source files only and leave it out.

`cda explain <rule>` says what to do about one: why the marker is debt, the ways
to remove it — each one checked against the Swift 6 compiler — and when keeping it
is the right call.

```
$ cda explain unchecked-sendable
…
How to remove it
  • State guarded by a lock: store it in a `Mutex` (Synchronization; macOS 15,
    iOS 18) or `OSAllocatedUnfairLock` (macOS 13, iOS 16). Both are Sendable
    and only hand the state out inside the lock, so a final class holding
    one in a `let` is checked `Sendable`.
  • State that callers can await: make the type an `actor`.
…
```

**Main actor by default is not debt.** Swift 6.2 lets a target declare
`.defaultIsolation(MainActor.self)` (SwiftPM) or `SWIFT_DEFAULT_ACTOR_ISOLATION =
MainActor` (Xcode, Tuist) — Xcode's own app template sets it. Every declaration is
then implicitly `@MainActor`, and the compiler enforces that isolation; nothing is
asserted unchecked, the way `@unchecked Sendable` is. `cda` reads the setting and
shows it as part of the mode — `swift6·main` — without adding to the score, so such
a module can be clean like any other.

**Debt score** = `Σ(weight × count) × modeMultiplier`, where the multiplier is `1.0`
for modules under full Swift 6 checking and `1.5` otherwise — unverified debt is
riskier debt. A module counts as **clean** only when it has zero markers *and* builds
under Swift 6 checking.

### Acknowledging a finding

Some `@unchecked Sendable` is genuinely justified. Say so on the line:

```swift
final class Cache: @unchecked Sendable {}  // cda:allow unchecked-sendable -- guarded by an internal lock
```

Allowed findings still appear in `scan` reports and snapshots — suppressed debt is
still visible debt — but they don't trip `cda check`:

```
$ cda scan
  3 findings (2 silenced by cda:allow)

  Sources/Core/C.swift:1  unchecked-sendable  (A)
  Sources/Core/C.swift:2  unchecked-sendable  (B)  [allowed]
```

That count is a metric in its own right: a ratchet that keeps passing because the
allows keep growing looks exactly like one that passes because the debt is
shrinking. `cda snapshot` reports it per module and in the totals, so a dashboard
can watch the two lines diverge.

## Project formats

The scanner degrades gracefully. Level 0 always works; Level 1 adds the module graph.

| Level | Input | What you get |
| --- | --- | --- |
| **L0** | any folder with `.swift` files | full debt scan, per-file findings |
| **L1** | `Package.swift` (SwiftPM) | + modules, dependency graph, migration order |
| **L1** | Tuist project | + the same, via `tuist graph` |
| **L1** | `.xcodeproj` / `.xcworkspace` | + targets and their dependencies |

The format is auto-detected; `--provider tuist\|spm\|xcodeproj\|flat` forces one.
An `.xcodeproj` is read with its synchronized folders (Xcode 16 and later) and the
local Swift packages it references, however they were added; a workspace adds every
project and package it lists, inside groups too. A `Package.swift` next to an Xcode
project wins, unless it has nothing but tests: for an app with a helper package at
its root, pass `--provider xcodeproj`. With CocoaPods, development pods
count as modules once `pod install` has run; third-party ones don't.

A source file compiled into several targets counts in each of those modules — each
has to migrate it — but once in the project total, so the module column can add up
to more than the total. `scan` says so when it does.

### Leaving code out: `.cdaignore`

Generated code, mocks or a vendored copy someone committed are not debt you plan
to migrate. List them in `.cdaignore` at the project root, one pattern per line,
as in `.gitignore`:

```
# generated by SwiftGen / protoc
Generated
*.pb.swift
Sources/App/Mocks/
```

A pattern without a `/` matches a file or directory name at any depth; one with a
`/` is anchored at the root. `*` and `?` stay within one path component; `!` and
`**` are not supported. Every command honours it — `scan`, `plan`, `baseline`,
`check`, `snapshot` and `diff` — so commit it next to `cda-baseline.json`: the
baseline is only right for the files it was taken over.

## In Xcode

`cda scan --format xcode` prints findings as `path:line: warning:` lines, so a Run
Script build phase puts them in Xcode's Issue navigator, next to the compiler's own
warnings — one click from the line:

```bash
export PATH="$PATH:/opt/homebrew/bin"   # Xcode's script PATH leaves Homebrew out
if command -v cda >/dev/null; then
  cda scan "$SRCROOT" --format xcode || echo "warning: cda could not scan $SRCROOT"
else
  echo "warning: cda not found; see github.com/skerjie/Concurrency-Debt-Auditor-Releases"
fi
```

Turn off **User Script Sandboxing** (`ENABLE_USER_SCRIPT_SANDBOXING = NO`) for the
target — Xcode's templates turn it on, and a sandboxed script cannot read the
sources it is meant to scan. Left on, it shows up as a warning naming the setting,
not as a clean bill of health. The script never fails the build: findings are
warnings, and a scan that can't run says so as one. Findings acknowledged with
`// cda:allow` stay out of the list: they were accepted on purpose.

## In GitHub Code Scanning

`cda scan --format sarif` writes a SARIF 2.1.0 log, which GitHub shows in the
Security tab and on pull requests with no further integration. Paths are relative
to the directory `cda` runs in, so run it from the checkout:

```yaml
permissions:
  security-events: write
steps:
  - uses: actions/checkout@v4
  - run: cda scan . --format sarif > cda.sarif
  - uses: github/codeql-action/upload-sarif@v3
    with:
      sarif_file: cda.sarif
      category: cda
```

Findings acknowledged with `// cda:allow` are left out, as in Xcode.

## In CI

`cda check` returns exit code 1 when debt grows, so it works in **any** CI system.
Exit 1 means that and only that — a bad path or an unreadable project exits 2, so a
typo in your workflow can never be mistaken for a debt increase:

| Code | Meaning |
| ---: | --- |
| 0 | nothing to report |
| 1 | `cda check` found new debt |
| 2 | bad path, or a project `cda` could not read |
| 64 | bad usage (unknown flag) |

For GitHub Actions there's a ready-made action:

```yaml
- uses: skerjie/Concurrency-Debt-Auditor-Releases@main
  with:
    mode: check   # or `scan` for a report without failing the build
```

The action downloads the latest released binary, so it runs on `macos-*` and
`ubuntu-latest` runners with no Swift toolchain. If `cda` is already on `PATH`,
it uses that one instead.

When `cda check` fails on GitHub Actions, it also marks the new markers on their
lines in the pull request diff. With a schema-1 baseline, which holds only
counts, it can tell which marker is new only when a rule went from 0 to 1 in a
module; otherwise it reports the regression once, without a line, rather than
flagging code nobody touched.

To get the diff as a comment on the pull request, updated on every push:

```yaml
on: pull_request
permissions:
  contents: read
  pull-requests: write
jobs:
  cda:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0   # the base branch has to be there to compare with
      - uses: skerjie/Concurrency-Debt-Auditor-Releases@main
      - name: Comment on the pull request
        if: ${{ !cancelled() }}   # also when the check above has failed
        env:
          GH_TOKEN: ${{ github.token }}
          PR: ${{ github.event.pull_request.number }}
        run: |
          "$CDA_BIN" diff "origin/$GITHUB_BASE_REF" --format markdown > "$RUNNER_TEMP/cda.md"
          gh pr comment "$PR" --body-file "$RUNNER_TEMP/cda.md" --edit-last --create-if-none
```

`--edit-last` edits the last comment the workflow's token has written. If other
workflows comment as `github-actions` too, drop it and `--create-if-none` to post a
new comment each time. On pull requests from forks the token is read-only, so the
comment can't be posted.

`cda` dogfoods the action: its own CI runs `cda check` against itself on every push,
and runs the action too.

On GitLab, in `.gitlab-ci.yml`:

```yaml
cda:
  image: swift:latest
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  before_script:
    - apt-get -q update && apt-get -q install -y curl
    - curl -fsSL https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/latest/download/cda-linux.tar.gz | tar -xz -C /usr/local/bin
  script:
    - cda check
```

On Bitbucket, in `bitbucket-pipelines.yml`:

```yaml
pipelines:
  pull-requests:
    '**':
      - step:
          name: Concurrency debt
          image: swift:latest
          script:
            - apt-get -q update && apt-get -q install -y curl
            - curl -fsSL https://github.com/skerjie/Concurrency-Debt-Auditor-Releases/releases/latest/download/cda-linux.tar.gz | tar -xz -C /usr/local/bin
            - cda check
```

The Linux build is x86_64 only, so pick an x86_64 runner. The Swift image is there
because `cda` asks `swift` to describe packages; an `.xcodeproj` without local
packages is read without it. A Tuist project needs `tuist` on the runner as well.

## Privacy

**Your code never leaves your machine.** `cda` runs entirely locally and makes no
network calls of its own. `cda snapshot` produces aggregate metrics only — module
names, counts, scores — never source, and `--anonymize-modules` hashes even those.
Run `cda scan --format json` or `cda snapshot` to see exactly what is produced.

## How it compares

- **Xcode migration tooling** fixes incompatible patterns file by file. `cda` works
  at the project level: migration order across modules, and debt trend over time.
  They complement each other.
- **SwiftLint** applies generic per-file rules. `cda` understands your module
  dependency graph and enforces a debt ratchet in CI.

## Limitations

Known and deliberate — better stated than discovered:

- On a bare folder (L0) there is no target list, so everything under the root is in
  scope — including tests and any vendored code. Point `cda` at a project it can
  model (L1) to get the same view every other command has. If there is one up to
  two levels below — a monorepo's `iOS/` — `cda` says where, but still scans flat:
  it won't guess that an `Examples/` app is the project you meant.
- If a project's own tooling can't describe it — an unparseable `Package.swift`, a
  `tuist graph` that errors out — `scan` and `plan` fall back to that flat scan and
  say so on stderr. `baseline`, `check` and `snapshot` refuse instead: they are keyed
  on module names, and measuring a nameless stand-in against a baseline written for
  real modules would report a debt increase that never happened.
- In an `.xcodeproj`, dependencies come from target dependencies and from the
  products a target links (`Core.framework`, `libCore.a`), across the projects of a
  workspace. One that is only `import`ed, or linked through `OTHER_LDFLAGS`, isn't
  seen.
- A module's language mode is read from build settings the way Xcode layers them:
  target, its `.xcconfig`, project, the project's `.xcconfig`, with `#include`s,
  `$(OTHER_SETTING)` references and `$(inherited)` followed. `cda` doesn't know
  which configuration, SDK or architecture you will build, so a module counts as
  under Swift 6 checking if any variant of it is — code that compiles with full
  checking somewhere has passed it. What can't be resolved shows as `unknown` and
  carries the 1.5× multiplier: Xcode's own variables (`$(SDKROOT)`), operators
  (`$(X:default=…)`).
- For a Tuist project without `SWIFT_VERSION` in the project's `base` settings, `cda`
  applies Tuist's own default, 5.0. Tuist writes it into every target, where it wins
  over an `.xcconfig`, unless `defaultSettings` excludes it.
- The ratchet keys markers on module, rule and enclosing type, so moving code
  between modules, or renaming a type that holds a marker, reads as a new marker.

## Status

Working today: scanning, module graphs (SwiftPM / Tuist / Xcode), debt scoring,
migration planning, the CI ratchet, and code-free snapshots. Under active
development — expect the CLI surface to keep moving until 1.0.

## License

Proprietary, with a free tier — see [LICENSE](LICENSE). In short:

- **Free** for individuals, and for organizations where up to 3 developers work
  on the projects `cda` checks — locally and in CI.
- **Teams of more than 3 developers** need a commercial license: open an issue
  titled "Commercial license".

# Issue #26 — GitHub Actions CI (Phase 1 leftover)

**Status:** Design approved 2026-05-21. Ready for implementation plan.
**Source issue:** [#26](https://github.com/barriault/gygaxagain/issues/26) — labelled `phase-9-followup`, `v2`. Sub-issue of #11.
**Parent spec:** [`docs/superpowers/specs/2026-05-13-v2-phase-0-roadmap-design.md`](2026-05-13-v2-phase-0-roadmap-design.md) — Phase 1 acceptance criterion ("CI: GitHub Actions workflow green on `main`").

## Why

`.github/workflows/` is empty. The asymmetry meta-spec at `spec/asymmetry/coverage_spec.rb`
(Phase 9) is supposed to fail CI when a new `Player::*ViewModel` or `Play::*Component` lands
without `leak_secrets_of` coverage. With no CI, the meta-spec only guards against omissions
when someone runs the suite locally — the structural guarantee Phase 0 wanted needs CI to
actually be load-bearing.

This spec stands up that CI. Branch-protection rules that make the checks *required* are
out of scope (a GitHub UI configuration change, done as a follow-up).

## Architecture

One new file: `.github/workflows/ci.yml`. Four parallel jobs on `ubuntu-latest`, each
independent (no `needs:` between them) so a slow job doesn't block a fast one and a single
red job doesn't hide the others.

| Job | Command(s) | Est. runtime |
|---|---|---|
| `scan_ruby` | `bin/brakeman --no-pager` | ~30s |
| `scan_deps` | `bin/bundler-audit --update` | ~20s |
| `lint` | `bin/rubocop -f github` then `bundle exec erb_lint --lint-all` | ~45s |
| `test` | `bin/rails db:test:prepare` then `bundle exec rspec` (Postgres + headless Chrome + Bun-built assets) | ~3–6 min |

Splitting `scan_deps` from `scan_ruby` keeps each ~30s — one failing doesn't skip the other.
Combining `rubocop` + `erb_lint` in one `lint` job is fine: both are fast and the second
runs with `if: always()` so both surface in one CI run.

No `scan_js` job — this project uses Bun, not importmap. If we later want `bun audit` or
similar, easy to slot in.

## Workflow file structure

### Triggers

```yaml
on:
  pull_request:
  push:
    branches: [ main ]
```

Standard Rails 8 omakase trigger pair — every PR (any base, any branch) and every push to
`main`. The latter is what gives us the "green on `main`" badge issue #26 calls for.

### Concurrency

```yaml
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
```

On PRs, a new push cancels in-flight runs (saves minutes, avoids stale red/green). On
`main`, each commit's run completes — preserves the historical record of which commit
broke main.

### Fast jobs (`scan_ruby`, `scan_deps`, `lint`)

Shared prelude:

```yaml
runs-on: ubuntu-latest
steps:
  - uses: actions/checkout@v4
  - uses: ruby/setup-ruby@v1
    with:
      ruby-version: .ruby-version   # reads "ruby-4.0.2"
      bundler-cache: true            # caches gems by Gemfile.lock hash
```

Per-job differing step:

- `scan_ruby` — `bin/brakeman --no-pager`
- `scan_deps` — `bin/bundler-audit --update` (the `--update` refreshes the advisory DB each run; ~2s, but a stale DB defeats the point)
- `lint` — two steps: `bin/rubocop -f github` (GitHub formatter annotates violations inline in the PR's "Files changed" view), then `bundle exec erb_lint --lint-all` with `if: always()` so erb_lint runs even when rubocop fails

### `test` job

```yaml
runs-on: ubuntu-latest
services:
  postgres:
    image: postgres:16
    env:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: postgres
    ports: ["5432:5432"]
    options: >-
      --health-cmd pg_isready
      --health-interval 10s
      --health-timeout 5s
      --health-retries 5
steps:
  - uses: actions/checkout@v4

  - name: Install OS packages for headless Chrome
    run: |
      sudo apt-get update
      sudo apt-get install -yq google-chrome-stable

  - uses: ruby/setup-ruby@v1
    with: { ruby-version: .ruby-version, bundler-cache: true }

  - uses: oven-sh/setup-bun@v2
    with: { bun-version: "1" }

  - run: bun install --frozen-lockfile

  - name: Build JS + CSS assets
    run: bun run build

  - name: Prepare test databases
    env:
      RAILS_ENV: test
      DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test
      QUEUE_DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test_queue
    run: bin/rails db:test:prepare

  - name: Run RSpec
    env:
      RAILS_ENV: test
      DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test
      QUEUE_DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test_queue
    run: bundle exec rspec

  - name: Upload Capybara failure screenshots
    if: failure()
    uses: actions/upload-artifact@v4
    with:
      name: capybara-screenshots
      path: tmp/screenshots
      if-no-files-found: ignore
```

**Notable choices:**

- **`postgres:16`** pins the major. Latest stable for the GH Actions service image; matches current Rails 8 omakase templates. If local dev uses a different major, bump (verify during implementation).
- **`google-chrome-stable` via apt** is simpler than `browser-actions/setup-chrome` — no extra action dependency, and `ubuntu-latest` has the prereqs.
- **Bun install + `bun run build`** is required because `spec/system/*` specs render real pages that load `app/assets/builds/application.js` and `application.css`. Those build artifacts are gitignored, so CI must produce them.
- **Database env vars** rather than a CI-specific `config/database.yml`: Rails reads `DATABASE_URL` / `QUEUE_DATABASE_URL` for the primary and queue connections respectively. During implementation, verify the `test:` block in `config/database.yml` honors these env vars; if it has hard-coded names that don't, add the env-var override in the same PR.
- **`db:test:prepare`** handles schema load + `maintain_test_schema!` idempotently across both databases.
- **Screenshot upload on failure** — Capybara writes failures to `tmp/screenshots`; uploading them on failure makes CI-only system spec failures actually debuggable.

**Explicitly NOT in this job:**
- Parallel RSpec sharding (matrix) — overkill for current suite size; revisit if wall time exceeds 8 min.
- Coverage reporting (SimpleCov / Codecov) — separate concern, out of scope.
- Retry-on-flake — fix flakes when they appear; don't paper over them.

## `bin/ci` parity (companion change to [`config/ci.rb`](../../../config/ci.rb))

The Phase 0 spec wanted **rspec + brakeman + rubocop + erb_lint** in CI. `config/ci.rb`
today runs rubocop + bundler-audit + brakeman — missing rspec and erb_lint. To keep
`bin/ci` and the GitHub Actions workflow defining the same pipeline:

```ruby
# config/ci.rb
CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"
  step "Style: ERB", "bundle exec erb_lint --lint-all"

  step "Security: Gem audit", "bin/bundler-audit --update"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

  step "Test: RSpec", "bundle exec rspec"
end
```

Ordered fast → slow so a quick local failure surfaces in seconds, not minutes. The
commented-out signoff stanza at the bottom of the existing file stays as-is — separate
decision about Basecamp signoff workflow, not in scope here.

**Drift discipline:** if a future PR adds a step to one, it should add it to the other.
Not enforcing programmatically — a meta-test diffing `config/ci.rb` against `ci.yml` would
be more annoying than useful for a 5-step pipeline. Code review handles this.

## Acceptance criteria

1. `.github/workflows/ci.yml` exists.
2. Workflow runs on `pull_request` and on `push` to `main`.
3. Four jobs visible in the GitHub UI: `scan_ruby`, `scan_deps`, `lint`, `test`.
4. On a clean commit to `main`, all four jobs pass — i.e. issue #26's "CI: GitHub Actions workflow green on `main`."
5. `config/ci.rb` runs the same 5 logical steps the workflow runs (rubocop, erb_lint, bundler-audit, brakeman, rspec).
6. The asymmetry meta-spec at `spec/asymmetry/coverage_spec.rb` runs as part of the `test` job (i.e. it's load-bearing in CI, not just locally). Note: this *enables* the meta-spec to gate merges — actually requiring the check via branch protection is a follow-up.

## Verification plan

1. **Local dry-run before pushing:** run `bin/ci` end-to-end on the worktree. If red locally, fix before pushing the workflow file — otherwise the first PR run is red and we can't distinguish CI-config bugs from real bugs.
2. **Open the PR.** Confirm all four jobs appear and run.
3. **Iterate on red CI in-place.** Expect Postgres connection details or asset-build env vars to need tweaks on the first run or two — normal for a new workflow.
4. **Confirm green on `main` after merge** — the explicit issue #26 acceptance.

## Out of scope

- Branch protection rules requiring these checks before merge (GitHub UI; follow-up once CI is stable).
- Coverage reporting.
- CI runtime optimization (parallel RSpec shards, gem cache tuning beyond `bundler-cache: true`).
- Separate nightly cron / scheduled workflow.
- Deploy automation.

## Risk register

- **Most likely failure on first run:** `db:test:prepare` against the multi-DB config — env-var overrides may not flow through if `config/database.yml`'s `test:` block hard-codes names. Mitigation: have the fallback (add `test:` block env-var support) ready in the same PR.
- **Second most likely:** system specs flake under headless Chrome in CI on first contact (timing/animation differences). Mitigation: if a single spec flakes, mark `pending` with a follow-up issue rather than adding retries; if the suite is broadly flaky, treat as a separate problem from "stand up CI."

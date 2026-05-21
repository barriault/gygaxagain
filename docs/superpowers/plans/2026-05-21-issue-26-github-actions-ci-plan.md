# Issue #26 — GitHub Actions CI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stand up `.github/workflows/ci.yml` running RSpec + RuboCop + erb_lint + Brakeman + bundler-audit on push to `main` and on every PR, and align `config/ci.rb` so `bin/ci` runs the same pipeline locally.

**Architecture:** Four parallel jobs on `ubuntu-latest` matching the Rails 8 omakase template — `scan_ruby` (Brakeman), `scan_deps` (bundler-audit), `lint` (RuboCop + erb_lint), `test` (RSpec against Postgres 16 + headless Chrome + Bun-built assets). No inter-job dependencies; fast feedback. Local `bin/ci` mirrors the same 5 logical steps so failures surface in seconds before they cost CI minutes.

**Tech Stack:** GitHub Actions (`actions/checkout@v4`, `ruby/setup-ruby@v1`, `oven-sh/setup-bun@v2`, `actions/upload-artifact@v4`), Ruby 4.0.2, Rails 8 omakase, RSpec, RuboCop, erb_lint, Brakeman, bundler-audit, Postgres 16, Capybara + Selenium (headless Chrome), Bun.

**Source spec:** [`docs/superpowers/specs/2026-05-21-issue-26-github-actions-ci-design.md`](../specs/2026-05-21-issue-26-github-actions-ci-design.md)

**Source issue:** [#26](https://github.com/barriault/gygaxagain/issues/26)

---

## File map

| Path | Action | Responsibility |
|---|---|---|
| `docs/superpowers/specs/2026-05-21-issue-26-github-actions-ci-design.md` | Modify | Fix `bin/bundler-audit --update` → `bin/bundler-audit check --update` (canonical form). Remove stale `QUEUE_DATABASE_URL` references — test env is single-DB. |
| `config/ci.rb` | Modify | Add erb_lint, RSpec, and bundler-audit `check --update` steps so `bin/ci` mirrors GH Actions. |
| `.github/workflows/ci.yml` | Create | Four-job parallel workflow (scan_ruby, scan_deps, lint, test). |

No other files should need to change. If `bin/ci` reveals a failing test, lint violation, or security finding during Task 2, treat the fix as in scope for this PR (it's silly to ship CI that's red on day 1). If the failures are deep or numerous (>15 min of work to fix), pause and ask the user before proceeding.

---

## Task 1: Fix bundler-audit invocation in the spec

**Files:**
- Modify: `docs/superpowers/specs/2026-05-21-issue-26-github-actions-ci-design.md`

Cleanup of an inconsistency caught during plan-writing. `bin/bundler-audit --update` runs only the advisory DB refresh and exits — the actual `check` never happens. Canonical form is `bin/bundler-audit check --update`. Also strip the stale `QUEUE_DATABASE_URL` references — `config/database.yml`'s `test:` block has only a primary connection (no `queue:` in test env), so only `DATABASE_URL` is needed in CI.

- [ ] **Step 1: Update the workflow snippet for scan_deps**

In the spec, find the "Per-job differing step" bullet list and update the `scan_deps` line:

```diff
- `scan_deps` — `bin/bundler-audit --update` (the `--update` refreshes the advisory DB each run; ~2s, but a stale DB defeats the point)
+ `scan_deps` — `bin/bundler-audit check --update` (the `--update` refreshes the advisory DB before each check; ~2s, but a stale DB defeats the point)
```

- [ ] **Step 2: Update the `bin/ci` parity snippet**

In the same spec file, find the `config/ci.rb` code block and change:

```diff
-  step "Security: Gem audit", "bin/bundler-audit --update"
+  step "Security: Gem audit", "bin/bundler-audit check --update"
```

- [ ] **Step 3: Remove stale QUEUE_DATABASE_URL references**

In the `test` job code block, remove the two `QUEUE_DATABASE_URL` lines (one in `Prepare test databases` env, one in `Run RSpec` env). Result for each block is just `RAILS_ENV` + `DATABASE_URL`:

```yaml
env:
  RAILS_ENV: test
  DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test
```

- [ ] **Step 4: Update the architecture table**

Find the architecture table (jobs/commands/runtime). Update `scan_deps` row:

```diff
-| `scan_deps` | `bin/bundler-audit --update` | ~20s |
+| `scan_deps` | `bin/bundler-audit check --update` | ~20s |
```

- [ ] **Step 5: Commit**

```bash
git add docs/superpowers/specs/2026-05-21-issue-26-github-actions-ci-design.md
git commit -m "Spec fix: bundler-audit invocation + drop test-env queue DB (issue #26)

bundler-audit's --update is a flag on the check subcommand; bin/bundler-audit
--update only refreshes the advisory DB without running a check. Canonical
form is 'bin/bundler-audit check --update'.

config/database.yml's test: block is single-DB (no queue: connection); only
DATABASE_URL is needed in CI."
```

---

## Task 2: Verify local pipeline is green before touching CI

**Files:**
- None (read-only verification step)

Goal: prove the test suite + lints + scans pass on this branch before adding CI. If they don't pass locally, they won't pass in CI either, and a red first CI run gives ambiguous signal (config bug or real bug?).

- [ ] **Step 1: Run the existing local pipeline**

```bash
bin/ci
```

Expected: all current steps pass (Setup, Style: Ruby, Security: Gem audit, Security: Brakeman). If any fail, STOP and fix before continuing. The plan does not enumerate fixes for arbitrary pre-existing failures.

- [ ] **Step 2: Run RSpec separately (since it's not in `bin/ci` yet)**

```bash
bundle exec rspec
```

Expected: all specs pass. If any fail, STOP and fix before continuing. Capybara-driven system specs require a local Chrome — if Chrome isn't installed locally, run `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` for now and document the system-spec gap so it can be verified in CI later.

- [ ] **Step 3: Run erb_lint separately**

```bash
bundle exec erb_lint --lint-all
```

Expected: 0 errors. If errors exist, fix them now (this PR is the right place — leaving lint violations to land alongside the workflow that catches them is sloppy).

- [ ] **Step 4: Commit any pre-existing fixes (if needed)**

Only if Steps 1–3 surfaced failures that you fixed. Commit message should be specific:

```bash
git add <fixed files>
git commit -m "Fix <specific issue> surfaced by local CI pre-check (issue #26)"
```

If no fixes were needed, skip the commit.

---

## Task 3: Update `config/ci.rb` to add erb_lint + RSpec + bundler-audit --update

**Files:**
- Modify: `config/ci.rb`

- [ ] **Step 1: Read current `config/ci.rb`**

```bash
cat config/ci.rb
```

Confirm current contents match the spec's "before" state (rubocop, bundler-audit, brakeman).

- [ ] **Step 2: Apply the updated pipeline**

Replace the entire `CI.run` block with:

```ruby
# Run using bin/ci

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"
  step "Style: ERB", "bundle exec erb_lint --lint-all"

  step "Security: Gem audit", "bin/bundler-audit check --update"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

  step "Test: RSpec", "bundle exec rspec"


  # Optional: set a green GitHub commit status to unblock PR merge.
  # Requires the `gh` CLI and `gh extension install basecamp/gh-signoff`.
  # if success?
  #   step "Signoff: All systems go. Ready for merge and deploy.", "gh signoff"
  # else
  #   failure "Signoff: CI failed. Do not merge or deploy.", "Fix the issues and try again."
  # end
end
```

Steps are ordered fast → slow (style/security before tests) so a fast local failure surfaces in seconds, not minutes. The commented-out signoff stanza is preserved verbatim — out of scope.

- [ ] **Step 3: Run the updated `bin/ci` end-to-end**

```bash
bin/ci
```

Expected: All 6 steps pass (Setup, Style: Ruby, Style: ERB, Security: Gem audit, Security: Brakeman, Test: RSpec). If any fail, fix and re-run. The expected runtime is the slowest step (RSpec, ~3–6 min) plus a few seconds for the fast ones — anything dramatically slower hints at a regression.

- [ ] **Step 4: Commit**

```bash
git add config/ci.rb
git commit -m "Add erb_lint + RSpec + bundler-audit --update to bin/ci (issue #26)

Brings local bin/ci to parity with what GitHub Actions will run. Steps
ordered fast → slow so style failures surface in seconds locally."
```

---

## Task 4: Create `.github/workflows/ci.yml`

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: Confirm `.github/workflows/` directory exists**

```bash
ls -la .github/workflows/ 2>&1 || mkdir -p .github/workflows
```

Expected: directory exists (creates it if absent). The `.github/` directory itself already exists (contains `dependabot.yml`).

- [ ] **Step 2: Write the workflow file**

Create `.github/workflows/ci.yml` with this exact content:

```yaml
name: CI

on:
  pull_request:
  push:
    branches: [ main ]

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  scan_ruby:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: .ruby-version
          bundler-cache: true

      - name: Scan for security vulnerabilities (Brakeman)
        run: bin/brakeman --no-pager

  scan_deps:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: .ruby-version
          bundler-cache: true

      - name: Scan for vulnerable gem dependencies (bundler-audit)
        run: bin/bundler-audit check --update

  lint:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: .ruby-version
          bundler-cache: true

      - name: Lint Ruby (RuboCop)
        run: bin/rubocop -f github

      - name: Lint ERB (erb_lint)
        if: always()
        run: bundle exec erb_lint --lint-all

  test:
    runs-on: ubuntu-latest

    services:
      postgres:
        image: postgres:16
        env:
          POSTGRES_USER: postgres
          POSTGRES_PASSWORD: postgres
          POSTGRES_DB: postgres
        ports:
          - 5432:5432
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5

    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Install OS packages for headless Chrome
        run: |
          sudo apt-get update
          sudo apt-get install -yq google-chrome-stable

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: .ruby-version
          bundler-cache: true

      - name: Set up Bun
        uses: oven-sh/setup-bun@v2
        with:
          bun-version: "1"

      - name: Install JS dependencies
        run: bun install --frozen-lockfile

      - name: Build JS + CSS assets
        run: bun run build

      - name: Prepare test database
        env:
          RAILS_ENV: test
          DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test
        run: bin/rails db:test:prepare

      - name: Run RSpec
        env:
          RAILS_ENV: test
          DATABASE_URL: postgres://postgres:postgres@localhost:5432/gygaxagain_test
        run: bundle exec rspec

      - name: Upload Capybara failure screenshots
        if: failure()
        uses: actions/upload-artifact@v4
        with:
          name: capybara-screenshots
          path: tmp/screenshots
          if-no-files-found: ignore
```

- [ ] **Step 3: Validate YAML syntax locally**

```bash
ruby -ryaml -e "YAML.load_file('.github/workflows/ci.yml')" && echo OK
```

Expected: `OK`. Catches typos and indentation bugs before pushing. (Note: `YAML.load_file` is used rather than `safe_load_file` because this validates trusted local content and we don't want to fail on GH Actions YAML features like merge keys.)

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "Add GitHub Actions CI workflow (issue #26)

Four parallel jobs on ubuntu-latest matching the Rails 8 omakase template:
- scan_ruby: Brakeman
- scan_deps: bundler-audit
- lint: RuboCop + erb_lint
- test: RSpec against Postgres 16 + headless Chrome + Bun-built assets

Runs on every PR and on push to main. PR runs cancel-in-progress on new
pushes; main runs always complete to preserve per-commit history.

Closes #26."
```

---

## Task 5: Push branch and confirm CI runs

**Files:**
- None (push + observation)

- [ ] **Step 1: Push the branch**

```bash
git push -u origin HEAD
```

Expected: branch pushed to remote. If the user prefers a different push pattern (e.g. force-with-lease, draft PR first), defer to them — but a plain push of a feature branch with no upstream is normally safe.

- [ ] **Step 2: Confirm an open PR exists (or open one)**

```bash
gh pr list --head "$(git rev-parse --abbrev-ref HEAD)" --json number,url
```

If no PR exists, open one:

```bash
gh pr create --title "Add GitHub Actions CI workflow (issue #26)" --body "$(cat <<'EOF'
## Summary
- Add `.github/workflows/ci.yml` with four parallel jobs: `scan_ruby` (Brakeman), `scan_deps` (bundler-audit), `lint` (RuboCop + erb_lint), `test` (RSpec against Postgres + headless Chrome + Bun-built assets).
- Update `config/ci.rb` so `bin/ci` runs the same pipeline locally (adds erb_lint, RSpec, bundler-audit `--update`).

## Test plan
- [ ] All four CI jobs appear and run on this PR.
- [ ] `scan_ruby`, `scan_deps`, `lint` all green.
- [ ] `test` green (Postgres connects, assets build, RSpec passes including system specs).
- [ ] After merge: CI green on `main` (issue #26 acceptance).

Closes #26.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
EOF
)"
```

- [ ] **Step 3: Watch the CI run**

```bash
gh pr checks --watch
```

Expected: all four jobs (`scan_ruby`, `scan_deps`, `lint`, `test`) complete green. If any fail, proceed to Task 6.

---

## Task 6: Iterate on CI failures (only if Task 5 turned red)

**Files:**
- Depends on the failure

The spec's risk register flagged two likely first-run failures. Address them in this order if they appear:

- [ ] **Step 1: If `test` failed during `Prepare test database` with a connection error**

Inspect the failure log. Most common cause: `config/database.yml`'s `test:` block doesn't honor `DATABASE_URL`. Verify:

```bash
grep -A5 "^test:" config/database.yml
```

If the block looks like `database: gygaxagain_test` with no `url:` line, Rails 8 *does* merge `DATABASE_URL` on top of the YAML by default for the primary connection — so this should still work. If it doesn't, add an explicit `url:` line:

```yaml
test:
  <<: *default
  database: gygaxagain_test
  url: <%= ENV.fetch("DATABASE_URL", nil) %>
```

The `ENV.fetch(..., nil)` form preserves local dev behavior (no env var = use the YAML `database:` name).

Commit:

```bash
git add config/database.yml
git commit -m "Honor DATABASE_URL in test env for CI (issue #26)"
git push
```

- [ ] **Step 2: If `test` failed inside RSpec on a single system spec**

If exactly one spec flakes (passes locally, fails in headless CI Chrome), don't add retries. Mark the spec `pending` with a `# TODO: <issue link>` comment and open a follow-up issue. Example:

```ruby
it "does the thing", pending: "flaky in CI — see issue #XX" do
  # ...
end
```

Commit:

```bash
git add spec/system/<spec>.rb
git commit -m "Mark <spec> pending pending CI flake investigation (#XX)"
git push
```

- [ ] **Step 3: If `test` fails broadly (multiple specs, asset 404s, etc.)**

This is a real bug, not a one-off flake. STOP and ask the user before proceeding — broad CI test failures suggest the workflow's environment setup is wrong (likely the asset build path or Chrome version) and trial-and-error pushes will burn CI minutes.

- [ ] **Step 4: If `scan_ruby`, `scan_deps`, or `lint` failed**

These caught a real local issue that Task 2 missed (or that landed via concurrent commits). Fix the underlying issue — don't disable the check. Commit, push, watch again.

- [ ] **Step 5: Re-watch until green**

```bash
gh pr checks --watch
```

---

## Task 7: Final verification

**Files:**
- None (verification)

- [ ] **Step 1: Confirm all four jobs are visible and green on the PR**

```bash
gh pr checks
```

Expected: 4 lines, each ending `pass`.

- [ ] **Step 2: Confirm `bin/ci` still runs green locally**

```bash
bin/ci
```

Expected: All 6 steps pass. (Sanity check that nothing landed during PR iteration that broke local-only.)

- [ ] **Step 3: Hand back to user for merge**

Report:
- PR URL
- All four jobs green
- `bin/ci` green locally
- Ready to merge; once merged, issue #26 acceptance criterion "green on `main`" will trigger on the first post-merge push (the merge commit itself).

Do NOT merge — wait for the user.

---

## Acceptance criteria (from spec)

After execution completes, all of these must hold:

1. ✅ `.github/workflows/ci.yml` exists.
2. ✅ Workflow runs on `pull_request` and on `push` to `main`.
3. ✅ Four jobs visible in GitHub UI: `scan_ruby`, `scan_deps`, `lint`, `test`.
4. ✅ On the post-merge commit to `main`, all four jobs pass.
5. ✅ `config/ci.rb` runs the same 5 logical steps the workflow runs (rubocop, erb_lint, bundler-audit, brakeman, rspec).
6. ✅ `spec/asymmetry/coverage_spec.rb` is exercised by the `test` job (will fail CI if a new `Player::*ViewModel` or `Play::*Component` lands without `leak_secrets_of` coverage).

## Out of scope (explicitly NOT done by this plan)

- Branch protection rules requiring these checks before merge (GitHub UI setting; follow-up).
- Coverage reporting (SimpleCov / Codecov).
- Parallel RSpec sharding.
- Nightly cron workflow.
- Deploy automation.

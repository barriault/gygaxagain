# Issue #27 — Solid Cable autotrim → scheduled trim

Spec for resolving [#27](https://github.com/barriault/gygaxagain/issues/27).

## Problem

Solid Cable's `subscription_adapter` invokes `SolidCable::TrimJob.perform_now` after every broadcast when `autotrim` is on (the default). During Phase 9 streaming, a single 12-second narration produced ~50 nested `[SolidCable::TrimJob] Performing / Performed` log entries under the `NarrationJob` tags, making production logs unreadable. Each trim is fast (~0.25ms) but runs synchronously in the same thread pool serving HTTP and broadcasts.

No correctness impact. Polish bucket under [#11](https://github.com/barriault/gygaxagain/issues/11).

## Goal

Remove per-broadcast trim invocations. Keep Solid Cable's `solid_cable_messages` table bounded by `message_retention: 1.day` via a scheduled drain that runs on Solid Queue's recurring scheduler.

## Non-goals

- Changing `message_retention`, `polling_interval`, or any other gem-default behavior.
- Customizing log formatting / introducing Lograge / log-tag filters.
- Load-testing the new job. Verification is qualitative (log inspection on the next playtest).

## Design

Three small changes that compose with the production infra wired in [#18](https://github.com/barriault/gygaxagain/issues/18).

### 1. Disable autotrim in production

`config/cable.yml`, production block — add `autotrim: false`. The gem's adapter checks `SolidCable.autotrim?` before calling `TrimJob.perform_now` after each broadcast; setting this to `false` skips the call entirely. All other production cable settings stay as-is (`adapter: solid_cable`, `polling_interval: 0.1.seconds`, `message_retention: 1.day`).

Development and test blocks are untouched (development uses `async`, test uses `test` — neither runs `solid_cable` at all).

### 2. New job: `TrimCableMessagesJob`

`app/jobs/trim_cable_messages_job.rb`, extending `ApplicationJob`. Drains all trimmable messages in batched DELETEs:

```ruby
class TrimCableMessagesJob < ApplicationJob
  queue_as :default

  def perform
    loop do
      ids = SolidCable::Message.trimmable
                               .non_blocking_lock
                               .limit(SolidCable.trim_batch_size)
                               .pluck(:id)
      break if ids.empty?
      SolidCable::Message.where(id: ids).delete_all
    end
  end
end
```

Mirrors the scope and lock behavior of `SolidCable::TrimJob#perform` (`trimmable`, `non_blocking_lock`, `trim_batch_size`), loops until empty. Calls the scope directly rather than invoking `SolidCable::TrimJob.new.perform` because that method's private `trim?` gate uses `rand` when `autotrim?` is true, which would surprise tests in development. Inlining the scope is one extra `where` clause and gives identical, deterministic behavior across all environments.

No outer transaction — each batch DELETEs independently so a long sweep doesn't hold a transaction open. `non_blocking_lock` uses `FOR UPDATE SKIP LOCKED`, so concurrent broadcasts continue inserting freely.

### 3. Schedule it

`config/recurring.yml`, production block — add:

```yaml
trim_cable_messages:
  class: TrimCableMessagesJob
  schedule: every hour at minute 17
```

Hourly cadence matches the existing `clear_solid_queue_finished_jobs` entry. Minute offset (17 vs 12) staggers the two so they don't co-run.

## Failure modes

- **Job errors mid-sweep** — Solid Queue retains the failure in `solid_queue_failed_executions`, visible in Mission Control at `admin.gygaxagain.com/jobs`. The next hourly run resumes draining from wherever the table is now. No correctness impact; the worst case is messages older than 1 day linger until the next successful sweep.
- **Worker dyno down** — Solid Queue's `in_puma` mode means workers share lifecycle with web dynos. If the dyno is down, broadcasts aren't happening either, so there's nothing to trim. When it comes back up, the next hourly tick catches up.
- **Scheduler misconfigured / removed** — caught by `spec/config/recurring_config_spec.rb` (see Testing).

## Testing

Three specs:

### `spec/jobs/trim_cable_messages_job_spec.rb`

1. **`drains all trimmable messages in one run`** — insert ~250 `SolidCable::Message` rows with `created_at` older than `SolidCable.message_retention` ago, run the job, assert `SolidCable::Message.trimmable.count == 0`. Exercises the multi-batch loop (default `trim_batch_size` is 100, so this runs 3 iterations).
2. **`leaves non-trimmable messages alone`** — insert a mix of expired and fresh rows, run the job, assert only the expired ones are gone.
3. **`returns cleanly when nothing is trimmable`** — empty `trimmable` scope, run the job, assert no error.

In test, `config/cable.yml` uses `adapter: test` with no `connects_to:`, so `SolidCable.connects_to` returns `{}`, the `connects_to(...)` guard in `SolidCable::Record` is skipped, and `SolidCable::Message` falls back to the primary ActiveRecord connection. The spec creates the `solid_cable_messages` table on the primary test DB via `before(:all)` (idempotent with `if_not_exists: true`) and drops it via `after(:all)`. The multi-db setup landed in [#18](https://github.com/barriault/gygaxagain/issues/18) is for production only.

### `spec/config/cable_config_spec.rb`

Asserts `Rails.application.config_for(:cable, env: "production")[:autotrim] == false`. Catches accidental re-enablement.

### `spec/config/recurring_config_spec.rb`

Asserts the `production` block of `config/recurring.yml` contains a `trim_cable_messages` entry referencing `TrimCableMessagesJob`. Catches accidental removal during future `recurring.yml` edits.

## Out of scope

- Tuning `trim_batch_size` away from the gem default (100). Reconsider only if a future profiling pass shows hourly sweeps holding locks long enough to affect broadcasts.
- Lograge / log-tag suppression. Disabling autotrim eliminates the noise at its source.
- Per-environment trim cadence. Only production runs Solid Cable; dev/test don't need scheduling.

## Verification

Manual check on next playtest (no formal acceptance spec):

1. Stream a narration; tail `heroku logs --tail --source app`.
2. Confirm no `[SolidCable::TrimJob]` lines appear interleaved with `[NarrationJob]`.
3. Confirm Mission Control at `admin.gygaxagain.com/jobs` shows `TrimCableMessagesJob` executions on the hour.
4. After ~25h, query `SolidCable::Message.count` via `heroku run rails runner` — should be roughly the last 1h of broadcasts plus whatever ran since the last hourly tick.

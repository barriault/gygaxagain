# Issue #18 — Solid Queue Production Wiring

Date: 2026-05-20
Status: Design approved; ready for implementation planning.
Resolves: [#18](https://github.com/barriault/gygaxagain/issues/18) (sub-issue of #10).

## Purpose

The `solid_queue` gem is in the Gemfile and `config/puma.rb` contains the conditional plugin line `plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]`, but the gem is never fully installed (no `config/queue.yml`, no migrations in `db/queue_migrate/`, no tables in the schema) and `config.active_job.queue_adapter` is never assigned. Production therefore falls through to Rails' `:async` adapter — jobs run on a thread pool inside the web dyno and vanish on dyno restart.

The consequence today: every Heroku deploy, daily restart, or OOM kills in-flight `NarrationJob` and `SceneAuditJob` runs. The existing `NarrationJob` rescue (commit `db9b7f2`) catches and marks the event errored, so the UI no longer freezes mid-stream — but the work is silently lost. Beyond data loss, jobs share Puma's thread pool with HTTP request handling, so a long narration blocks request serving.

This spec wires Solid Queue end-to-end with the "in-Puma" topology recommended by the issue: jobs persist in Postgres, survive restarts, and the same Puma process serves both HTTP and background work. The trade-off (jobs and requests competing for the same thread pool) is acceptable at the current single-user alpha scale. A separate worker dyno is the upgrade path when throughput justifies it.

This spec also adds Mission Control — Jobs as the admin-side dashboard at `admin.gygaxagain.com/jobs`, mounted behind the existing Devise authentication.

## Scope

In:

- Install Solid Queue: `bin/rails solid_queue:install` generates `config/queue.yml`, `config/recurring.yml`, and the queue schema migrations in `db/queue_migrate/`.
- Run the migrations against the `queue` database (already declared as a separate logical database in `config/database.yml`).
- Set `config.active_job.queue_adapter = :solid_queue` and `config.solid_queue.connects_to = { database: { writing: :queue } }` in both `config/environments/production.rb` and `config/environments/development.rb`.
- Set `SOLID_QUEUE_IN_PUMA=1` on the Heroku app config.
- Add `mission_control-jobs` to the Gemfile.
- Set `config.mission_control.jobs.base_controller_class = "Admin::ApplicationController"` so the engine inherits admin authentication and CSRF protection.
- Mount the engine at `admin.gygaxagain.com/jobs` inside the existing admin routes.
- Add one request spec asserting the dashboard route enforces authentication.

Out (deferred or out of scope):

- Separate worker dyno (Option 2 from the issue). Procfile and `heroku ps:scale worker=1` changes are not part of this work. The upgrade is a one-commit follow-up once Puma threads contend with job throughput.
- Recurring task configuration. `config/recurring.yml` is generated empty; populated when a recurring task is actually needed.
- Solid Cache configuration. The gem is present but unconfigured; that's a separate concern unrelated to job persistence.
- Solid Cable `TrimJob` log noise ([#27](https://github.com/barriault/gygaxagain/issues/27)). Tracked separately; this work doesn't touch it.
- Job retry strategy tuning. Solid Queue defaults (5 retries with exponential backoff) are accepted as-is.
- Adding a Mission Control link to `Admin::NavComponent`. The dashboard is bookmarkable; no nav entry until the user actually wants one.
- Test environment adapter changes. `:test` (the Rails default) remains active so existing `ActiveJob::TestHelper` usage keeps working unchanged.

## Architecture

### Solid Queue installation

`bin/rails solid_queue:install` generates:

- `config/queue.yml` — worker/dispatcher/scheduler config. Default shape (one worker pulling from all queues) is appropriate for the in-Puma topology. No edits needed.
- `config/recurring.yml` — empty list of recurring tasks. No tasks added yet.
- `db/queue_migrate/<timestamp>_create_solid_queue_tables.rb` — the bundle migration creating eleven tables (`solid_queue_jobs`, `_processes`, `_ready_executions`, `_scheduled_executions`, `_blocked_executions`, `_claimed_executions`, `_failed_executions`, `_semaphores`, `_recurring_tasks`, `_recurring_executions`, `_pauses`).

`config/database.yml` already declares the `queue` database in production (and a single-db setup in development). Running `bin/rails db:prepare` applies the queue migrations to the appropriate database.

The plan should verify the generator's output and call out anything beyond the expected three files (generator may add `config/initializers/` entries or modify `config/application.rb` — the plan reviews the diff carefully and decides whether to keep or revert each change).

### Queue adapter configuration

`config/environments/production.rb`:

```ruby
config.active_job.queue_adapter = :solid_queue
config.solid_queue.connects_to = { database: { writing: :queue } }
```

The previously-commented-out `# config.active_job.queue_adapter = :resque` line is removed in the same edit.

`config/environments/development.rb`:

```ruby
config.active_job.queue_adapter = :solid_queue
config.solid_queue.connects_to = { database: { writing: :queue } }
```

Same shape — prod/dev parity. Forces local dev to use the real adapter and exposes timing/persistence issues before they hit Heroku.

`config/environments/test.rb` is untouched. The `:test` adapter (Rails default) is what `ActiveJob::TestHelper` expects; the existing job specs in `spec/jobs/`, `spec/integration/`, `spec/requests/play/`, and `spec/system/phase_8_narrator_streaming_spec.rb` all work against it.

`config/puma.rb` is unchanged. The existing line `plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]` does the right thing — it just needs the env var armed.

### Heroku config

```
heroku config:set SOLID_QUEUE_IN_PUMA=1
```

This is the production go-live switch. Without it, the Puma plugin doesn't load and jobs queued via `perform_later` pile up in `solid_queue_ready_executions` with nothing draining them.

### Mission Control mount

`Gemfile`:

```ruby
gem "mission_control-jobs"
```

`config/application.rb`:

```ruby
config.mission_control.jobs.base_controller_class = "Admin::ApplicationController"
```

This makes Mission Control's controllers inherit from `Admin::ApplicationController`, picking up its Devise `before_action :authenticate_user!`, its layout, and its CSRF protection. Without this assignment, the engine uses its own `ActionController::Base` ancestor and the dashboard is publicly accessible — a critical security gap.

`config/routes/admin.rb`:

```ruby
constraints subdomain: "admin" do
  scope module: "admin", as: :admin do
    # ...existing routes...
    mount MissionControl::Jobs::Engine, at: "/jobs"
  end
end
```

Mounting inside the admin subdomain constraints inherits the subdomain check; mounting inside the `scope module: "admin"` block ensures the engine sees the admin URL helpers. The mount must be inside both blocks.

### Existing jobs

No changes. `NarrationJob` (`queue_as :narration`) and `SceneAuditJob` (`queue_as :default`) are processed by the default Solid Queue worker, which pulls from all queues. No queue-specific routing or priority changes needed.

## Tests

### New test

- `spec/requests/admin/jobs_spec.rb` — one describe block, two `it` blocks:
  - Signed-in user gets `:ok` when hitting `/jobs`.
  - Unauthenticated user gets redirected to apex sign-in.

This verifies the mount + auth wiring without descending into Mission Control's internal pages. Mission Control's own engine tests cover deeper functionality.

### No changes to existing tests

Existing job specs (`spec/jobs/narration_job_spec.rb`, `spec/jobs/scene_audit_job_spec.rb`), integration specs that use `perform_now` or `perform_later`, and the streaming system spec all continue to use the `:test` adapter and work unchanged.

### Migration verification

After `bin/rails db:prepare`, the queue schema dump (whatever path Rails 8 uses for the secondary database — likely `db/queue_schema.rb` or a section of `db/schema.rb`) must contain the eleven `solid_queue_*` tables. A grep verifies this; the plan includes that step explicitly.

### Production smoke

After deploy, the rollout verification sequence is:

1. `heroku config:set SOLID_QUEUE_IN_PUMA=1` (if not already set in step 0).
2. `git push heroku main` — release hook runs migrations.
3. `heroku run rails runner "puts SolidQueue::Job.table_exists?"` → `true`.
4. `heroku run rails runner "puts ActiveJob::Base.queue_adapter.class"` → `ActiveJob::QueueAdapters::SolidQueueAdapter`.
5. Trigger a narration; tail `heroku logs` for `[SolidQueue] Performed` entries.
6. `heroku ps:restart` mid-stream; observe that the job state in `solid_queue_claimed_executions` survives and the worker reclaims it.
7. `admin.gygaxagain.com/jobs` returns 200 when signed in, 302 to sign-in otherwise.

## File inventory

New files:

- `config/queue.yml`
- `config/recurring.yml`
- `db/queue_migrate/<timestamp>_create_solid_queue_tables.rb`
- `spec/requests/admin/jobs_spec.rb`
- Schema dump for the queue database (Rails 8 generates this automatically after migration).

Modified files:

- `Gemfile` — add `gem "mission_control-jobs"`.
- `Gemfile.lock` — regenerated by `bundle install`.
- `config/environments/production.rb` — uncomment/replace the queue adapter line, add `connects_to`.
- `config/environments/development.rb` — add queue adapter + `connects_to`.
- `config/application.rb` — add `config.mission_control.jobs.base_controller_class`.
- `config/routes/admin.rb` — add the engine mount.

Heroku-side (not in git):

- `heroku config:set SOLID_QUEUE_IN_PUMA=1`.

No deletions.

## Acceptance criteria

1. `heroku run rails runner "puts ActiveJob::Base.queue_adapter.class"` returns `ActiveJob::QueueAdapters::SolidQueueAdapter` (not `AsyncAdapter`).
2. The eleven `solid_queue_*` tables exist in the production Postgres queue database (`heroku run rails runner "puts SolidQueue::Job.table_exists?"` returns `true`).
3. `SOLID_QUEUE_IN_PUMA=1` is set on the Heroku app (`heroku config:get SOLID_QUEUE_IN_PUMA` returns `1`).
4. `GET admin.gygaxagain.com/jobs` returns 200 when authenticated, redirects to apex sign-in otherwise.
5. After `heroku ps:restart`, an in-flight narration job's state remains in Postgres (`solid_queue_claimed_executions` row survives) and the worker resumes it on dyno boot.
6. The full RSpec admin suite continues to pass; the one new request spec covers the `/jobs` mount.
7. RuboCop, erb_lint, and Brakeman remain clean (no new offenses introduced).
8. The development environment uses Solid Queue (`bin/rails runner "puts ActiveJob::Base.queue_adapter.class"` in dev returns `ActiveJob::QueueAdapters::SolidQueueAdapter`).

## Self-review notes

The riskiest piece is the Mission Control mount. If `base_controller_class` is misconfigured or the engine loads before `Admin::ApplicationController` is autoloaded, the dashboard becomes either broken or publicly accessible — the security gap is severe enough that the plan must include an explicit assertion in `spec/requests/admin/jobs_spec.rb` that unauthenticated requests are redirected. The plan should also include a manual visit check in production (step 7 of the smoke sequence).

The second risk is what `solid_queue:install` adds beyond the documented three files. The Rails 8 generator has historically added `connects_to` config to a separate initializer instead of `production.rb`, and may also add a `config/initializers/solid_queue.rb`. The plan should explicitly review the generator's diff before committing and consolidate any duplicate config into the locations called out in this spec.

The third risk is the multi-database schema dump location. Rails 8 may put the queue schema in `db/queue_schema.rb` (separate file) or merge it into the main `db/schema.rb`. The plan should run the migration once and observe where the schema dump lands, then add that file to the new-files list.

The dev/prod parity choice means local development now requires a `bin/dev` startup that boots Solid Queue alongside Puma. If the developer doesn't have the queue tables created locally, narration jobs queued via `perform_later` will raise `ActiveRecord::StatementInvalid`. The plan needs a "first-run" step that runs `bin/rails db:prepare` to set up the queue tables locally before the first `bin/dev` invocation.

The "no separate worker dyno" choice is fine for alpha but the moment two players are using the app concurrently, or a single player triggers a long narration while submitting another action, the Puma thread starvation issue surfaces. The follow-up Procfile addition is documented in the issue and not blocked by this spec — but the user should be aware that they're a `git push` and a `ps:scale` away from a more durable setup when needed.

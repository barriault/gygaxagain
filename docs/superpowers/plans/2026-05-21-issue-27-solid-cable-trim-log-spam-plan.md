# Issue #27 — Solid Cable autotrim → scheduled trim — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stop Solid Cable from running `TrimJob.perform_now` after every broadcast in production; instead, trim hourly on Solid Queue's recurring scheduler so production logs stay readable during streaming narrations.

**Architecture:** Disable autotrim in `config/cable.yml` (production block only). Add a new `TrimCableMessagesJob` that drains all expired `SolidCable::Message` rows in batched DELETEs. Schedule it via `config/recurring.yml` on Solid Queue (already wired to production in [#18](https://github.com/barriault/gygaxagain/issues/18)).

**Tech Stack:** Rails 8, Solid Cable 3.0.12, Solid Queue (in_puma mode), RSpec, PostgreSQL multi-db (primary + queue + cable).

**Spec reference:** `docs/superpowers/specs/2026-05-21-issue-27-solid-cable-trim-log-spam-design.md`

---

## File map

| File | Action | Responsibility |
|------|--------|----------------|
| `app/jobs/trim_cable_messages_job.rb` | Create | The new job — loops batched DELETEs of expired Solid Cable messages until none remain. |
| `config/cable.yml` | Modify | Add `autotrim: false` to the production block. |
| `config/recurring.yml` | Modify | Add `trim_cable_messages` entry to the production block. |
| `spec/jobs/trim_cable_messages_job_spec.rb` | Create | Behavior coverage for the new job (drain, partial, empty). Includes per-file table setup since the test DB has no `solid_cable_messages` table by default. |
| `spec/config/cable_config_spec.rb` | Create | Structural guard — production cable config has `autotrim: false`. |
| `spec/config/recurring_config_spec.rb` | Create | Structural guard — production recurring config has a `trim_cable_messages` entry pointing at the new job class. |

---

## Task 1: TrimCableMessagesJob (red → green)

**Files:**
- Create: `spec/jobs/trim_cable_messages_job_spec.rb`
- Create: `app/jobs/trim_cable_messages_job.rb`

**Background for the test setup:** `SolidCable::Message` is provided by the `solid_cable` gem. In test env, `config/cable.yml` uses `adapter: test` with no `connects_to:` key, so `SolidCable.connects_to` returns `{}`, the model's `connects_to(...)` guard skips, and the model falls back to the **primary** ActiveRecord connection. The primary test DB does not include the `solid_cable_messages` table (it only exists in `db/cable_migrate/`). The spec creates it idempotently in a `before(:all)` block so examples can insert real rows.

- [ ] **Step 1: Write the failing spec**

Create `spec/jobs/trim_cable_messages_job_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe TrimCableMessagesJob, type: :job do
  before(:all) do
    ActiveRecord::Base.connection.create_table :solid_cable_messages, if_not_exists: true do |t|
      t.binary :channel, limit: 1024, null: false
      t.binary :payload, limit: 536_870_912, null: false
      t.datetime :created_at, null: false
      t.integer :channel_hash, limit: 8, null: false

      t.index :channel
      t.index :channel_hash
      t.index :created_at
    end
  end

  let(:retention) { SolidCable.message_retention }
  let(:expired_at) { (retention + 1.hour).ago }
  let(:fresh_at)   { 1.minute.ago }

  def insert_messages(count, created_at:)
    rows = Array.new(count) do |i|
      {
        channel: "test_channel",
        payload: "msg_#{i}",
        channel_hash: SolidCable::Message.channel_hash_for("test_channel"),
        created_at: created_at
      }
    end
    SolidCable::Message.insert_all(rows)
  end

  before { SolidCable::Message.delete_all }

  it "drains every trimmable message across multiple batches" do
    insert_messages(250, created_at: expired_at)
    expect(SolidCable::Message.trimmable.count).to eq(250)

    described_class.perform_now

    expect(SolidCable::Message.trimmable.count).to eq(0)
    expect(SolidCable::Message.count).to eq(0)
  end

  it "leaves messages newer than message_retention alone" do
    insert_messages(50, created_at: expired_at)
    insert_messages(30, created_at: fresh_at)

    described_class.perform_now

    expect(SolidCable::Message.count).to eq(30)
    expect(SolidCable::Message.trimmable.count).to eq(0)
  end

  it "returns cleanly when nothing is trimmable" do
    insert_messages(10, created_at: fresh_at)

    expect { described_class.perform_now }.not_to raise_error
    expect(SolidCable::Message.count).to eq(10)
  end
end
```

- [ ] **Step 2: Run spec, confirm it fails on the missing constant**

Run: `bundle exec rspec spec/jobs/trim_cable_messages_job_spec.rb`

Expected: `NameError: uninitialized constant TrimCableMessagesJob` (or all three examples fail with that error).

- [ ] **Step 3: Implement the job**

Create `app/jobs/trim_cable_messages_job.rb`:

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

Notes for the implementer:
- `non_blocking_lock` is a class method defined on `SolidCable::Record` (the abstract base of `SolidCable::Message`) that emits `FOR UPDATE SKIP LOCKED` on PostgreSQL.
- `SolidCable.trim_batch_size` defaults to 100. With 250 rows, the loop runs 3 times (100 + 100 + 50 → empty break).
- No outer transaction — each batch DELETE commits independently so a long sweep does not hold a transaction open.

- [ ] **Step 4: Run spec, confirm all three examples pass**

Run: `bundle exec rspec spec/jobs/trim_cable_messages_job_spec.rb`

Expected: `3 examples, 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add app/jobs/trim_cable_messages_job.rb spec/jobs/trim_cable_messages_job_spec.rb
git commit -m "Add TrimCableMessagesJob that drains expired Solid Cable messages (#27)"
```

---

## Task 2: Disable autotrim in cable.yml (red → green)

**Files:**
- Create: `spec/config/cable_config_spec.rb`
- Modify: `config/cable.yml` (production block only)

- [ ] **Step 1: Write the failing config spec**

Create `spec/config/cable_config_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Cable configuration", type: :config do
  let(:production_config) do
    Rails.application.config_for(:cable, env: "production")
  end

  it "disables autotrim in production so TrimCableMessagesJob handles cleanup" do
    expect(production_config[:autotrim]).to eq(false)
  end

  it "keeps the solid_cable adapter and 1-day retention in production" do
    expect(production_config[:adapter]).to eq("solid_cable")
    expect(production_config[:message_retention]).to eq("1.day")
  end
end
```

- [ ] **Step 2: Run spec, confirm the autotrim assertion fails**

Run: `bundle exec rspec spec/config/cable_config_spec.rb`

Expected: first example fails — `expected: false, got: nil` (the key isn't set yet, so `production_config[:autotrim]` is `nil`, not `false`). Second example passes.

- [ ] **Step 3: Edit `config/cable.yml`**

Add `autotrim: false` to the production block. The full production block should be:

```yaml
production:
  adapter: solid_cable
  connects_to:
    database:
      writing: cable
  polling_interval: 0.1.seconds
  message_retention: 1.day
  autotrim: false
```

Do not modify the `development:` or `test:` blocks.

- [ ] **Step 4: Run spec, confirm both examples pass**

Run: `bundle exec rspec spec/config/cable_config_spec.rb`

Expected: `2 examples, 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add config/cable.yml spec/config/cable_config_spec.rb
git commit -m "Disable Solid Cable autotrim in production (#27)"
```

---

## Task 3: Schedule the trim job in recurring.yml (red → green)

**Files:**
- Create: `spec/config/recurring_config_spec.rb`
- Modify: `config/recurring.yml` (production block only)

- [ ] **Step 1: Write the failing config spec**

Create `spec/config/recurring_config_spec.rb`:

```ruby
require "rails_helper"
require "yaml"

RSpec.describe "Recurring jobs configuration", type: :config do
  let(:production_recurring) do
    YAML.load_file(Rails.root.join("config/recurring.yml"))["production"]
  end

  describe "trim_cable_messages" do
    let(:entry) { production_recurring["trim_cable_messages"] }

    it "is present so Solid Cable messages get cleaned up after autotrim is disabled" do
      expect(entry).to be_a(Hash)
    end

    it "invokes TrimCableMessagesJob" do
      expect(entry["class"]).to eq("TrimCableMessagesJob")
    end

    it "runs hourly on a different minute from clear_solid_queue_finished_jobs" do
      expect(entry["schedule"]).to match(/every hour/)
      sq_clear = production_recurring["clear_solid_queue_finished_jobs"]
      expect(entry["schedule"]).not_to eq(sq_clear["schedule"])
    end
  end
end
```

- [ ] **Step 2: Run spec, confirm three examples fail**

Run: `bundle exec rspec spec/config/recurring_config_spec.rb`

Expected: all three examples fail — `expected #<...> to be a kind of Hash` (entry is `nil`).

- [ ] **Step 3: Edit `config/recurring.yml`**

Append the `trim_cable_messages` entry under the existing `production:` block. The full production block should become:

```yaml
production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12
  trim_cable_messages:
    class: TrimCableMessagesJob
    schedule: every hour at minute 17
```

- [ ] **Step 4: Run spec, confirm all three examples pass**

Run: `bundle exec rspec spec/config/recurring_config_spec.rb`

Expected: `3 examples, 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add config/recurring.yml spec/config/recurring_config_spec.rb
git commit -m "Schedule TrimCableMessagesJob hourly in production (#27)"
```

---

## Task 4: Full-suite verification

- [ ] **Step 1: Run the full RSpec suite**

Run: `bundle exec rspec`

Expected: all examples pass, no new failures from this branch's changes. If something unrelated is red on `main`, note it but don't fix it in this branch.

- [ ] **Step 2: Run RuboCop and erb_lint**

Run: `bundle exec rubocop app/jobs/trim_cable_messages_job.rb spec/jobs/trim_cable_messages_job_spec.rb spec/config/`

Expected: no offenses. If style offenses appear, fix them (do not auto-correct anything outside the files this plan touches).

- [ ] **Step 3: Sanity-check `recurring.yml` parses under the Solid Queue loader**

Run: `bundle exec rails runner 'pp YAML.load_file("config/recurring.yml")["production"]["trim_cable_messages"]'`

Expected output (whitespace may vary):
```
{"class"=>"TrimCableMessagesJob", "schedule"=>"every hour at minute 17"}
```

- [ ] **Step 4: Branch is ready — no commit in this task**

All three feature commits have already landed. No additional commit needed.

---

## Post-merge verification (manual, after deploy)

Not part of the plan execution, captured here so the deployer doesn't have to dig:

1. After deploy, run: `heroku run rails runner 'puts SolidCable.autotrim?'` — expected: `false`.
2. After the next streaming narration, tail `heroku logs --tail --source app` and confirm no `[SolidCable::TrimJob]` lines interleave with `[NarrationJob]`.
3. Within an hour after deploy, open Mission Control at `admin.gygaxagain.com/jobs` and confirm `TrimCableMessagesJob` shows up under recurring tasks and has at least one successful execution.
4. After ~25h, run: `heroku run rails runner 'puts SolidCable::Message.count'` and confirm the number reflects roughly the last hour-and-change of broadcasts (not 25h worth).

---

## Self-review notes (already addressed inline)

- **Spec coverage:** every section of the design spec maps to a task. Autotrim disable → Task 2. New job → Task 1. Recurring entry → Task 3. Three testing specs from the design → split across Tasks 1, 2, 3 (one per task). Verification steps from the design → in "Post-merge verification" section.
- **Placeholder scan:** no TBD, no "implement later", every code block contains the actual code.
- **Type consistency:** `TrimCableMessagesJob` is the class name everywhere. `SolidCable.trim_batch_size` and `SolidCable.message_retention` are public methods on the gem's module (verified). `non_blocking_lock` is on `SolidCable::Record` (verified).
- **Test infra consistency:** the job spec creates the `solid_cable_messages` table in `before(:all)` using `if_not_exists: true`, so it's idempotent across the suite. The columns and indexes match `db/cable_migrate/20260515210000_create_solid_cable_messages.rb`.

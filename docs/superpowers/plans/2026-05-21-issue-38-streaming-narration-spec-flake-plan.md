# Issue #38 — Streaming-narration spec flake fix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate two distinct race conditions causing intermittent failures in `spec/system/phase_8_narrator_streaming_spec.rb` and `spec/system/phase_9_1_turn_discipline_spec.rb` by synchronizing the test thread on the DB row, not on DOM broadcasts.

**Architecture:** Introduce a single test helper `wait_for_latest_narration_complete!(scene:)` that polls `scene.events` for the latest `kind: "narration"` row and returns when its payload status is `"complete"` or `"errored"`. The DB row is the authoritative job-lifecycle signal; polling it is independent of queue adapter (`:inline` vs `:test` + `perform_enqueued_jobs`) and independent of whether broadcasts make it across the WebSocket. Call sites: after the POST that enqueues a `NarrationJob` (phase 9.1) and after `perform_enqueued_jobs` (phase 8).

**Tech Stack:** RSpec, Capybara/Selenium, Rails 8 (ActiveJob, ActionCable), PostgreSQL.

**Design doc:** `docs/superpowers/specs/2026-05-21-issue-38-streaming-narration-spec-flake-design.md`

---

### Task 1: Add `wait_for_latest_narration_complete!` helper (TDD)

**Files:**
- Create: `spec/support/narration_sync.rb`
- Create: `spec/support_helpers/narration_sync_helpers_spec.rb`

The helper polls a fresh DB read every 50ms and returns when status reaches a terminal value, or raises with the last observed status on timeout. We unit-test it directly (no Selenium) so the polling, terminal-state recognition, latest-event selection, and timeout-message paths are all covered before we wire it into the slow system specs.

- [ ] **Step 1: Write the failing unit spec**

Create `spec/support_helpers/narration_sync_helpers_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe NarrationSyncHelpers do
  include NarrationSyncHelpers

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:scene)    { create(:scene, campaign: campaign) }

  describe "#wait_for_latest_narration_complete!" do
    it "returns immediately when the latest narration event is already complete" do
      event = create(:event, scene: scene, kind: "narration",
                     payload: { "text" => "done", "status" => "complete" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(event)
    end

    it "returns when the latest narration event is errored" do
      event = create(:event, scene: scene, kind: "narration",
                     payload: { "text" => "boom", "status" => "errored" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(event)
    end

    it "returns the latest narration event by id when it is terminal" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "old", "status" => "errored" })
      latest = create(:event, scene: scene, kind: "narration",
                      payload: { "text" => "new", "status" => "complete" })

      result = wait_for_latest_narration_complete!(scene: scene, timeout: 1)

      expect(result).to eq(latest)
      expect(result.payload["status"]).to eq("complete")
    end

    it "ignores older terminal rows when the latest is still streaming" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "old", "status" => "complete" })
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "new", "status" => "streaming" })

      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/last status="streaming"/)
    end

    it "raises with the last observed status when it times out" do
      create(:event, scene: scene, kind: "narration",
             payload: { "text" => "...", "status" => "streaming" })

      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/timed out after 0\.2s.*last status="streaming"/m)
    end

    it "raises with nil status when no narration event exists" do
      expect {
        wait_for_latest_narration_complete!(scene: scene, timeout: 0.2)
      }.to raise_error(/last status=nil/)
    end
  end
end
```

- [ ] **Step 2: Run the spec and verify it fails**

Run: `bundle exec rspec spec/support_helpers/narration_sync_helpers_spec.rb`

Expected: failures referencing `uninitialized constant NarrationSyncHelpers` (the module hasn't been defined yet).

- [ ] **Step 3: Implement the helper module**

Create `spec/support/narration_sync.rb`:

```ruby
# Synchronize the test thread on the NarrationJob lifecycle via the DB row,
# rather than via Turbo broadcasts. The DB row is the authoritative signal:
# NarrationJob#finalize_success / #finalize_error commit "complete" or "errored"
# inside a with_lock + update! before any broadcast is attempted, so a fresh
# read of the row will reflect the terminal state regardless of queue adapter
# (:inline vs :test + perform_enqueued_jobs) and regardless of whether the
# broadcast reached the browser.
module NarrationSyncHelpers
  TERMINAL_NARRATION_STATUSES = %w[complete errored].freeze

  # Block until the scene's most recent narration event reaches a terminal
  # status ("complete" or "errored"). Returns the reloaded event. Raises on
  # timeout with the last observed status, so a failure points at what didn't
  # finish (e.g. last status="streaming" means the job committed flushes but
  # never finalized).
  def wait_for_latest_narration_complete!(scene:, timeout: 10)
    deadline    = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    last_status = nil

    loop do
      event       = scene.events.where(kind: "narration").order(:id).last
      last_status = event&.payload&.dig("status")
      return event if TERMINAL_NARRATION_STATUSES.include?(last_status)

      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise "wait_for_latest_narration_complete! timed out after #{timeout}s; " \
              "last status=#{last_status.inspect} for scene #{scene.id}"
      end

      sleep 0.05
    end
  end
end

RSpec.configure do |c|
  c.include NarrationSyncHelpers, type: :system
end
```

Note: `spec/rails_helper.rb:28` auto-requires every `spec/support/**/*.rb` file, so no further wiring is needed for system specs. The unit spec for the helper explicitly does `include NarrationSyncHelpers` because the helper is only auto-included for `type: :system`.

- [ ] **Step 4: Run the unit spec and verify it passes**

Run: `bundle exec rspec spec/support_helpers/narration_sync_helpers_spec.rb`

Expected: 6 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add spec/support/narration_sync.rb spec/support_helpers/narration_sync_helpers_spec.rb
git commit -m "$(cat <<'EOF'
Add wait_for_latest_narration_complete! test helper (issue #38)

Polls scene.events for the latest narration row and returns when the
payload status is "complete" or "errored". Raises on timeout with the
last observed status. Synchronizes system specs on the DB row instead
of Turbo broadcasts, which removes the queue-adapter and WebSocket-
delivery races identified in the design doc.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 2: Wire helper into `phase_9_1` solo-PC scenario

**Files:**
- Modify: `spec/system/phase_9_1_turn_discipline_spec.rb:113-119`

Race A applies here: `click_button "Send"` fires a `fetch`, then the very next line `visit play_campaign_scene_path(...)` navigates and can cancel the in-flight POST before the inline `NarrationJob` reaches `finalize_success`. Insert the helper between the click and the visit so we don't reload until the DB row is terminal.

- [ ] **Step 1: Modify the solo-PC scenario**

In `spec/system/phase_9_1_turn_discipline_spec.rb`, change the block at lines 113–119 from:

```ruby
      fill_in "text", with: "I step through the arch."
      click_button "Send"

      # Resolution narration was created and the job ran synchronously. The broadcast_replace
      # fires but the resolution element was not in the initial DOM, so the browser doesn't
      # update in real-time. Reload to render all events from the DB.
      visit play_campaign_scene_path(campaign, scene)
```

to:

```ruby
      fill_in "text", with: "I step through the arch."
      click_button "Send"

      # Synchronize on the DB row: don't reload until NarrationJob has finalized.
      # Without this, `visit` can race the POST and cancel the in-flight inline job.
      wait_for_latest_narration_complete!(scene: scene)

      # Resolution narration was created and the job ran synchronously. The broadcast_replace
      # fires but the resolution element was not in the initial DOM, so the browser doesn't
      # update in real-time. Reload to render all events from the DB.
      visit play_campaign_scene_path(campaign, scene)
```

- [ ] **Step 2: Run the scenario and verify it passes**

Run: `bundle exec rspec spec/system/phase_9_1_turn_discipline_spec.rb -e "frames on load, then resolves after one declaration"`

Expected: 1 example, 0 failures.

- [ ] **Step 3: Commit**

```bash
git add spec/system/phase_9_1_turn_discipline_spec.rb
git commit -m "$(cat <<'EOF'
Sync solo-PC phase_9_1 spec on DB row (issue #38)

Calls wait_for_latest_narration_complete! between the declaration POST
and the page reload. Removes the race where `visit` cancels the
in-flight inline NarrationJob before finalize_success commits.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 3: Wire helper into `phase_9_1` companion-check scenario, remove the second-reload hack

**Files:**
- Modify: `spec/system/phase_9_1_turn_discipline_spec.rb:191-208`

The first `click_button "Send"` in this scenario (the player's declaration) only creates a `gm_collection_prompt` — no `NarrationJob` runs, so no helper call is needed there. The second `click_button "Send"` (`"they hold"`) triggers the resolution `NarrationJob`. Insert the helper after the second click, then drop the `if page.has_css?("[data-narration-status='streaming']", wait: 3) { visit ... }` guard — the helper makes the second-reload-if-streaming hack unnecessary.

- [ ] **Step 1: Modify the companion-check scenario**

In `spec/system/phase_9_1_turn_discipline_spec.rb`, change the block at lines 191–208 from:

```ruby
      # "they hold" matches INCLUSIVE_GROUP_RE in the regex DeclarationParser →
      # Caine declaration → advance_turn with companion_prompt_offered? true →
      # enqueue_resolution → NarrationJob runs inline in the POST's server thread.
      fill_in "text", with: "they hold"
      click_button "Send"

      # Reload to see the resolution narration. The NarrationJob may still be running
      # inline in the POST thread when we arrive, so the narration might initially show
      # as streaming (status: "streaming"). We wait for the broadcast to finalize it,
      # or if that fails (broadcast is to the old Action Cable connection), we reload again.
      visit play_campaign_scene_path(campaign, scene)

      # If the inline NarrationJob hasn't committed yet (race condition with page reload),
      # the narration shows as streaming. Wait, then reload once more.
      if page.has_css?("[data-narration-status='streaming']", wait: 3)
        visit play_campaign_scene_path(campaign, scene)
      end
```

to:

```ruby
      # "they hold" matches INCLUSIVE_GROUP_RE in the regex DeclarationParser →
      # Caine declaration → advance_turn with companion_prompt_offered? true →
      # enqueue_resolution → NarrationJob runs inline in the POST's server thread.
      fill_in "text", with: "they hold"
      click_button "Send"

      # Synchronize on the DB row before reloading. The helper waits for the
      # inline NarrationJob's finalize_success to commit, which removes the
      # second-reload-if-streaming hack that previously masked this race.
      wait_for_latest_narration_complete!(scene: scene)

      # Reload to render the resolution narration from the DB.
      visit play_campaign_scene_path(campaign, scene)
```

- [ ] **Step 2: Run the scenario and verify it passes**

Run: `bundle exec rspec spec/system/phase_9_1_turn_discipline_spec.rb -e "frames, collects declaration, prompts companion check, then resolves on group shortcut"`

Expected: 1 example, 0 failures.

- [ ] **Step 3: Commit**

```bash
git add spec/system/phase_9_1_turn_discipline_spec.rb
git commit -m "$(cat <<'EOF'
Sync companion-check phase_9_1 spec on DB row, drop reload hack (issue #38)

Replaces the second-reload-if-streaming workaround with a single call
to wait_for_latest_narration_complete! before the reload. The helper
deterministically waits for the inline NarrationJob to finalize, so a
single reload renders the resolution narration directly.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 4: Wire helper into `phase_8`, drop the live-broadcast assertion

**Files:**
- Modify: `spec/system/phase_8_narrator_streaming_spec.rb:73-77`

Race B applies here: with `:test` adapter + `perform_enqueued_jobs` + async ActionCable, the job's `flush(status: "streaming")` broadcasts and the `finalize_success(status: "complete")` broadcast can arrive at the live browser out of order, leaving the DOM stamped `streaming` even after the DB is `complete`. The design's tradeoff: stop asserting the live broadcast UX in this system spec (covered by `spec/lib/llm/call_spec.rb` and `spec/lib/llm/providers/anthropic_streaming_spec.rb` at a lower layer) and instead assert "final state renders correctly on reload."

- [ ] **Step 1: Modify the phase 8 spec**

In `spec/system/phase_8_narrator_streaming_spec.rb`, change the block at lines 73–77 from:

```ruby
    # NarrationJob is now enqueued. Run it so the streamed narration arrives
    # via ActionCable and updates the DOM.
    perform_enqueued_jobs

    expect(page).to have_text("The bartender looks up. He waves you over.", wait: 10)
    expect(page).not_to have_css("[data-narration-status='streaming']")
```

to:

```ruby
    # NarrationJob is now enqueued. Run it so the streamed narration is written
    # to the DB. The ActionCable broadcasts fire too, but we no longer assert on
    # live delivery here — async-adapter broadcast ordering across a live
    # Selenium WebSocket can re-stamp the DOM as streaming after the complete
    # broadcast arrives, which races the test thread. The streaming/broadcast
    # UX is covered at a lower layer by spec/lib/llm/call_spec.rb and
    # spec/lib/llm/providers/anthropic_streaming_spec.rb.
    perform_enqueued_jobs
    wait_for_latest_narration_complete!(scene: scene)
    visit play_campaign_scene_path(campaign, scene)

    expect(page).to have_text("The bartender looks up. He waves you over.")
    expect(page).not_to have_css("[data-narration-status='streaming']")
```

Note the shape change: the spec now asserts "final state renders correctly on reload," not "final state arrives via live broadcast within 10s." This is the explicit tradeoff in the design doc's Risks section.

- [ ] **Step 2: Run the spec and verify it passes**

Run: `bundle exec rspec spec/system/phase_8_narrator_streaming_spec.rb`

Expected: 1 example, 0 failures.

- [ ] **Step 3: Commit**

```bash
git add spec/system/phase_8_narrator_streaming_spec.rb
git commit -m "$(cat <<'EOF'
Sync phase_8 streaming spec on DB row; assert post-reload state (issue #38)

Replaces the live-broadcast wait (wait: 10 on streamed text) with:
  perform_enqueued_jobs
  wait_for_latest_narration_complete!(scene: scene)
  visit play_campaign_scene_path(campaign, scene)
The async ActionCable adapter can deliver the "complete" broadcast
before a trailing "streaming" flush, re-stamping the DOM and racing
the assertion. The streaming/broadcast UX remains covered by
spec/lib/llm/call_spec.rb and spec/lib/llm/providers/anthropic_streaming_spec.rb.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 5: Verification — 20 consecutive passes of the flake repro

**Files:** (none modified; verification only)

The design doc's acceptance criterion: 20 consecutive passes of the two specs together. The pre-fix flake rate was ~1 in 5–10, so 20 iterations would surface a regression with high probability.

- [ ] **Step 1: Run the 20-iteration loop**

Run:

```bash
for i in {1..20}; do
  echo "=== iteration $i ==="
  bundle exec rspec spec/system/phase_8_narrator_streaming_spec.rb \
                    spec/system/phase_9_1_turn_discipline_spec.rb \
    || { echo "FLAKE on iteration $i"; exit 1; }
done
echo "ALL 20 PASSED"
```

Expected: `ALL 20 PASSED`. If any iteration fails, the error message from `wait_for_latest_narration_complete!` (last observed status) points at which path didn't finish — diagnose and fix before declaring the issue done.

- [ ] **Step 2: Run the full system spec suite once to confirm no collateral damage**

Run: `bundle exec rspec spec/system/`

Expected: all examples pass. The helper is only included for `type: :system` and only invoked from the two specs we modified, so impact should be limited — but a single full-suite run catches anything unexpected (e.g. an autoload conflict).

- [ ] **Step 3: No commit needed for this task**

Verification produces no file changes. Move on to PR creation per the project's standard finishing workflow once Step 1 reports `ALL 20 PASSED`.

---

## Spec coverage check

| Design section | Covered by |
|---|---|
| Component 1: `wait_for_latest_narration_complete!` helper | Task 1 |
| Component 2: `phase_9_1` solo-PC call site | Task 2 |
| Component 2: `phase_9_1` companion-check call site + removal of reload hack | Task 3 |
| Component 2: `phase_8` call site + shape change | Task 4 |
| Verification: 20 consecutive passes | Task 5, Step 1 |
| Non-goals (no job changes, no CI retry, no global adapter change, no version stamps, no after-hook) | Honored by omission — no task touches `app/jobs/narration_job.rb`, CI config, queue adapter defaults, broadcast payload, or RSpec after hooks |

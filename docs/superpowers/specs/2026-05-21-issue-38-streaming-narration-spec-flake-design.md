# Issue #38 — Streaming-narration system spec flake fix

**Status:** Design
**Date:** 2026-05-21
**Issue:** [#38](https://github.com/barriault/gygaxagain/issues/38)

## Problem

Two system specs flake intermittently (~1 in 5–10 runs locally; observed once on CI):

- `spec/system/phase_8_narrator_streaming_spec.rb`
- `spec/system/phase_9_1_turn_discipline_spec.rb`

Both follow the same shape: stub Anthropic SSE, POST a player declaration that enqueues `NarrationJob`, assert the resolution narration text is visible. On failure the DOM shows the streaming placeholder `…` but the final text never lands.

Two distinct races feed the failure:

**Race A — `phase_9_1` (`:inline` adapter): test thread navigates before the POST completes.**
`click_button "Send"` on a Turbo-driven form fires a `fetch`. Selenium's click does not wait for that fetch. The very next line — `visit play_campaign_scene_path(...)` — navigates the browser, which can cancel the in-flight POST. If the server-side inline `NarrationJob` hasn't reached `finalize_success` yet when we read the reloaded page, the row's status is still `"streaming"` and the DOM shows `…`.

**Race B — `phase_8` (`perform_enqueued_jobs` + live broadcast): broadcast reordering across the WebSocket.**
After `perform_enqueued_jobs`, the DB row is `complete`, but the DOM update relies on three `broadcast_replace`s firing back-to-back from inside the job: `flush(status: "streaming")` × N, then `finalize_success(status: "complete")`. With the async ActionCable adapter delivering to a live Selenium WebSocket, a late streaming flush can land after the complete broadcast and re-stamp the DOM with `data-narration-status="streaming"`. The spec then times out on `wait: 10`.

## Goal

Make the streaming-narration system specs deterministic. Eliminate both races without changing product behavior. The product is fine — only the tests race it.

## Design

### Component 1: `wait_for_latest_narration_complete!` helper

New file: `spec/support/narration_sync.rb`.

```ruby
module NarrationSyncHelpers
  # Block until the scene's most recent narration event reaches status "complete"
  # or "errored". Returns the reloaded event. Raises on timeout with the last
  # observed status, so a failure points at what didn't finish.
  def wait_for_latest_narration_complete!(scene:, timeout: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    last_status = nil
    loop do
      event = scene.events.where(kind: "narration").order(:id).last
      last_status = event&.payload&.dig("status")
      return event if %w[complete errored].include?(last_status)
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise "wait_for_latest_narration_complete! timed out after #{timeout}s; " \
              "last status=#{last_status.inspect} for scene #{scene.id}"
      end
      sleep 0.05
    end
  end
end

RSpec.configure { |c| c.include NarrationSyncHelpers, type: :system }
```

The DB row is the single source of truth for the job lifecycle. It doesn't care whether we're on `:inline` or `:test` + `perform_enqueued_jobs`; it doesn't care whether a broadcast made it across the wire. When the row says `"complete"`, the work is done.

### Component 2: Use the helper at the two race points

**`spec/system/phase_9_1_turn_discipline_spec.rb` — solo PC scenario.**
After `click_button "Send"`:

```ruby
click_button "Send"
wait_for_latest_narration_complete!(scene: scene)
visit play_campaign_scene_path(campaign, scene)
```

**`spec/system/phase_9_1_turn_discipline_spec.rb` — companion-check scenario.**
This scenario has two `click_button "Send"` calls. The first (the player's
declaration) creates a `gm_collection_prompt` for the companion check; no
`NarrationJob` runs, so no helper call is needed. The second (`"they hold"`)
triggers the resolution `NarrationJob` — insert the helper after that one,
before the next `visit`. The existing
`if page.has_css?("[data-narration-status='streaming']", wait: 3) { visit ... }`
guard is removed — the helper makes the second-reload-if-streaming hack
unnecessary.

**`spec/system/phase_8_narrator_streaming_spec.rb`.**
After `perform_enqueued_jobs`:

```ruby
perform_enqueued_jobs
wait_for_latest_narration_complete!(scene: scene)
visit play_campaign_scene_path(campaign, scene)
expect(page).to have_text("The bartender looks up. He waves you over.")
expect(page).not_to have_css("[data-narration-status='streaming']")
```

Phase 8 changes shape: it now asserts "final state renders correctly on reload"
rather than "final state arrives via live broadcast within 10s". The
streaming/broadcast UX is still covered by lower-layer specs
(`spec/lib/llm/call_spec.rb`,
`spec/lib/llm/providers/anthropic_streaming_spec.rb`). If we later want to
assert live in-browser broadcasting in a system spec, we add a separate,
narrowly-scoped one — out of scope here.

## Non-goals

- No changes to `app/jobs/narration_job.rb` or the broadcast pipeline.
- No new CI retry logic. The issue explicitly forbids it.
- No global change to the queue adapter. `:inline` for `phase_9_1`,
  `:test` + `perform_enqueued_jobs` for `phase_8` — both keep working with the
  helper.
- No version stamps on broadcasts. Not needed once the test thread
  synchronizes on the DB.
- No forensic after-hook for failure capture. Deferred.

## Verification

Acceptance criterion: 20 consecutive passes of the issue's repro recipe.

```bash
for i in {1..20}; do
  bundle exec rspec spec/system/phase_8_narrator_streaming_spec.rb \
                    spec/system/phase_9_1_turn_discipline_spec.rb \
    || { echo "FLAKE on iteration $i"; break; }
done
```

The existing 1-in-5-to-10 flake rate would surface within 20 iterations with
high probability. "Passes once" is not sufficient.

## Risks

- **The helper races the `with_lock`/`update!` in `finalize_success`.** Mitigated:
  the poller reads a fresh row each iteration (no AR cache), and `update!`
  commits before returning, so a poll after the commit sees `"complete"`. 50ms
  poll granularity is safe.
- **Phase 8 no longer asserts the live broadcast UX in a browser.** Mitigated by
  lower-layer streaming-coverage specs. Called out explicitly so a future
  reader knows the coverage tradeoff.

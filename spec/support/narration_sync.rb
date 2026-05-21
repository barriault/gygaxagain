# Synchronize the test thread on the NarrationJob lifecycle via the DB row,
# rather than via Turbo broadcasts. The DB row is the authoritative signal:
# NarrationJob#finalize_success / #finalize_error commit "complete" or "errored"
# inside a with_lock + update! before any broadcast is attempted, so a fresh
# read of the row will reflect the terminal state regardless of queue adapter
# (:inline vs :test + perform_enqueued_jobs) and regardless of whether the
# broadcast reached the browser.
module NarrationSyncHelpers
  TERMINAL_NARRATION_STATUSES = %w[complete errored].freeze
  POLL_INTERVAL               = 0.05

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

      sleep POLL_INTERVAL
    end
  end
end

RSpec.configure do |c|
  c.include NarrationSyncHelpers, type: :system
end

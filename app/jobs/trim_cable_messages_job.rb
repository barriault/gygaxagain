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

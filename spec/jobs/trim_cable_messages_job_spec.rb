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

  after(:all) do
    ActiveRecord::Base.connection.drop_table :solid_cable_messages, if_exists: true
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

    delete_count = 0
    callback = lambda do |*, payload|
      delete_count += 1 if payload[:sql].to_s.start_with?(%(DELETE FROM "solid_cable_messages"))
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      described_class.perform_now
    end

    expect(SolidCable::Message.trimmable.count).to eq(0)
    expect(SolidCable::Message.count).to eq(0)
    expect(delete_count).to eq(3) # 250 / SolidCable.trim_batch_size(=100) rounds up to 3 batches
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

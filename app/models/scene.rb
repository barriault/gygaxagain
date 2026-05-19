# == Schema Information
#
# Table name: scenes
#
#  id          :bigint           not null, primary key
#  closed_at   :datetime
#  position    :integer          not null
#  slug        :string           not null
#  summary     :text
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  campaign_id :bigint           not null
#
# Indexes
#
#  index_scenes_on_campaign_id               (campaign_id)
#  index_scenes_on_campaign_id_and_position  (campaign_id,position)
#  index_scenes_on_campaign_id_and_slug      (campaign_id,slug) UNIQUE
#  index_scenes_on_closed_at                 (closed_at)
#
# Foreign Keys
#
#  fk_rails_...  (campaign_id => campaigns.id) ON DELETE => cascade
#
class Scene < ApplicationRecord
  belongs_to :campaign
  has_many :events, dependent: :destroy
  has_many :llm_calls, dependent: :nullify
  has_many :scene_secrets, dependent: :destroy
  alias_method :secrets, :scene_secrets
  has_many :audits, class_name: "SceneAudit", dependent: :destroy

  acts_as_list scope: :campaign

  before_validation :derive_slug, on: :create

  validates :title, presence: true, length: { maximum: 100 }
  validates :slug,  presence: true,
                    uniqueness: { scope: :campaign_id },
                    format: { with: /\A[a-z0-9-]+\z/, message: "must be lowercase letters, digits, and dashes" }

  def closed?
    closed_at.present?
  end

  # Returns the events that belong to the visit ending at the given
  # outbound scene_transition event. A "visit" is the contiguous run of
  # events on this scene starting at either (a) scene creation, or (b)
  # the previous scene_transition event with payload.to_scene_id == self.id,
  # and ending at the given outbound transition event (exclusive of the
  # transition event itself).
  def events_in_visit_ending_at(transition_event)
    raise ArgumentError, "not an outbound transition for this scene" unless
      transition_event.kind == "scene_transition" &&
      transition_event.payload["from_scene_id"] == id

    prior_entry = Event.joins(:scene)
                       .where(scenes: { campaign_id: campaign_id })
                       .where(kind: "scene_transition")
                       .where("payload ->> 'to_scene_id' = ?", id.to_s)
                       .where("occurred_at < ?", transition_event.occurred_at)
                       .order(occurred_at: :desc).first

    scope = events.where("occurred_at <= ?", transition_event.occurred_at)
                  .where.not(id: transition_event.id)
    scope = scope.where("occurred_at > ?", prior_entry.occurred_at) if prior_entry
    scope.order(:occurred_at, :id)
  end

  def current_visit_started_at
    prior_entry = Event.joins(:scene)
                       .where(scenes: { campaign_id: campaign_id })
                       .where(kind: "scene_transition")
                       .where("payload ->> 'to_scene_id' = ?", id.to_s)
                       .order(occurred_at: :desc).first
    prior_entry&.occurred_at
  end

  def current_visit_events
    started = current_visit_started_at
    scope = events
    scope = scope.where("occurred_at > ?", started) if started
    scope.order(:occurred_at, :id)
  end

  private

  def derive_slug
    return if slug.present?
    base = title.to_s.parameterize
    candidate = base
    if campaign
      n = 1
      while campaign.scenes.where.not(id: id).exists?(slug: candidate)
        n += 1
        candidate = "#{base}-#{n}"
      end
    end
    self.slug = candidate
  end
end

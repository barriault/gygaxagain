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
  has_one :audit, class_name: "SceneAudit", dependent: :destroy

  acts_as_list scope: :campaign

  before_validation :derive_slug, on: :create

  validates :title, presence: true, length: { maximum: 100 }
  validates :slug,  presence: true,
                    uniqueness: { scope: :campaign_id },
                    format: { with: /\A[a-z0-9-]+\z/, message: "must be lowercase letters, digits, and dashes" }

  def closed?
    closed_at.present?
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

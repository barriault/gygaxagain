# == Schema Information
#
# Table name: campaigns
#
#  id                :bigint           not null, primary key
#  chaos_factor      :integer          default(5), not null
#  description       :text
#  name              :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  main_character_id :bigint
#  start_scene_id    :bigint
#  user_id           :bigint           not null
#
# Indexes
#
#  index_campaigns_on_main_character_id       (main_character_id)
#  index_campaigns_on_start_scene_id          (start_scene_id)
#  index_campaigns_on_user_id                 (user_id)
#  index_campaigns_on_user_id_and_lower_name  (user_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (main_character_id => player_characters.id) ON DELETE => nullify
#  fk_rails_...  (start_scene_id => scenes.id) ON DELETE => nullify
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
require "rails_helper"

RSpec.describe Campaign, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:user) }
    it { is_expected.to have_many(:llm_calls).dependent(:destroy) }
    it { is_expected.to have_many(:player_characters).dependent(:destroy) }
    it "optionally belongs to a main_character" do
      expect(described_class.reflect_on_association(:main_character).options[:optional]).to eq(true)
      expect(described_class.reflect_on_association(:main_character).options[:class_name]).to eq("PlayerCharacter")
    end
  end

  describe "validations" do
    subject { build(:campaign) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(100) }

    it "validates uniqueness of name scoped to user" do
      user = create(:user)
      create(:campaign, user: user, name: "Strahd")
      duplicate = build(:campaign, user: user, name: "Strahd")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:name]).to include("has already been taken")
    end

    it "allows two users to have campaigns with the same name" do
      user_a = create(:user)
      user_b = create(:user)
      create(:campaign, user: user_a, name: "Strahd")
      expect(build(:campaign, user: user_b, name: "Strahd")).to be_valid
    end

    it "treats name uniqueness as case-insensitive within a user" do
      user = create(:user)
      create(:campaign, user: user, name: "Strahd")
      duplicate = build(:campaign, user: user, name: "strahd")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:name]).to include("has already been taken")
    end
  end

  describe "chaos_factor" do
    let(:user) { create(:user) }

    it "defaults to 5 on a new campaign" do
      campaign = Campaign.new(name: "C", user: user)
      expect(campaign.chaos_factor).to eq(5)
    end

    it "is valid for values 1..9" do
      (1..9).each do |value|
        campaign = build(:campaign, chaos_factor: value)
        expect(campaign).to be_valid, "expected chaos_factor=#{value} to be valid"
      end
    end

    it "is invalid below 1" do
      campaign = build(:campaign, chaos_factor: 0)
      expect(campaign).not_to be_valid
      expect(campaign.errors[:chaos_factor]).to be_present
    end

    it "is invalid above 9" do
      campaign = build(:campaign, chaos_factor: 10)
      expect(campaign).not_to be_valid
      expect(campaign.errors[:chaos_factor]).to be_present
    end

    it "is invalid when nil" do
      campaign = build(:campaign, chaos_factor: nil)
      expect(campaign).not_to be_valid
    end
  end

  describe "factory" do
    it "creates a persistable campaign" do
      campaign = build(:campaign)
      expect(campaign).to be_valid
      expect { campaign.save! }.not_to raise_error
    end
  end

  describe "#scene_audits" do
    it "reaches audits across scenes" do
      campaign = create(:campaign)
      scene_a  = create(:scene, campaign: campaign)
      scene_b  = create(:scene, campaign: campaign)
      audit_a  = create(:scene_audit, scene: scene_a)
      audit_b  = create(:scene_audit, scene: scene_b)

      expect(campaign.scene_audits).to contain_exactly(audit_a, audit_b)
    end

    it "is empty for a fresh campaign with no closed scenes" do
      campaign = create(:campaign)
      expect(campaign.scene_audits).to be_empty
    end
  end

  describe "start_scene association" do
    let(:campaign) { create(:campaign) }
    let(:scene)    { create(:scene, campaign:) }

    it "is optional" do
      expect(campaign).to be_valid
      expect(campaign.start_scene).to be_nil
    end

    it "accepts a scene belonging to this campaign" do
      campaign.update!(start_scene: scene)
      expect(campaign.reload.start_scene).to eq(scene)
    end

    it "rejects a scene from a different campaign" do
      other_scene = create(:scene, campaign: create(:campaign))
      campaign.start_scene = other_scene
      expect(campaign).not_to be_valid
      expect(campaign.errors[:start_scene]).to include("must belong to this campaign")
    end

    it "nullifies on scene destroy" do
      campaign.update!(start_scene: scene)
      scene.destroy
      expect(campaign.reload.start_scene_id).to be_nil
    end
  end
end

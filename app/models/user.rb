class User < ApplicationRecord
  NICKNAME_MAX = 24
  GENDER_MAX = 40
  COUNTRY_MAX = 56
  NICKNAME_FORMAT = /\A[\p{L}\p{N}]+(?:[ '\-_.][\p{L}\p{N}]+)*\z/

  has_one :youtube_connection, inverse_of: :user

  normalizes :nickname, :gender, :country, with: ->(value) { value.to_s.strip.presence }

  validates :nickname, uniqueness: { case_sensitive: false }, allow_nil: true
  validates :nickname, length: { maximum: NICKNAME_MAX }, format: { with: NICKNAME_FORMAT, message: "can use letters, numbers, spaces, and . _ - '" }, allow_nil: true
  validates :gender, length: { maximum: GENDER_MAX }, allow_nil: true
  validates :country, length: { maximum: COUNTRY_MAX }, allow_nil: true
  validate :provider_identity

  def sign_in_provider
    google_id.present? ? "Google" : "Discord"
  end

  def onboarding_complete?
    nickname.present? && onboarding_completed_at.present?
  end

  def complete_youtube_onboarding!
    update!(onboarding_completed_at: Time.current) if nickname.present? && onboarding_completed_at.blank?
  end

  private

  def provider_identity
    errors.add(:base, "needs a Discord or Google ID") if discord_id.blank? && google_id.blank?
  end
end

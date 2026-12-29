class User < ApplicationRecord
  NICKNAME_MAX = 24
  COUNTRY_MAX = 56
  NICKNAME_FORMAT = /\A[\p{L}\p{N}]+(?:[ '\-_.][\p{L}\p{N}]+)*\z/
  GENDERS = [ "Male", "Female", "Other" ].freeze
  GENDER_NOT_SPECIFIED = "Not specified"
  GENDER_CHOICES = (GENDERS + [ GENDER_NOT_SPECIFIED ]).freeze
  ONBOARDING_STEPS = %w[welcome nickname gender country youtube].freeze

  has_one :youtube_connection, inverse_of: :user

  normalizes :nickname, :gender, :country, with: ->(value) { value.to_s.strip.presence }
  before_validation :clear_unspecified_gender

  validates :nickname, uniqueness: { case_sensitive: false }, allow_nil: true
  validates :nickname, length: { maximum: NICKNAME_MAX }, format: { with: NICKNAME_FORMAT, message: "can use letters, numbers, spaces, and . _ - '" }, allow_nil: true
  validates :gender, inclusion: { in: GENDERS, message: "must be Male, Female, or Other" }, allow_nil: true
  validates :country, length: { maximum: COUNTRY_MAX }, allow_nil: true
  validate :country_must_be_listed
  validates :onboarding_step, inclusion: { in: ONBOARDING_STEPS }, allow_nil: true
  validate :provider_identity

  def sign_in_provider
    google_id.present? ? "Google" : "Discord"
  end

  def onboarding_complete?
    nickname.present? && onboarding_completed_at.present?
  end

  def current_onboarding_step
    return if onboarding_complete?

    if nickname.blank?
      onboarding_step == "nickname" ? "nickname" : "welcome"
    elsif ONBOARDING_STEPS.include?(onboarding_step)
      onboarding_step
    else
      "youtube"
    end
  end

  def complete_youtube_onboarding!
    update!(onboarding_completed_at: Time.current) if nickname.present? && onboarding_completed_at.blank?
  end

  def gender_choice
    gender.presence || GENDER_NOT_SPECIFIED
  end

  def country_flag_asset
    Country.flag_asset(country)
  end

  private

  def country_must_be_listed
    return if country.blank?
    return if Country.names.include?(country)
    return if persisted? && country == country_in_database

    errors.add(:country, "must be a listed country")
  end

  def clear_unspecified_gender
    self.gender = nil if gender == GENDER_NOT_SPECIFIED
  end

  def provider_identity
    errors.add(:base, "needs a Discord or Google ID") if discord_id.blank? && google_id.blank?
  end
end

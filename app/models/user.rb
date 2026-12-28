class User < ApplicationRecord
  has_one :youtube_connection, inverse_of: :user

  validate :provider_identity

  def sign_in_provider
    google_id.present? ? "Google" : "Discord"
  end

  private

  def provider_identity
    errors.add(:base, "needs a Discord or Google ID") if discord_id.blank? && google_id.blank?
  end
end

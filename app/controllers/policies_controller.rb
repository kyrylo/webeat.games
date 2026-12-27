class PoliciesController < ApplicationController
  before_action :require_contact

  def privacy
  end

  def terms
  end

  def self.privacy_contact
    email = ENV["YOUTUBE_PRIVACY_CONTACT"]
    email if email&.match?(URI::MailTo::EMAIL_REGEXP)
  end

  private

  def require_contact
    @privacy_contact = self.class.privacy_contact
    head :not_found unless @privacy_contact
  end
end

class PoliciesController < ApplicationController
  DISCORD_COMMUNITY = "https://discord.gg/ZjxGbSxHS"

  def privacy
    @privacy_contact = self.class.privacy_contact
    @discord_community = DISCORD_COMMUNITY
  end

  def terms
  end

  def self.privacy_contact
    email = ENV["YOUTUBE_PRIVACY_CONTACT"]
    email if email&.match?(URI::MailTo::EMAIL_REGEXP)
  end
end

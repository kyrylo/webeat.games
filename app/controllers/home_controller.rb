class HomeController < ApplicationController
  def show
    @signed_in = current_user.present?
    @sign_in_link = @signed_in || DiscordOauth.configured.present? || GoogleSignInConfig.configured?
    no_store if @signed_in
  end
end

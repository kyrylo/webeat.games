class HomeController < ApplicationController
  def show
    @signed_in = current_user.present?
    @discord_sign_in = !@signed_in && DiscordOauth.configured.present?
    @show_account = @signed_in || @discord_sign_in || flash[:alert].present?
    @show_policies = PoliciesController.privacy_contact.present?
    @youtube_connection = current_user.youtube_connection if @signed_in
    @youtube_enabled = @signed_in && @show_policies && YoutubeOauth.configured.present?
    no_store if @show_account
  end
end

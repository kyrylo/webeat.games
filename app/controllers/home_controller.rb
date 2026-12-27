class HomeController < ApplicationController
  def show
    @signed_in = session[:user_id].present? && User.exists?(session[:user_id])
    @discord_sign_in = !@signed_in && DiscordOauth.configured.present?
    @show_account = @signed_in || @discord_sign_in || flash[:alert].present?
    no_store if @show_account
  end
end

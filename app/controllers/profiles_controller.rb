class ProfilesController < ApplicationController
  before_action :require_account

  def show
    @youtube_connection = current_user.youtube_connection
    @youtube_enabled = YoutubeOauth.configured.present?
    no_store
    response.headers["Referrer-Policy"] = "same-origin"
  end

  private

  def require_account
    redirect_to new_session_path, status: :see_other unless current_user
  end
end

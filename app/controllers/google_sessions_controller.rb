class GoogleSessionsController < ApplicationController
  before_action :protect_auth_response
  before_action :require_google_sign_in
  before_action :verify_google_sign_in_key, only: :create
  before_action :set_google_identity, only: :create

  def create
    if flash["google_sign_in"]["error"]
      return redirect_to new_session_path, alert: "Google sign-in didn’t complete. Please try again.", status: :see_other
    end

    google_id = @google_identity.user_id
    return google_sign_in_failed unless google_id.is_a?(String) && google_id.present?

    user = User.find_or_create_by!(google_id: google_id)
    reset_session
    session[:user_id] = user.id
    redirect_to after_sign_in_path, status: :see_other
  end

  private

  def verify_google_sign_in_key
    return if flash.key?("google_sign_in") && flash["google_sign_in"].key?("id_token")

    google_sign_in_failed
  end

  def set_google_identity
    @google_identity = GoogleSignIn::Identity.new(flash["google_sign_in"]["id_token"])
  rescue GoogleSignIn::Identity::ValidationError, ArgumentError
    google_sign_in_failed
  end

  def require_google_sign_in
    return if GoogleSignInConfig.configured?

    if GoogleSignInConfig.offered?
      redirect_to new_session_path, alert: GoogleSignInConfig::MISSING_CREDENTIALS, status: :see_other
    else
      google_sign_in_failed
    end
  end

  def protect_auth_response
    no_store
    response.headers["Referrer-Policy"] = "no-referrer"
  end

  def google_sign_in_failed
    redirect_to new_session_path, alert: "Google sign-in didn’t complete. Please try again.", status: :see_other
  end
end

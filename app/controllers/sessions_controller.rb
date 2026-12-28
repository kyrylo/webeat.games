class SessionsController < ApplicationController
  before_action :protect_auth_response
  before_action :require_discord, only: %i[start callback]

  def new
    return redirect_to after_sign_in_path, status: :see_other if current_user

    @discord_sign_in = DiscordOauth.offered?
    @google_sign_in = GoogleSignInConfig.offered?
    @google_sign_in_configured = GoogleSignInConfig.configured?
    response.headers["Referrer-Policy"] = "same-origin"
  end

  def start
    state = SecureRandom.urlsafe_base64(32)
    verifier = SecureRandom.urlsafe_base64(32)
    session[:discord_oauth] = { "state" => state, "verifier" => verifier, "issued_at" => Time.current.to_i }

    redirect_to @discord.authorization_url(state: state, verifier: verifier),
      allow_other_host: true, status: :see_other
  end

  def callback
    pending = session.delete(:discord_oauth)
    code = params[:code]
    unless valid_state?(pending) && params[:iss] == DiscordOauth.issuer &&
        !params.key?(:error) && code.is_a?(String) && code.present?
      return sign_in_failed
    end

    discord_id = @discord.user_id(code: code, verifier: pending.fetch("verifier"))
    return sign_in_failed unless discord_id

    user = User.find_or_create_by!(discord_id: discord_id)
    reset_session
    session[:user_id] = user.id
    redirect_to after_sign_in_path, status: :see_other
  end

  def destroy
    reset_session
    redirect_to new_session_path, status: :see_other
  end

  private

  def protect_auth_response
    no_store
    response.headers["Referrer-Policy"] = "no-referrer"
  end

  def require_discord
    @discord = DiscordOauth.configured
    return if @discord

    if DiscordOauth.offered?
      redirect_to new_session_path, alert: DiscordOauth::MISSING_CREDENTIALS, status: :see_other
    else
      head :not_found
    end
  end

  def valid_state?(pending)
    state = params[:state]
    pending && pending.fetch("issued_at") >= 10.minutes.ago.to_i && state.is_a?(String) &&
      ActiveSupport::SecurityUtils.secure_compare(state, pending.fetch("state"))
  end

  def sign_in_failed
    redirect_to new_session_path, alert: "Discord sign-in didn’t complete. Please try again.", status: :see_other
  end
end

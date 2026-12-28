class YoutubeConnectionsController < ApplicationController
  before_action :protect_account_response
  before_action :require_account
  before_action :require_nickname
  before_action :require_youtube, only: %i[start callback review confirm]

  rescue_from ActiveRecord::StaleObjectError, ActiveRecord::RecordNotUnique, with: :connection_changed

  def start
    return connection_failed("Please agree to the privacy policy and terms to connect YouTube.") unless params[:youtube_consent] == "1"

    connection = current_user.youtube_connection || current_user.build_youtube_connection
    return connection_changed unless connection.new_record? || connection.authorizing?

    state = SecureRandom.urlsafe_base64(32)
    verifier = SecureRandom.urlsafe_base64(32)
    connection.update!(status: :authorizing, browser_session_id: browser_session_id,
      expires_at: YoutubeConnection::FLOW_LIFETIME.from_now, oauth_state: state, pkce_verifier: verifier)
    redirect_to @oauth.authorization_url(state: state, verifier: verifier),
      allow_other_host: true, status: :see_other
  end

  def callback
    connection = current_user.youtube_connection
    return connection_failed unless connection&.authorizing? && connection.in_browser?(browser_session_id) &&
      params[:state].is_a?(String) && ActiveSupport::SecurityUtils.secure_compare(params[:state], connection.oauth_state)

    verifier = connection.pkce_verifier
    connection.update!(status: :exchanging, oauth_state: nil, pkce_verifier: nil, expires_at: YoutubeConnection::FLOW_LIFETIME.from_now)
    code = params[:code]
    if params.key?(:error) || (params.key?(:iss) && params[:iss] != YoutubeOauth.issuer) || !code.is_a?(String) || code.blank?
      return discard(connection)
    end

    token = @oauth.exchange(code: code, verifier: verifier)
    unless token.refresh_token.is_a?(String) && token.refresh_token.present?
      YoutubeOauth.revoke(token.token) if token.token.is_a?(String) && token.token.present?
      return discard(connection)
    end

    connection.store_refresh_token!(token.refresh_token)
    return discard(connection) unless @oauth.usable_scope?(token)

    channel = @oauth.channel(token, preview: true)
    unless channel
      return discard(connection, "Google didn’t return exactly one YouTube channel. Choose the intended channel in Google and try again.")
    end

    connection.update!(status: :reviewing, channel_id: channel.fetch(:id), channel_title: channel.fetch(:title),
      checked_at: Time.current, expires_at: YoutubeConnection::FLOW_LIFETIME.from_now)
    redirect_to review_youtube_path, status: :see_other
  rescue YoutubeOauth::Unavailable, YoutubeOauth::InvalidGrant
    discard(connection)
  end

  def review
    @connection = reviewable_connection
    connection_changed unless @connection
  end

  def confirm
    connection = reviewable_connection
    return connection_changed unless connection && matching_form?(connection)

    connection.confirm!
    current_user.complete_youtube_onboarding!
    redirect_to profile_path, status: :see_other
  end

  def destroy
    connection = current_user.youtube_connection
    return connection_changed unless connection && matching_form?(connection)
    return connection_changed if connection.exchanging? && connection.expires_at.future?

    if connection.disconnect!
      redirect_to profile_path, notice: "YouTube disconnected. Nothing was deleted from YouTube.", status: :see_other
    else
      connection_failed("We removed the link here. Google hasn’t confirmed revocation yet; we’ll retry.")
    end
  end

  private

  def browser_session_id
    session.id.public_id
  end

  def require_account
    return if current_user

    redirect_to new_session_path, alert: "Sign in to connect YouTube.", status: :see_other
  end

  def require_nickname
    return if current_user.nickname.present?

    redirect_to onboarding_path, status: :see_other
  end

  def require_youtube
    @oauth = YoutubeOauth.configured
    head :not_found unless @oauth
  end

  def protect_account_response
    no_store
    # Keep OAuth callback query strings out of the next request, but allow same-origin
    # form posts from the review page. A no-referrer policy makes browsers send
    # Origin: null, which Rails CSRF origin checks reject.
    response.headers["Referrer-Policy"] = action_name == "callback" ? "no-referrer" : "same-origin"
  end

  def reviewable_connection
    connection = current_user.youtube_connection
    connection if connection&.reviewing? && connection.in_browser?(browser_session_id)
  end

  def matching_form?(connection)
    params[:connection_id] == connection.id.to_s
  end

  def after_youtube_path
    current_user.onboarding_complete? ? profile_path : onboarding_path
  end

  def discard(connection, message = nil)
    connection.disconnect!
    connection_failed(message)
  end

  def connection_changed
    connection_failed("That YouTube connection attempt has changed or expired. Check your account and try again.")
  end

  def connection_failed(message = nil)
    redirect_to after_youtube_path, alert: message || "YouTube connection didn’t complete. Please try again.", status: :see_other
  end
end

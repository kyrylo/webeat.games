class YoutubeConnection < ApplicationRecord
  FLOW_LIFETIME = 10.minutes
  RECHECK_INTERVAL = 1.day
  # Leave a margin for the hourly maintenance schedule and transient failures.
  DATA_LIFETIME = 29.days

  belongs_to :user
  enum :status, %w[authorizing exchanging reviewing linked revoking].index_with(&:itself)

  def in_browser?(session_id)
    browser_session_id == session_id && expires_at&.future?
  end

  def visible_link?
    linked? && checked_at > DATA_LIFETIME.ago
  end

  def confirm!
    update!(status: :linked, browser_session_id: nil, expires_at: nil)
  end

  def refresh_token
    self.class.token_encryptor.decrypt_and_verify(encrypted_refresh_token, purpose: token_purpose) if encrypted_refresh_token
  end

  def store_refresh_token!(value)
    encrypted = self.class.token_encryptor.encrypt_and_sign(value, purpose: token_purpose)
    update!(encrypted_refresh_token: encrypted)
  end

  def self.token_encryptor
    cipher = "aes-256-gcm"
    key = Rails.application.key_generator.generate_key("youtube refresh tokens v1", ActiveSupport::MessageEncryptor.key_len(cipher))
    ActiveSupport::MessageEncryptor.new(key, cipher: cipher, serializer: :json)
  end

  # Keep the credential only if Google could not yet revoke it. Hide and delete the channel immediately.
  def disconnect!
    unless revoking?
      update!(status: :revoking, channel_id: nil, channel_title: nil, checked_at: nil,
        expires_at: nil, browser_session_id: nil, oauth_state: nil, pkce_verifier: nil)
    end
    revoke!
  end

  def revoke!
    if encrypted_refresh_token
      # Serialize revocation across the web process and the maintenance command.
      # A crashed process leaves only a short lease before the task can retry.
      return false if revocation_started_at && revocation_started_at > 1.minute.ago

      update!(revocation_started_at: Time.current)
      token = refresh_token
      unless token && YoutubeOauth.revoke(token)
        update!(revocation_started_at: nil)
        return false
      end
    end

    destroy!
    true
  rescue ActiveRecord::StaleObjectError
    # Another request or the maintenance task updated or cleared this connection.
    false
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    # Keep only the encrypted credential so an operator can restore the correct key and retry.
    false
  end

  def maintain!(oauth)
    return revoke! if revoking?
    return (expires_at.future? || disconnect!) unless linked?
    return disconnect! unless visible_link?
    return true if checked_at > RECHECK_INTERVAL.ago
    return false unless oauth

    stored_token = refresh_token
    token = oauth.refresh(stored_token)
    if token.refresh_token.is_a?(String) && token.refresh_token.present? && token.refresh_token != stored_token
      store_refresh_token!(token.refresh_token)
    end
    return disconnect! unless oauth.usable_scope?(token, refreshing: true)
    channel = oauth.channel(token, preview: true)
    return disconnect! unless channel&.fetch(:id) == channel_id

    update!(checked_at: Time.current, channel_title: channel.fetch(:title))
  rescue YoutubeOauth::InvalidGrant
    disconnect!
  rescue YoutubeOauth::Unavailable, ActiveSupport::MessageEncryptor::InvalidMessage
    false
  rescue ActiveRecord::StaleObjectError
    true
  end

  private

  def token_purpose
    "youtube-refresh-token:#{user_id}"
  end
end

class YoutubeOauth
  ISSUER = "https://accounts.google.com"
  TOKEN_SITE = "https://oauth2.googleapis.com"
  CHANNELS_URL = "https://youtube.googleapis.com/youtube/v3/channels"
  PERMISSIONS_URL = "https://security.google.com/settings/security/permissions"
  CALLBACK_PATH = "/auth/youtube/callback"
  SCOPE = "https://www.googleapis.com/auth/youtube.readonly"
  CHANNEL_ID = /\AUC[A-Za-z0-9_-]{22}\z/

  class Unavailable < StandardError; end
  class InvalidGrant < StandardError; end

  def self.configured
    client_id, secret, callback = ENV.values_at("YOUTUBE_CLIENT_ID", "YOUTUBE_CLIENT_SECRET", "YOUTUBE_REDIRECT_URI")
    return unless client_id&.match?(/\A[A-Za-z0-9_-]+\.apps\.googleusercontent\.com\z/) && secret.present? && callback.present?

    uri = URI.parse(callback)
    return unless uri.is_a?(URI::HTTP) && uri.path == CALLBACK_PATH && !uri.userinfo && !uri.query && !uri.fragment
    allowed = if Rails.env.production?
      uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.host.present? && uri.host == ENV["APP_HOST"]
    else
      %w[localhost 127.0.0.1 [::1]].include?(uri.host) || (uri.is_a?(URI::HTTPS) && uri.host.present?)
    end
    return unless allowed

    new(client_id, secret, callback)
  rescue URI::Error
    nil
  end

  def self.local_stub_origin
    origin = ENV["LOCAL_OAUTH_STUB_ORIGIN"]
    origin if Rails.env.development? && origin&.match?(%r{\Ahttp://127\.0\.0\.1:\d+\z})
  end
  private_class_method :local_stub_origin

  def self.issuer
    local_stub_origin || ISSUER
  end

  def self.token_site
    local_stub_origin || TOKEN_SITE
  end

  def self.channels_url
    origin = local_stub_origin
    origin ? "#{origin}/youtube/v3/channels" : CHANNELS_URL
  end

  def self.connection(client_id = nil, secret = nil)
    OAuth2::Client.new(client_id, secret,
      site: token_site,
      authorize_url: "#{issuer}/o/oauth2/v2/auth",
      token_url: "/token",
      auth_scheme: :request_body,
      max_redirects: 0,
      connection_opts: { request: { open_timeout: 3, timeout: 5 } },
      logger: Logger.new(nil))
  end

  def self.revoke(token)
    response = connection.request(:post, "/revoke",
      headers: { "Content-Type" => "application/x-www-form-urlencoded" },
      body: URI.encode_www_form(token: token))
    response.status == 200
  rescue OAuth2::Error => error
    # Google can report an already revoked or expired token as invalid.
    error.response.is_a?(OAuth2::Response) && error.response.status == 400 && error.code == "invalid_token"
  rescue Faraday::Error, JSON::ParserError, ArgumentError, TypeError
    false
  end

  def initialize(client_id, secret, callback)
    @client = self.class.connection(client_id, secret)
    @callback = callback
  end

  def authorization_url(state:, verifier:)
    @client.auth_code.authorize_url(
      redirect_uri: @callback, scope: SCOPE, state: state,
      access_type: "offline", prompt: "consent select_account", include_granted_scopes: "false",
      code_challenge_method: "S256",
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false))
  end

  def exchange(code:, verifier:)
    token = provider_request do
      @client.auth_code.get_token(code, redirect_uri: @callback, code_verifier: verifier)
    end
    raise Unavailable unless token.response.status == 200

    token
  end

  def refresh(refresh_token)
    token = provider_request do
      OAuth2::AccessToken.new(@client, nil, refresh_token: refresh_token).refresh
    end
    raise Unavailable unless token.response.status == 200

    token
  end

  def usable_scope?(token, refreshing: false)
    parsed = token.response.parsed
    parsed.is_a?(Hash) && (parsed["scope"] == SCOPE || (refreshing && !parsed.key?("scope"))) &&
      parsed["access_token"].is_a?(String) && token.token.present?
  end

  def channel(token, preview: false)
    response = provider_request do
      token.get(self.class.channels_url, params: {
        mine: "true",
        part: preview ? "snippet" : "id",
        fields: preview ? "nextPageToken,items(id,snippet(title))" : "nextPageToken,items(id)"
      })
    end
    raise Unavailable unless response.status == 200 && response.parsed.is_a?(Hash)

    body = response.parsed
    items = body["items"]
    return unless body["nextPageToken"].blank? && items.is_a?(Array) && items.size == 1 && items.first.is_a?(Hash)

    item = items.first
    id = item["id"]
    return unless id.is_a?(String) && CHANNEL_ID.match?(id)
    return { id: id } unless preview

    title = item["snippet"]["title"] if item["snippet"].is_a?(Hash)
    { id: id, title: title } if title.is_a?(String) && title.present?
  end

  private

  def provider_request
    yield
  rescue OAuth2::Error => error
    if error.response.is_a?(OAuth2::Response) && error.response.status == 400 && error.code == "invalid_grant"
      raise InvalidGrant, cause: nil
    end
    raise Unavailable, cause: nil
  rescue Faraday::Error, JSON::ParserError, ArgumentError, TypeError, NoMethodError
    raise Unavailable, cause: nil
  end
end

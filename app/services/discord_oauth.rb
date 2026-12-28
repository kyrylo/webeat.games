class DiscordOauth
  ISSUER = "https://discord.com"
  CALLBACK_PATH = "/auth/discord/callback"
  SNOWFLAKE = /\A[1-9][0-9]{0,19}\z/

  MISSING_CREDENTIALS = "Discord sign-in isn’t configured. Set DISCORD_CLIENT_ID, DISCORD_CLIENT_SECRET, and DISCORD_REDIRECT_URI, then restart the app."

  def self.configured
    client_id = ENV["DISCORD_CLIENT_ID"]
    client_secret = ENV["DISCORD_CLIENT_SECRET"]
    redirect_uri = ENV["DISCORD_REDIRECT_URI"]
    return unless SNOWFLAKE.match?(client_id) && client_secret.present? && redirect_uri.present?
    return unless allowed_redirect?(URI.parse(redirect_uri))

    new(client_id, client_secret, redirect_uri)
  rescue URI::Error
    nil
  end

  def self.offered?
    configured.present? || Rails.env.development?
  end

  def self.allowed_redirect?(uri)
    return false unless uri.is_a?(URI::HTTP) && uri.host.present? && uri.path == CALLBACK_PATH
    return false if uri.userinfo || uri.query || uri.fragment

    if Rails.env.production?
      uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.host == ENV["APP_HOST"]
    else
      uri.is_a?(URI::HTTPS) || %w[localhost 127.0.0.1 [::1]].include?(uri.host)
    end
  end
  private_class_method :allowed_redirect?

  def self.issuer
    local_stub_origin || ISSUER
  end

  def self.local_stub_origin
    origin = ENV["LOCAL_OAUTH_STUB_ORIGIN"]
    origin if Rails.env.development? && origin&.match?(%r{\Ahttp://127\.0\.0\.1:\d+\z})
  end
  private_class_method :local_stub_origin

  def initialize(client_id, client_secret, redirect_uri)
    @redirect_uri = redirect_uri
    @client = OAuth2::Client.new(client_id, client_secret,
      site: self.class.issuer,
      authorize_url: "/oauth2/authorize",
      token_url: "/api/oauth2/token",
      auth_scheme: :basic_auth,
      max_redirects: 0,
      connection_opts: { request: { open_timeout: 3, timeout: 5 } },
      logger: Logger.new(nil))
  end

  def authorization_url(state:, verifier:)
    @client.auth_code.authorize_url(
      redirect_uri: @redirect_uri,
      scope: "identify",
      state: state,
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false),
      code_challenge_method: "S256")
  end

  def user_id(code:, verifier:)
    token = @client.auth_code.get_token(code, redirect_uri: @redirect_uri, code_verifier: verifier)
    return unless token.response.status == 200 && token.response.parsed["access_token"].is_a?(String) && token.token.present?

    response = token.get("/api/v10/users/@me")
    return unless response.status == 200

    profile = response.parsed
    id = profile["id"] if profile.is_a?(Hash)
    id if id.is_a?(String) && SNOWFLAKE.match?(id)
  rescue OAuth2::Error, Faraday::Error, JSON::ParserError, ArgumentError, TypeError
    # Provider exceptions can contain codes, tokens or response bodies.
    nil
  end
end

require "test_helper"
require "webmock/minitest"

class YoutubeConnectionTest < ActionDispatch::IntegrationTest
  SETTINGS = {
    "DISCORD_CLIENT_ID" => "123456789012345678",
    "DISCORD_CLIENT_SECRET" => "fake-discord-secret",
    "DISCORD_REDIRECT_URI" => "http://localhost:3000/auth/discord/callback",
    "YOUTUBE_CLIENT_ID" => "fake-web-client.apps.googleusercontent.com",
    "YOUTUBE_CLIENT_SECRET" => "fake-google-secret",
    "YOUTUBE_REDIRECT_URI" => "http://localhost:3000/auth/youtube/callback"
  }.freeze
  TOKEN_URL = "https://oauth2.googleapis.com/token"
  CHANNELS_URL = "https://youtube.googleapis.com/youtube/v3/channels"
  REVOKE_URL = "https://oauth2.googleapis.com/revoke"
  CHANNEL_A = "UC#{"A" * 22}"
  CHANNEL_B = "UC#{"B" * 22}"
  ACCESS = "fake-access-token"
  REFRESH = "fake-refresh-token"

  setup do
    @previous_settings = ENV.to_h.slice(*SETTINGS.keys, "YOUTUBE_PRIVACY_CONTACT")
    ENV.update(SETTINGS)
    ENV.delete("YOUTUBE_PRIVACY_CONTACT")
    @old_csrf = ApplicationController.allow_forgery_protection
    ApplicationController.allow_forgery_protection = true
    host! "localhost:3000"
  end

  teardown do
    ENV.update(SETTINGS.keys.index_with { |key| @previous_settings[key] })
    ENV.delete("YOUTUBE_PRIVACY_CONTACT")
    ApplicationController.allow_forgery_protection = @old_csrf
  end

  test "Discord signs in; Google links the exact channel only after a CSRF-protected confirmation" do
    get root_path
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "button", text: "Continue with Discord", count: 0
    assert_select "form[action='#{connect_youtube_path}']", count: 0
    assert_select "footer.site-policies a[href='#{privacy_path}']"
    get new_session_path
    assert_select "button", "Continue with Discord"
    get privacy_path
    assert_response :success
    assert_select "a[href='https://discord.gg/ZjxGbSxHS']", "We Beat Games Discord community"
    assert_select "a[href^='mailto:']", count: 0
    assert_select "a[href='https://security.google.com/settings/security/permissions']"
    ENV["YOUTUBE_PRIVACY_CONTACT"] = "privacy@example.test"
    get privacy_path
    assert_select "a[href='mailto:privacy@example.test']"
    ENV.delete("YOUTUBE_PRIVACY_CONTACT")
    get terms_path
    assert_select "a[href='https://www.youtube.com/t/terms']"

    user = sign_in
    original_session = request.session.id.public_id
    auth = start_connection
    location = URI.parse(response.location)
    assert_equal [ "https", "accounts.google.com", "/o/oauth2/v2/auth" ], [ location.scheme, location.host, location.path ]
    assert_equal SETTINGS["YOUTUBE_CLIENT_ID"], auth["client_id"]
    assert_equal SETTINGS["YOUTUBE_REDIRECT_URI"], auth["redirect_uri"]
    assert_equal "code", auth["response_type"]
    assert_equal "https://www.googleapis.com/auth/youtube.readonly", auth["scope"]
    assert_equal "offline", auth["access_type"]
    assert_equal "false", auth["include_granted_scopes"]
    assert_includes auth["prompt"].split, "select_account"
    assert_equal "S256", auth["code_challenge_method"]
    refute_includes response.location, SETTINGS["YOUTUBE_CLIENT_SECRET"]
    refute_includes response.filtered_location, auth.fetch("state")
    assert_no_difference "User.count" do
      stub_exchange(auth)
      stub_channels([ channel(CHANNEL_A, "<My channel>") ])
      finish_connection(auth)
    end
    assert_redirected_to review_youtube_path
    assert_equal original_session, request.session.id.public_id
    assert_equal user.id, request.session[:user_id]
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_match(/\bno-store\b/, response.headers["Cache-Control"])
    refute_includes request.filtered_path, "google-code"
    refute_includes request.filtered_path, auth.fetch("state")
    refute_includes request.session.to_hash.to_s, REFRESH

    connection = user.reload.youtube_connection
    assert_predicate connection, :reviewing?
    refute_includes connection.attributes.to_s, REFRESH
    refute_includes connection.attributes.to_s, ACCESS
    follow_redirect!
    assert_equal "same-origin", response.headers["Referrer-Policy"]
    assert_select "a[href='https://www.youtube.com/channel/#{CHANNEL_A}']", "<My channel>"
    assert_select "code", CHANNEL_A
    assert_select "head meta[name='turbo-cache-control'][content='no-cache']"
    post confirm_youtube_path, params: { connection_id: connection.id }
    assert_response 422
    assert_predicate connection.reload, :reviewing?
    get review_youtube_path
    post confirm_youtube_path,
      params: { authenticity_token: form_csrf(confirm_youtube_path), connection_id: connection.id },
      headers: { "Origin" => "null" }
    assert_response 422
    assert_predicate connection.reload, :reviewing?
    get review_youtube_path
    submit_form(confirm_youtube_path, channel_id: CHANNEL_B)
    assert_redirected_to profile_path
    assert_predicate connection.reload, :linked?
    assert_equal CHANNEL_A, connection.channel_id
    assert_equal "<My channel>", connection.channel_title
    assert_in_delta Time.current.to_f, connection.checked_at.to_f, 5

    follow_redirect!
    assert_select ".youtube-account p", text: "YouTube channel linked", count: 1
    assert_select "[role=status]", count: 0
    assert_select ".youtube-account a[href='https://www.youtube.com/channel/#{CHANNEL_A}']", "<My channel>"
    assert_select ".youtube-channel-id", CHANNEL_A
    assert_select "form[action='#{sign_out_path}']"
    refute_match(/verified owner/i, response.body)
    delete disconnect_youtube_path, params: { connection_id: connection.id }
    assert_response 422
    assert_predicate connection.reload, :linked?
  end

  test "wrong channel can be cancelled and a different channel linked, disconnected and reconnected" do
    user = sign_in
    begin_review(CHANNEL_A)
    first = user.reload.youtube_connection
    revoke = stub_revoke
    submit_form(disconnect_youtube_path)
    assert_redirected_to profile_path
    assert_requested revoke, times: 1
    assert_nil user.reload.youtube_connection
    follow_redirect!
    assert_select "button", "Connect YouTube"

    begin_review(CHANNEL_B)
    submit_form(confirm_youtube_path)
    assert_equal CHANNEL_B, user.reload.youtube_connection.channel_id
    follow_redirect!
    submit_form(disconnect_youtube_path)
    assert_nil user.reload.youtube_connection
    assert_requested revoke, times: 2
    begin_review(CHANNEL_A)
    submit_form(confirm_youtube_path)
    assert_equal CHANNEL_A, user.reload.youtube_connection.channel_id
  end

  test "no Google config keeps Discord available and blocks new links" do
    user = sign_in
    SETTINGS.slice("YOUTUBE_CLIENT_SECRET", "YOUTUBE_REDIRECT_URI").each_key do |key|
      ENV[key] = key == "YOUTUBE_REDIRECT_URI" ? "https://other.example/not-the-callback" : nil
      get profile_path
      assert_select ".home-account p", "Signed in with Discord"
      assert_select "form[action='#{connect_youtube_path}']", count: 0
      post connect_youtube_path, params: { authenticity_token: meta_csrf, youtube_consent: "1" }
      assert_response :not_found
      ENV[key] = SETTINGS.fetch(key)
    end
    assert_nil user.reload.youtube_connection
  end

  test "anonymous, missing CSRF, and missing consent requests cannot initiate Google authorization" do
    get new_session_path
    post connect_youtube_path, params: { authenticity_token: meta_csrf, youtube_consent: "1" }
    assert_redirected_to new_session_path
    get youtube_callback_path, params: { code: "unsolicited", state: "unsolicited" }
    assert_redirected_to new_session_path
    get connect_youtube_path
    assert_response :not_found

    user = sign_in
    get profile_path
    token = form_csrf(connect_youtube_path)
    post connect_youtube_path, params: { youtube_consent: "1" }
    assert_response 422
    post connect_youtube_path, params: { authenticity_token: token }
    assert_redirected_to profile_path
    assert_nil user.reload.youtube_connection
  end

  test "state is one-use and bound to the initiating Discord account and browser session" do
    user = sign_in
    auth = start_connection
    other_browser = open_session
    other_browser.host! "localhost:3000"
    sign_in("101010101010", browser: other_browser)
    finish_connection(auth, browser: other_browser)
    assert_equal 303, other_browser.response.status
    sign_in(user.discord_id, browser: other_browser)
    finish_connection(auth, browser: other_browser)
    assert_equal 303, other_browser.response.status
    finish_connection(auth, state: "wrong")
    assert_redirected_to profile_path
    request_stub = stub_exchange(auth)
    stub_channels([ channel(CHANNEL_A) ])
    finish_connection(auth)
    assert_redirected_to review_youtube_path
    finish_connection(auth)
    assert_redirected_to profile_path
    assert_requested request_stub, times: 1

    other_browser.get review_youtube_path
    assert_equal 303, other_browser.response.status
    other_browser.get profile_path
    other_browser.post confirm_youtube_path, params: {
      authenticity_token: meta_csrf(other_browser), connection_id: user.reload.youtube_connection.id
    }
    assert_equal 303, other_browser.response.status
    assert_predicate user.reload.youtube_connection, :reviewing?
  end

  test "an expired authorization, provider denial and wrong issuer never contact Google" do
    user = sign_in
    auth = start_connection
    travel 11.minutes do
      finish_connection(auth)
      assert_redirected_to profile_path
      finish_connection(start_connection, error: "access_denied", error_description: "private provider detail")
      assert_redirected_to profile_path
      follow_redirect!
      assert_select "[role=alert]", "YouTube connection didn’t complete. Please try again."
      refute_includes response.body, "private provider detail"
      finish_connection(start_connection, iss: "https://other.example")
      assert_redirected_to profile_path
    end
    assert_nil user.reload.youtube_connection
  end

  test "signing out or starting over cannot confirm an old channel preview" do
    user = sign_in
    begin_review(CHANNEL_A)
    old_id = user.reload.youtube_connection.id
    get profile_path
    submit_form(sign_out_path)
    sign_in

    get review_youtube_path
    assert_redirected_to profile_path
    get profile_path
    assert_select ".youtube-account", text: /#{CHANNEL_A}/, count: 0
    stub_revoke
    submit_form(disconnect_youtube_path)
    begin_review(CHANNEL_B)
    submit_form(confirm_youtube_path, connection_id: old_id.to_s)
    assert_redirected_to profile_path
    assert_predicate user.reload.youtube_connection, :reviewing?
    assert_equal CHANNEL_B, user.youtube_connection.channel_id
  end

  test "a short-lived access token without a refresh token is revoked and not retained" do
    user = sign_in
    auth = start_connection
    stub_request(:post, TOKEN_URL).to_return_json(body: { access_token: ACCESS, scope: YoutubeOauth::SCOPE })
    revoke = stub_request(:post, REVOKE_URL).with(body: URI.encode_www_form(token: ACCESS)).to_return(status: 200)

    finish_connection(auth)
    assert_redirected_to profile_path
    assert_requested revoke
    assert_nil user.reload.youtube_connection
  end

  test "token errors, a missing grant, no channel and ambiguous results fail closed" do
    user = sign_in
    auth = start_connection
    stub_request(:post, TOKEN_URL).to_timeout
    finish_connection(auth)
    assert_redirected_to profile_path
    assert_nil user.reload.youtube_connection

    auth = start_connection
    stub_request(:post, TOKEN_URL).to_return_json(body: [])
    finish_connection(auth)
    assert_redirected_to profile_path
    assert_nil user.reload.youtube_connection

    revocation = stub_revoke
    auth = start_connection
    stub_exchange(auth, scope: "https://www.googleapis.com/auth/youtube")
    finish_connection(auth)
    assert_redirected_to profile_path
    assert_nil user.reload.youtube_connection

    [ [], [ channel(CHANNEL_A), channel(CHANNEL_B) ], [ channel("https://example.test/invalid-id") ] ].each do |items|
      auth = start_connection
      stub_exchange(auth)
      stub_channels(items)
      finish_connection(auth)
      assert_redirected_to profile_path
      assert_nil user.reload.youtube_connection
    end
    assert_requested revocation, times: 4
  end

  test "disconnect clears data on revocation failure and remains usable without Google configuration" do
    user = sign_in
    begin_review(CHANNEL_A)
    submit_form(confirm_youtube_path)
    ENV.delete("YOUTUBE_CLIENT_SECRET")
    follow_redirect!
    revoke = stub_revoke(status: 503)
    submit_form(disconnect_youtube_path)
    assert_requested revoke
    connection = user.reload.youtube_connection
    assert_predicate connection, :revoking?
    assert_nil connection.channel_id
    assert_nil connection.checked_at
    follow_redirect!
    assert_select "button", "Retry revocation"
    assert_select "a[href='https://security.google.com/settings/security/permissions']"
    refute_includes response.body, CHANNEL_A
    stub_revoke
    submit_form(disconnect_youtube_path)
    assert_nil user.reload.youtube_connection
  end

  private

  def sign_in(discord_id = "9876543210", browser: self)
    stub_request(:post, "https://discord.com/api/oauth2/token").to_return_json(body: { access_token: "fake-discord-token" })
    stub_request(:get, "https://discord.com/api/v10/users/@me").to_return_json(body: { id: discord_id })
    browser.get new_session_path
    if browser.response.redirect?
      browser.get profile_path
      if browser.response.redirect?
        browser.follow_redirect!
      end
      token = browser.css_select("form[action='#{sign_out_path}'] input[name=authenticity_token]").first&.[]("value") ||
        browser.css_select("meta[name=csrf-token]").first["content"]
      browser.post sign_out_path, params: { _method: "delete", authenticity_token: token }
      browser.follow_redirect!
      browser.get new_session_path
    end
    browser.post discord_sign_in_path, params: { authenticity_token: form_csrf(discord_sign_in_path, browser) }
    auth = URI.decode_www_form(URI.parse(browser.response.location).query).to_h
    browser.get discord_callback_path, params: { code: "discord-code", state: auth.fetch("state"), iss: "https://discord.com" }
    user = User.find_by!(discord_id: discord_id)
    complete_onboarding(nickname: "Player #{discord_id[-4, 4]}", browser: browser) unless user.onboarding_complete?
    user.reload
  end

  def form_csrf(path, browser = self)
    browser.css_select("form[action='#{path}'] input[name=authenticity_token]").sole["value"]
  end

  def meta_csrf(browser = self)
    browser.css_select("meta[name=csrf-token]").sole["content"]
  end

  def submit_form(path, **extra)
    fields = css_select("form[action='#{path}'] input[type=hidden]").to_h { |input| [ input["name"], input["value"] ] }
    post path, params: fields.merge(extra.stringify_keys)
  end

  def start_connection
    get profile_path
    post connect_youtube_path, params: { authenticity_token: form_csrf(connect_youtube_path), youtube_consent: "1" }
    assert_response :see_other
    URI.decode_www_form(URI.parse(response.location).query).to_h
  end

  def finish_connection(auth, browser: self, **extra)
    browser.get youtube_callback_path, params: { code: "google-code", state: auth.fetch("state") }.merge(extra)
  end

  def stub_exchange(auth, scope: YoutubeOauth::SCOPE)
    stub_request(:post, TOKEN_URL).with do |request|
      params = URI.decode_www_form(request.body).to_h
      verifier = params.delete("code_verifier")
      verifier && Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false) == auth.fetch("code_challenge") &&
        params == { "grant_type" => "authorization_code", "code" => "google-code",
                    "redirect_uri" => SETTINGS["YOUTUBE_REDIRECT_URI"], "client_id" => SETTINGS["YOUTUBE_CLIENT_ID"],
                    "client_secret" => SETTINGS["YOUTUBE_CLIENT_SECRET"] }
    end.to_return_json(body: { access_token: ACCESS, refresh_token: REFRESH, token_type: "Bearer", scope: scope })
  end

  def channel(id, title = "The channel")
    { id: id, snippet: { title: title } }
  end

  def stub_channels(items)
    stub_request(:get, CHANNELS_URL).with(
      query: { mine: "true", part: "snippet", fields: "nextPageToken,items(id,snippet(title))" },
      headers: { "Authorization" => "Bearer #{ACCESS}" }
    ).to_return_json(body: { items: items })
  end

  def stub_revoke(status: 200)
    stub_request(:post, REVOKE_URL).with(body: URI.encode_www_form(token: REFRESH)).to_return(status: status)
  end

  def begin_review(id)
    auth = start_connection
    stub_exchange(auth)
    stub_channels([ channel(id) ])
    finish_connection(auth)
    assert_redirected_to review_youtube_path
    follow_redirect!
  end
end

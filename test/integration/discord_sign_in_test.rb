require "test_helper"
require "webmock/minitest"

class DiscordSignInTest < ActionDispatch::IntegrationTest
  SETTINGS = {
    "DISCORD_CLIENT_ID" => "123456789012345678",
    "DISCORD_CLIENT_SECRET" => "test-client-secret",
    "DISCORD_REDIRECT_URI" => "http://localhost:3000/auth/discord/callback"
  }.freeze
  ISSUER = "https://discord.com"
  TOKEN_URL = "#{ISSUER}/api/oauth2/token"
  USER_URL = "#{ISSUER}/api/v10/users/@me"
  DISCORD_ID = "987654321012345678"
  PROVIDER_CODE = "test-provider-code"
  ACCESS_TOKEN = "test-access-token"
  REFRESH_TOKEN = "test-refresh-token"

  setup do
    @previous_settings = ENV.to_h.slice(*SETTINGS.keys)
    ENV.update(SETTINGS)
    @previous_forgery_protection = ApplicationController.allow_forgery_protection
    ApplicationController.allow_forgery_protection = true
    host! "localhost:3000"
  end

  teardown do
    ENV.update(SETTINGS.keys.index_with { |key| @previous_settings[key] })
    ApplicationController.allow_forgery_protection = @previous_forgery_protection
  end

  test "homepage links to a separate CSRF-protected sign-in page without changing the links or metadata" do
    get root_path

    assert_response :success
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "form[action='#{discord_sign_in_path}']", count: 0
    assert_select "nav a[aria-label=Discord][href='https://discord.gg/ZjxGbSxHS']"
    assert_select "nav a[aria-label=GitHub][href='https://github.com/kyrylo/webeat.games']"
    assert_select "head link[rel=canonical][href='https://webeat.games/']"
    assert_select "head meta[property='og:image']"

    get new_session_path
    assert_response :success
    assert_select "form[action='#{discord_sign_in_path}'][method=post][data-turbo=false]" do
      assert_select "button[type=submit]", "Continue with Discord"
      assert_select "input[name=authenticity_token]"
    end
    assert_select "head meta[name='turbo-cache-control'][content='no-cache']"
    assert_match(/\bno-store\b/, response.headers["Cache-Control"])
  end

  test "authorization requests only identify, with state and S256 PKCE and a fixed callback" do
    host! "preview.example"
    authorization = start_sign_in
    location = URI.parse(response.location)
    assert_equal [ "https", "discord.com", "/oauth2/authorize" ], [ location.scheme, location.host, location.path ]
    assert_equal SETTINGS["DISCORD_CLIENT_ID"], authorization["client_id"]
    assert_equal SETTINGS["DISCORD_REDIRECT_URI"], authorization["redirect_uri"]
    assert_equal "code", authorization["response_type"]
    assert_equal "identify", authorization["scope"]
    assert_equal "S256", authorization["code_challenge_method"]
    assert_match(/\A[A-Za-z0-9_-]{43}\z/, authorization["code_challenge"])
    assert_match(/\A[A-Za-z0-9_-]{43}\z/, authorization["state"])
    assert_nil authorization["client_secret"]

    next_authorization = start_sign_in
    assert_not_equal authorization["state"], next_authorization["state"]
    assert_not_equal authorization["code_challenge"], next_authorization["code_challenge"]
  end

  test "creates an account without email or guild data and reuses it by Discord ID after sign-out" do
    authorization = start_sign_in
    anonymous_session = request.session.id.public_id
    stub_discord(authorization, { id: DISCORD_ID, username: "CopiedName" })

    assert_difference "User.count", 1 do
      finish_sign_in(authorization)
      assert_redirected_to onboarding_path
    end
    user = User.find_by!(discord_id: DISCORD_ID)
    assert_nil user.nickname
    assert_nil user.gender
    assert_nil user.country
    assert_not_equal anonymous_session, request.session.id.public_id
    assert_equal user.id, request.session[:user_id]
    assert_nil request.session[:discord_oauth]
    refute_includes request.session.to_hash.to_s, ACCESS_TOKEN
    refute_includes request.session.to_hash.to_s, REFRESH_TOKEN
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    refute_includes request.filtered_path, PROVIDER_CODE
    refute_includes request.filtered_path, authorization.fetch("state")

    follow_redirect!
    assert_select "title", "Choose a nickname | We Beat Games"
    assert_select "h1", "Choose a nickname"
    assert_select "input[name='user[nickname]'][value='CopiedName']", count: 0
    complete_onboarding(nickname: "Fox Player")
    follow_redirect!
    assert_select "h1", "Account"
    assert_select ".home-account p", "Signed in with Discord"
    assert_select ".home-account p", "Nickname: Fox Player"
    assert_select "form[action='#{discord_sign_in_path}']", count: 0
    get root_path
    assert_select "header.site-header a[href='#{profile_path}']", "Account"
    assert_select "form", count: 0
    get profile_path
    signed_in_session = request.session.id.public_id
    post sign_out_path, params: { _method: "delete", authenticity_token: form_token(sign_out_path) }
    assert_redirected_to new_session_path
    assert_nil request.session[:user_id]
    assert_not_equal signed_in_session, request.session.id.public_id
    follow_redirect!
    assert_select ".home-account button", "Continue with Discord"

    authorization = start_sign_in
    stub_discord(authorization, { id: DISCORD_ID, username: "renamed", primary_guild: nil })
    assert_no_difference "User.count" do
      finish_sign_in(authorization)
      assert_redirected_to profile_path
    end
    assert_equal user.id, request.session[:user_id]
    assert_equal "Fox Player", user.reload.nickname
  end

  test "SQLite enforces unique Discord IDs" do
    User.create!(discord_id: DISCORD_ID)
    assert_raises ActiveRecord::RecordNotUnique do
      User.create!(discord_id: DISCORD_ID)
    end
  end

  test "sign-in and sign-out reject requests without Rails CSRF tokens" do
    get discord_sign_in_path
    assert_response :not_found
    get sign_out_path
    assert_response :not_found

    post discord_sign_in_path
    assert_response 422
    delete sign_out_path
    assert_response 422
  end

  test "callback with no pending authorization or with missing or mismatched state never contacts Discord" do
    assert_no_difference "User.count" do
      get discord_callback_path, params: { code: PROVIDER_CODE, state: "unsolicited", iss: ISSUER }
      assert_failed_sign_in

      authorization = start_sign_in
      finish_sign_in(authorization, state: nil)
      assert_failed_sign_in

      authorization = start_sign_in
      finish_sign_in(authorization, state: "wrong")
      assert_failed_sign_in

      finish_sign_in(authorization)
      assert_failed_sign_in
    end
  end

  test "valid state cannot be used from a different browser or after it expires" do
    authorization = start_sign_in
    stranger = open_session
    stranger.host! "localhost:3000"
    stranger.get discord_callback_path, params: { code: PROVIDER_CODE, state: authorization["state"], iss: ISSUER }
    assert_nil stranger.request.session[:user_id]

    travel 11.minutes do
      finish_sign_in(authorization)
      assert_failed_sign_in
    end
  end

  test "a successful callback consumes its state" do
    authorization = start_sign_in
    token_request = stub_discord(authorization, { id: DISCORD_ID })
    finish_sign_in(authorization)

    assert_no_difference "User.count" do
      finish_sign_in(authorization)
    end
    assert_requested token_request, times: 1
    assert_equal User.find_by!(discord_id: DISCORD_ID).id, request.session[:user_id]
  end

  test "denial and wrong issuer are safe local failures without token exchange" do
    authorization = start_sign_in
    finish_sign_in(authorization, code: nil, error: "access_denied", error_description: "sensitive provider detail")
    assert_failed_sign_in
    follow_redirect!
    assert_select "[role=alert]", "Discord sign-in didn’t complete. Please try again."
    refute_includes response.body, "sensitive provider detail"

    finish_sign_in(start_sign_in, iss: "https://wrong.example")
    assert_failed_sign_in
    finish_sign_in(start_sign_in, iss: nil)
    assert_failed_sign_in
  end

  test "provider timeout, failed token exchange and malformed identity do not sign in" do
    assert_no_difference "User.count" do
      authorization = start_sign_in
      stub_request(:post, TOKEN_URL).to_timeout
      finish_sign_in(authorization)
      assert_failed_sign_in

      authorization = start_sign_in
      stub_request(:post, TOKEN_URL).to_return(status: 401)
      finish_sign_in(authorization)
      assert_failed_sign_in

      authorization = start_sign_in
      stub_discord(authorization, { id: 123, username: "not-an-identity" })
      finish_sign_in(authorization)
      assert_failed_sign_in
    end
  end

  test "development shows Discord sign-in without credentials and explains a click" do
    SETTINGS.each_key { |key| ENV.delete(key) }

    with_rails_env("development") do
      get new_session_path
      assert_response :success
      assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
      assert_select "form[action='#{discord_sign_in_path}'] button", "Continue with Discord"

      post discord_sign_in_path, params: { authenticity_token: form_token(discord_sign_in_path) }
      assert_redirected_to new_session_path
      follow_redirect!
      assert_select "[role=alert]", DiscordOauth::MISSING_CREDENTIALS
      refute_includes response.body, "DISCORD_CLIENT_SECRET="
    end
  end

  test "missing credentials and invalid callback settings hide sign-in and reject direct requests" do
    ENV.delete("DISCORD_CLIENT_SECRET")
    assert_sign_in_disabled

    ENV.update(SETTINGS)
    [
      "http://other.example/auth/discord/callback",
      "http://localhost:3000/auth/discord/callback?extra=1",
      "http://user:pass@localhost:3000/auth/discord/callback",
      "http://localhost:3000/wrong/path",
      "not a URL"
    ].each do |redirect_uri|
      ENV["DISCORD_REDIRECT_URI"] = redirect_uri
      assert_sign_in_disabled
    end
  end

  private

  def form_token(path)
    css_select("form[action='#{path}'] input[name=authenticity_token]").sole["value"]
  end

  def start_sign_in
    get new_session_path
    post discord_sign_in_path, params: { authenticity_token: form_token(discord_sign_in_path) }
    assert_response :see_other
    URI.decode_www_form(URI.parse(response.location).query).to_h
  end

  def finish_sign_in(authorization, **overrides)
    params = { code: PROVIDER_CODE, state: authorization.fetch("state"), iss: ISSUER }.merge(overrides)
    get discord_callback_path, params: params.compact
  end

  def stub_discord(authorization, profile)
    token_request = stub_request(:post, TOKEN_URL).with(
      headers: {
        "Authorization" => "Basic #{Base64.strict_encode64(SETTINGS.values_at('DISCORD_CLIENT_ID', 'DISCORD_CLIENT_SECRET').join(':'))}",
        "Content-Type" => %r{\Aapplication/x-www-form-urlencoded}
      }
    ) do |request|
      form = URI.decode_www_form(request.body).to_h
      verifier = form.delete("code_verifier")
      verifier && Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false) == authorization["code_challenge"] &&
        form == { "grant_type" => "authorization_code", "code" => PROVIDER_CODE, "redirect_uri" => SETTINGS["DISCORD_REDIRECT_URI"] }
    end.to_return_json(body: { access_token: ACCESS_TOKEN, refresh_token: REFRESH_TOKEN, token_type: "Bearer", scope: "identify" })
    stub_request(:get, USER_URL).with(headers: { "Authorization" => "Bearer #{ACCESS_TOKEN}" }).to_return_json(body: profile)
    token_request
  end

  def assert_failed_sign_in
    assert_redirected_to new_session_path
    assert_nil request.session[:user_id]
  end

  def assert_sign_in_disabled
    get root_path
    assert_response :success
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "form", count: 0
    assert_select "nav a", count: 2
    get new_session_path
    assert_response :success
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "form[action='#{discord_sign_in_path}']", count: 0
    post discord_sign_in_path, params: { authenticity_token: css_select("meta[name=csrf-token]").sole["content"] }
    assert_response :not_found
    get discord_callback_path, params: { code: PROVIDER_CODE, state: "unused", iss: ISSUER }
    assert_response :not_found
  end
end

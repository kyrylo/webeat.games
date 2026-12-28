require "test_helper"
require "webmock/minitest"

class GoogleSignInTest < ActionDispatch::IntegrationTest
  SETTINGS = {
    "GOOGLE_SIGN_IN_CLIENT_ID" => "fake-sign-in.apps.googleusercontent.com",
    "GOOGLE_SIGN_IN_CLIENT_SECRET" => "fake-google-sign-in-secret",
    "DISCORD_CLIENT_ID" => "123456789012345678",
    "DISCORD_CLIENT_SECRET" => "test-client-secret",
    "DISCORD_REDIRECT_URI" => "http://localhost:3000/auth/discord/callback"
  }.freeze
  GOOGLE_ID = "google-user-123"
  ID_TOKEN = "fake-google-id-token"
  AUTH_CODE = "fake-google-auth-code"

  setup do
    @previous_settings = ENV.to_h.slice(*SETTINGS.keys)
    ENV.update(SETTINGS)
    GoogleSignInConfig.apply!
    @previous_forgery_protection = ApplicationController.allow_forgery_protection
    ApplicationController.allow_forgery_protection = true
    host! "localhost:3000"
  end

  teardown do
    ENV.update(SETTINGS.keys.index_with { |key| @previous_settings[key] })
    GoogleSignIn.client_id = ENV["GOOGLE_SIGN_IN_CLIENT_ID"]
    GoogleSignIn.client_secret = ENV["GOOGLE_SIGN_IN_CLIENT_SECRET"]
    ApplicationController.allow_forgery_protection = @previous_forgery_protection
  end

  test "sign-in page offers Google and Discord without putting either on the homepage" do
    get root_path
    assert_response :success
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "form", count: 0
    assert_select "button", text: "Continue with Google", count: 0
    assert_select "button", text: "Continue with Discord", count: 0

    get new_session_path
    assert_response :success
    assert_select "form[action='#{google_sign_in.authorization_path}']" do
      assert_select "button[type=submit]", "Continue with Google"
      assert_select "input[name=proceed_to][value='#{sign_in_google_url}']"
    end
    assert_select "form[action='#{discord_sign_in_path}'] button", "Continue with Discord"
    assert_select "form[action='#{connect_youtube_path}']", count: 0
  end

  test "Google authorization requests identity scopes and the gem callback, not YouTube" do
    authorization = start_google_sign_in
    location = URI.parse(response.location)
    assert_equal [ "https", "accounts.google.com", "/o/oauth2/auth" ], [ location.scheme, location.host, location.path ]
    assert_equal SETTINGS["GOOGLE_SIGN_IN_CLIENT_ID"], authorization["client_id"]
    assert_equal "http://localhost:3000/google_sign_in/callback", authorization["redirect_uri"]
    assert_equal "openid profile email", authorization["scope"]
    refute_includes authorization["scope"], "youtube"
    assert_nil authorization["client_secret"]
  end

  test "creates an account from the Google user ID and reuses it after sign-out" do
    assert_difference "User.count", 1 do
      finish_google_sign_in
      assert_redirected_to onboarding_path
    end
    user = User.find_by!(google_id: GOOGLE_ID)
    assert_nil user.discord_id
    assert_nil user.nickname
    assert_equal user.id, request.session[:user_id]
    refute_includes request.session.to_hash.to_s, ID_TOKEN

    follow_redirect!
    assert_select "h1", "Choose a nickname"
    complete_onboarding(nickname: "Google Fox")
    follow_redirect!
    assert_select "h1", "Account"
    assert_select ".home-account p", "Signed in with Google"
    assert_select ".home-account p", "Nickname: Google Fox"
    get root_path
    assert_select "header.site-header a[href='#{profile_path}']", "Account"
    get profile_path
    post sign_out_path, params: { _method: "delete", authenticity_token: form_token(sign_out_path) }
    assert_redirected_to new_session_path

    assert_no_difference "User.count" do
      finish_google_sign_in
      assert_redirected_to profile_path
    end
    assert_equal user.id, request.session[:user_id]
  end

  test "Google sign-in does not start YouTube linking" do
    finish_google_sign_in
    follow_redirect!
    assert_select "form[action='#{connect_youtube_path}']", count: 0
    complete_onboarding(nickname: "Viewer Fox")
    follow_redirect!
    assert_select "form[action='#{connect_youtube_path}']", count: 0
    assert_nil User.find_by!(google_id: GOOGLE_ID).youtube_connection
  end

  test "invalid Google identity and missing callback flash do not sign in" do
    get sign_in_google_path
    assert_redirected_to new_session_path
    assert_nil request.session[:user_id]

    stub_google_token
    with_google_identity(->(*) { raise GoogleIDToken::ValidationError, "bad token" }) do
      finish_google_callback
    end
    assert_redirected_to new_session_path
    assert_nil request.session[:user_id]
    follow_redirect!
    assert_select "[role=alert]", "Google sign-in didn’t complete. Please try again."
    refute_includes response.body, "bad token"
  end

  test "missing Google sign-in settings hide the Google button and reject the callback handler" do
    ENV.delete("GOOGLE_SIGN_IN_CLIENT_SECRET")
    GoogleSignIn.client_secret = nil

    get new_session_path
    assert_select "button", text: "Continue with Google", count: 0
    assert_select "button", "Continue with Discord"
    get sign_in_google_path
    assert_redirected_to new_session_path
  end

  test "development shows Google and Discord buttons without credentials and explains a click" do
    SETTINGS.each_key { |key| ENV.delete(key) }
    GoogleSignIn.client_id = nil
    GoogleSignIn.client_secret = nil

    with_rails_env("development") do
      get new_session_path
      assert_response :success
      assert_select "title", "Sign in | We Beat Games"
      assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
      assert_select "button", "Continue with Google"
      assert_select "button", "Continue with Discord"
      assert_select "form[action='#{google_sign_in.authorization_path}']", count: 0

      get sign_in_google_path
      assert_redirected_to new_session_path
      follow_redirect!
      assert_select "[role=alert]", GoogleSignInConfig::MISSING_CREDENTIALS
      refute_includes response.body, "GOOGLE_SIGN_IN_CLIENT_SECRET="

      post discord_sign_in_path, params: { authenticity_token: css_select("meta[name=csrf-token]").sole["content"] }
      assert_redirected_to new_session_path
      follow_redirect!
      assert_select "[role=alert]", DiscordOauth::MISSING_CREDENTIALS

      post google_sign_in.authorization_path, params: { proceed_to: sign_in_google_url }
      assert_redirected_to "/session/new"
      follow_redirect!
      assert_select "[role=alert]", GoogleSignInConfig::MISSING_CREDENTIALS
    end
  end

  private

  def form_token(path)
    css_select("form[action='#{path}'] input[name=authenticity_token]").sole["value"]
  end

  def start_google_sign_in
    get new_session_path
    post google_sign_in.authorization_path, params: { proceed_to: sign_in_google_url }
    assert_response :redirect
    URI.decode_www_form(URI.parse(response.location).query).to_h
  end

  def finish_google_callback
    authorization = start_google_sign_in
    get google_sign_in.callback_path, params: { code: AUTH_CODE, state: authorization.fetch("state") }
    follow_redirect!
  end

  def finish_google_sign_in
    stub_google_token
    with_google_identity({ "sub" => GOOGLE_ID }) do
      finish_google_callback
    end
  end

  def with_google_identity(result)
    previous = GoogleSignIn::Identity.validator
    GoogleSignIn::Identity.validator = FakeGoogleValidator.new(result)
    yield
  ensure
    GoogleSignIn::Identity.validator = previous
  end

  class FakeGoogleValidator
    def initialize(result)
      @result = result
    end

    def check(*)
      @result.respond_to?(:call) ? @result.call : @result
    end
  end

  def stub_google_token
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return_json(
      body: { access_token: "fake-access", id_token: ID_TOKEN, token_type: "Bearer", expires_in: 3600 }
    )
  end
end

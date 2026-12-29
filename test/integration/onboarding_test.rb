require "test_helper"
require "webmock/minitest"

class OnboardingTest < ActionDispatch::IntegrationTest
  SETTINGS = {
    "DISCORD_CLIENT_ID" => "123456789012345678",
    "DISCORD_CLIENT_SECRET" => "test-client-secret",
    "DISCORD_REDIRECT_URI" => "http://localhost:3000/auth/discord/callback"
  }.freeze
  DISCORD_ID = "987654321012345678"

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

  test "privacy and terms say nickname is public and optional fields stay blank when omitted" do
    get privacy_path
    assert_response :success
    assert_select "title", "Privacy | We Beat Games"
    assert_select "p", text: /nickname is public/i
    assert_select "p", text: /Gender and country are optional/
    assert_select "p", text: /If you omit gender or country, we store and show nothing/
    refute_match(/not specified/i, response.body)

    get terms_path
    assert_response :success
    assert_select "title", "Terms | We Beat Games"
    assert_select "p", text: /nickname is public/i
    assert_select "p", text: /Gender and country are optional/
    assert_select "p", text: /If you omit them, we store and show nothing/
  end

  test "signed-in users without a nickname must finish onboarding before Account" do
    user = sign_in_user
    get profile_path
    assert_redirected_to onboarding_path
    get root_path
    assert_redirected_to onboarding_path
    get onboarding_path
    assert_response :success
    assert_select "title", "Welcome | We Beat Games"
    assert_select "h1", "Welcome"
    assert_select "button.onboarding-next", "Next"
    assert_select "button.onboarding-back", count: 0
    assert_select "img.onboarding-art"
    assert_select "header.site-header", count: 0
    refute_match(/Your nickname is public/, response.body)
    refute_match(/Leave them blank to store nothing/, response.body)
    refute_match(/Gender and country are optional and public when provided/, response.body)
    assert_nil user.reload.nickname
    assert_nil user.gender
    assert_nil user.country
  end

  test "onboarding screens collect nickname, optional gender, and optional country" do
    user = sign_in_user
    get onboarding_path
    advance_onboarding_welcome
    assert_select "title", "Choose a nickname | We Beat Games"
    assert_select "h1", "Choose a nickname"
    assert_select "img.onboarding-art", count: 0
    assert_select "input[name='user[nickname]']"
    assert_select "input[name='user[nickname]'][value=?]", "Copied Discord Name", count: 0
    assert_select "button.onboarding-back[aria-label=Back]"
    assert_select "button", "Next"
    refute_match(/Your nickname is public/, response.body)

    patch_onboarding(user: { nickname: "  New Fox  " })
    assert_redirected_to onboarding_path
    follow_redirect!
    assert_select "title", "Gender | We Beat Games"
    assert_select "h1", "Gender"
    assert_select "img.onboarding-art", count: 0
    assert_select "p", text: "Optional", count: 0
    assert_select "select[name='user[gender]'] option[value=Male]"
    assert_select "select[name='user[gender]'] option[value=Female]"
    assert_select "select[name='user[gender]'] option[value=Other]"
    assert_select "select[name='user[gender]'] option[value='Not specified'][selected=selected]"
    assert_select "input[type=radio]", count: 0
    assert_select "button.onboarding-back[aria-label=Back]"
    assert_select ".onboarding-nav button.onboarding-next", "Next"
    assert_select ".onboarding-nav button.onboarding-skip", "Skip"
    assert_equal %w[Next Skip], css_select(".onboarding-nav button").map { |button| button.text.strip }

    patch_onboarding(user: { gender: "Not specified" })
    follow_redirect!
    assert_select "title", "Country | We Beat Games"
    assert_select "h1", "Country"
    assert_select "img.onboarding-art", count: 0
    assert_select "p", text: "Optional", count: 0
    assert_select "select[name='user[country]'] option[value='']", "Not specified"
    assert_select "select[name='user[country]'] option[value=Philippines]"
    assert_select "select[name='user[country]'] option[value=Japan]"
    assert_select "input.country-picker-input[role=combobox]"
    assert_select "input.country-picker-input[value='Not specified']"
    assert_select ".country-picker-option", "Not specified"
    assert_select "img.country-flag[src*='circle-flags/ph']"
    assert_select "button.onboarding-back[aria-label=Back]"
    assert_equal %w[Next Skip], css_select(".onboarding-nav button").map { |button| button.text.strip }
    patch_onboarding(skip: "1")
    follow_redirect!
    assert_select "title", "Connect YouTube | We Beat Games"
    assert_select "h1", "Welcome, New Fox."
    assert_select "img.onboarding-art", count: 0
    assert_select "img.onboarding-connect-fox"
    assert_select "svg.onboarding-connect-chain[aria-hidden=true]"
    assert_select "a[href='https://www.youtube.com'] img.youtube-logo[alt=YouTube]"
    assert_select "button.onboarding-back[aria-label=Back]"
    assert_select "button.onboarding-skip", "Skip for now"
    assert_select "button.onboarding-next", count: 0
    assert_select ".onboarding-nav button", text: "Back", count: 0
    assert_select "a[href='#{privacy_path}']", count: 1
    assert_select "a[href='#{terms_path}']", count: 1

    user.reload
    assert_equal "New Fox", user.nickname
    assert_nil user.gender
    assert_nil user.country
    assert_equal "youtube", user.onboarding_step
  end

  test "nickname is required, unique, and typed by the player" do
    User.create!(discord_id: "111111111111111111", nickname: "Taken Fox", onboarding_completed_at: Time.current)
    user = sign_in_user

    get onboarding_path
    advance_onboarding_welcome
    patch_onboarding(user: { nickname: "   " })
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /Nickname is required/
    assert_nil user.reload.nickname

    get onboarding_path
    patch_onboarding(user: { nickname: "Taken Fox" })
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /taken/
    assert_nil user.reload.nickname

    get onboarding_path
    patch_onboarding(user: { nickname: "  New Fox  " })
    assert_redirected_to onboarding_path
    user.reload
    assert_equal "New Fox", user.nickname
    follow_redirect!
    assert_select "h1", "Gender"
  end

  test "gender rejects values outside Male, Female, Other, and Not specified" do
    user = sign_in_user
    get onboarding_path
    advance_onboarding_welcome
    patch_onboarding(user: { nickname: "Choice Fox" })
    follow_redirect!
    patch_onboarding(user: { gender: "fox" })
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /Male, Female, or Other/
    assert_nil user.reload.gender

    patch_onboarding(user: { gender: "Female" })
    assert_redirected_to onboarding_path
    assert_equal "Female", user.reload.gender
  end

  test "Back returns to the previous onboarding screen" do
    sign_in_user
    get onboarding_path
    advance_onboarding_welcome
    patch_onboarding(user: { nickname: "Back Fox" })
    follow_redirect!
    assert_select "button.onboarding-back[aria-label=Back]"
    post back_onboarding_path, params: { authenticity_token: form_token(back_onboarding_path) }
    assert_redirected_to onboarding_path
    follow_redirect!
    assert_select "h1", "Choose a nickname"
    assert_select "input[name='user[nickname]'][value=?]", "Back Fox"
  end

  test "Connect YouTube is the primary onboarding action and legal links appear once" do
    previous = ENV.to_h.slice("YOUTUBE_CLIENT_ID", "YOUTUBE_CLIENT_SECRET", "YOUTUBE_REDIRECT_URI")
    ENV["YOUTUBE_CLIENT_ID"] = "fake-web-client.apps.googleusercontent.com"
    ENV["YOUTUBE_CLIENT_SECRET"] = "fake-google-secret"
    ENV["YOUTUBE_REDIRECT_URI"] = "http://localhost:3000/auth/youtube/callback"

    sign_in_user
    get onboarding_path
    advance_onboarding_welcome
    patch_onboarding(user: { nickname: "Connect Fox" })
    follow_redirect!
    patch_onboarding(user: { gender: "Not specified" })
    follow_redirect!
    patch_onboarding(skip: "1")
    follow_redirect!

    assert_select "title", "Connect YouTube | We Beat Games"
    assert_select "img.onboarding-connect-fox"
    assert_select "svg.onboarding-connect-chain[aria-hidden=true]"
    assert_select "a[href='https://www.youtube.com'] img.youtube-logo[alt=YouTube]"
    assert_select "p", text: "Optional", count: 0
    assert_select "button.onboarding-next", "Connect YouTube"
    assert_select "button.onboarding-skip", "Skip for now"
    assert_equal [ "Connect YouTube", "Skip for now" ],
      css_select("button").map { |button| button.text.strip }.select { |label| label.in?([ "Connect YouTube", "Skip for now" ]) }
    assert_select "a[href='#{privacy_path}']", text: "Privacy Policy", count: 1
    assert_select "a[href='#{terms_path}']", text: "Terms", count: 1
    assert_select ".onboarding-policies", count: 0
    assert_select "label.app-checkbox input[type=checkbox][name=youtube_consent][required]"
    assert_select "label.app-checkbox span", text: "I agree to the Privacy Policy and Terms."
    assert_select "img.youtube-logo[src*='yt_logo_fullcolor_white_digital']"
  ensure
    %w[YOUTUBE_CLIENT_ID YOUTUBE_CLIENT_SECRET YOUTUBE_REDIRECT_URI].each do |key|
      if previous[key]
        ENV[key] = previous[key]
      else
        ENV.delete(key)
      end
    end
  end

  test "skipping YouTube makes a viewer who can connect later from Account" do
    user = sign_in_user
    complete_onboarding(nickname: "Stand Fox", gender: "Female", country: "Philippines")
    assert_redirected_to profile_path
    follow_redirect!
    assert_select "[role=status]", "You’re in. Watch beats, keep a quest list, and cheer a finish. Connect YouTube later if you want to post one."
    assert_select "p", "Nickname: Stand Fox"
    assert_select "p", "Gender: Female"
    assert_select "p.account-country", /Country: Philippines/
    assert_select "p.account-country img.country-flag[src*='circle-flags/ph']"
    user.reload
    assert user.onboarding_complete?
    assert_equal "Female", user.gender
    assert_equal "Philippines", user.country
    assert_nil user.youtube_connection

    get root_path
    assert_response :success
    assert_select "main h1", "We Beat Games"
    assert_select "header.site-header a[href='#{profile_path}']", "Account"
  end

  test "Account can change or clear optional public fields" do
    user = sign_in_user
    complete_onboarding(nickname: "Edit Fox", gender: "Other", country: "Japan")
    follow_redirect!
    patch profile_path, params: {
      authenticity_token: form_token(profile_path),
      user: { nickname: "Edit Fox", gender: "Not specified", country: "" }
    }
    assert_redirected_to profile_path
    user.reload
    assert_nil user.gender
    assert_nil user.country
    follow_redirect!
    assert_select "p", text: "Gender:", count: 0
    assert_select "p", text: "Country:", count: 0
    assert_select "p", text: "Gender: Not specified", count: 0
    assert_select "select[name='user[gender]'] option[value=Male]"
    assert_select "select[name='user[gender]'] option[value=Female]"
    assert_select "select[name='user[gender]'] option[value=Other]"
    assert_select "select[name='user[gender]'] option[value='Not specified'][selected=selected]"
    assert_select "input[name='user[gender]']", count: 0
    assert_select "input[type=radio]", count: 0
    assert_select "select[name='user[country]'] option[value=''][selected=selected]"
    assert_select "input.country-picker-input[role=combobox]"
    assert_select "input.country-picker-input[value='Not specified']"
    assert_select "label", text: /Country \(optional\)/, count: 0
    assert_select "p", text: /Gender and country are optional and public when provided/
  end

  test "country rejects values outside the listed countries and stores a blank choice as nothing" do
    user = sign_in_user
    get onboarding_path
    advance_onboarding_welcome
    patch_onboarding(user: { nickname: "Country Fox" })
    follow_redirect!
    patch_onboarding(user: { gender: "Not specified" })
    follow_redirect!
    patch_onboarding(user: { country: "Narnia" })
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /listed country/
    assert_nil user.reload.country

    patch_onboarding(user: { country: "" })
    assert_redirected_to onboarding_path
    assert_nil user.reload.country
  end

  test "onboarding and profile updates reject missing CSRF tokens" do
    sign_in_user
    get onboarding_path
    patch onboarding_path, params: { user: { nickname: "No Token" } }
    assert_response 422
    complete_onboarding(nickname: "Token Fox")
    get profile_path
    patch profile_path, params: { user: { nickname: "Token Fox" } }
    assert_response 422
  end

  private

  def form_token(path)
    css_select("form[action='#{path}'] input[name=authenticity_token]").first["value"]
  end

  def sign_in_user(discord_id = DISCORD_ID)
    get new_session_path
    post discord_sign_in_path, params: { authenticity_token: form_token(discord_sign_in_path) }
    authorization = URI.decode_www_form(URI.parse(response.location).query).to_h
    stub_request(:post, "https://discord.com/api/oauth2/token").to_return_json(body: { access_token: "test-access-token" })
    stub_request(:get, "https://discord.com/api/v10/users/@me").to_return_json(
      body: { id: discord_id, username: "Copied Discord Name" }
    )
    get discord_callback_path, params: { code: "test-provider-code", state: authorization.fetch("state"), iss: "https://discord.com" }
    User.find_by!(discord_id: discord_id)
  end
end

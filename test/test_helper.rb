ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
    def with_rails_env(name)
      previous = Rails.env
      Rails.env = name
      yield
    ensure
      Rails.env = previous
    end

    def complete_onboarding(nickname: "Player One", gender: "", country: "", browser: self)
      browser.get onboarding_path
      advance_onboarding_welcome(browser)
      patch_onboarding(browser, user: { nickname: nickname })
      browser.follow_redirect! if browser.response.redirect?
      patch_onboarding(browser, user: { gender: gender })
      browser.follow_redirect! if browser.response.redirect?
      patch_onboarding(browser, user: { country: country })
      browser.follow_redirect! if browser.response.redirect?
      skip_token = browser.css_select("form[action='#{skip_youtube_onboarding_path}'] input[name=authenticity_token]").first&.[]("value")
      skip_params = {}
      skip_params[:authenticity_token] = skip_token if skip_token
      browser.post skip_youtube_onboarding_path, params: skip_params
    end

    def advance_onboarding_welcome(browser = self)
      token = browser.css_select("input[name=authenticity_token]").first&.[]("value")
      params = {}
      params[:authenticity_token] = token if token
      browser.patch onboarding_path, params: params
      browser.follow_redirect! if browser.response.redirect?
    end

    def patch_onboarding(browser = self, params)
      token = browser.css_select("form[action='#{onboarding_path}'] input[name=authenticity_token]").first&.[]("value")
      params = params.merge(authenticity_token: token) if token
      browser.patch onboarding_path, params: params
    end
  end
end

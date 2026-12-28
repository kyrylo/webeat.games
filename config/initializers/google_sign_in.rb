# Same ENV pattern as kyrylo/weuserails.com. Keep these separate from the
# YouTube YOUTUBE_CLIENT_* settings so Google sign-in never requests YouTube scopes.
Rails.application.configure do
  config.google_sign_in.client_id = ENV["GOOGLE_SIGN_IN_CLIENT_ID"]
  config.google_sign_in.client_secret = ENV["GOOGLE_SIGN_IN_CLIENT_SECRET"]
end

module UnconfiguredGoogleSignIn
  extend ActiveSupport::Concern

  included do
    before_action :reject_unconfigured_google_sign_in
  end

  private
    def reject_unconfigured_google_sign_in
      return if GoogleSignInConfig.configured?

      if GoogleSignInConfig.offered?
        redirect_to main_app.new_session_path, alert: GoogleSignInConfig::MISSING_CREDENTIALS, status: :see_other
      else
        redirect_to main_app.new_session_path, alert: "Google sign-in didn’t complete. Please try again.", status: :see_other
      end
    end
end

Rails.application.config.to_prepare do
  GoogleSignIn::AuthorizationsController.include UnconfiguredGoogleSignIn
  GoogleSignIn::CallbacksController.include UnconfiguredGoogleSignIn
end

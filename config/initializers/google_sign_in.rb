# Same ENV pattern as kyrylo/weuserails.com. Keep these separate from the
# YouTube GOOGLE_CLIENT_* settings so Google sign-in never requests YouTube scopes.
Rails.application.configure do
  config.google_sign_in.client_id = ENV["GOOGLE_SIGN_IN_CLIENT_ID"]
  config.google_sign_in.client_secret = ENV["GOOGLE_SIGN_IN_CLIENT_SECRET"]
end

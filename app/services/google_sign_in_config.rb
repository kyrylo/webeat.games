class GoogleSignInConfig
  CLIENT_ID = /\A[A-Za-z0-9_-]+\.apps\.googleusercontent\.com\z/
  MISSING_CREDENTIALS = "Google sign-in isn’t configured. Set GOOGLE_SIGN_IN_CLIENT_ID and GOOGLE_SIGN_IN_CLIENT_SECRET, then restart the app."

  def self.apply!
    client_id = ENV["GOOGLE_SIGN_IN_CLIENT_ID"]
    client_secret = ENV["GOOGLE_SIGN_IN_CLIENT_SECRET"]
    GoogleSignIn.client_id = client_id if client_id.present?
    GoogleSignIn.client_secret = client_secret if client_secret.present?
  end

  def self.configured?
    apply!
    GoogleSignIn.client_id.to_s.match?(CLIENT_ID) && GoogleSignIn.client_secret.present?
  end

  def self.offered?
    configured? || Rails.env.development?
  end
end

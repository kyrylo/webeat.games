# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :oauth_state, :pkce_verifier, :browser_session_id, :channel_title, :channel_id,
  :id_token,
  /\A(?:code|state|code_verifier|error|error_description|error_uri|session_state)\z/
]

# Don't log the Google authorization redirect, which contains per-attempt state.
Rails.application.config.filter_redirect += [ "https://accounts.google.com/o/oauth2/v2/auth" ]

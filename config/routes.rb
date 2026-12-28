Rails.application.routes.draw do
  root "home#show"
  get "session/new", to: "sessions#new", as: :new_session
  resource :profile, only: %i[show update]
  resource :onboarding, only: %i[show update] do
    post :back
    post :skip_youtube
  end
  post "auth/discord", to: "sessions#start", as: :discord_sign_in
  get "auth/discord/callback", to: "sessions#callback", as: :discord_callback
  get "sign_in/google", to: "google_sessions#create", as: :sign_in_google
  post "account/youtube", to: "youtube_connections#start", as: :connect_youtube
  get "auth/youtube/callback", to: "youtube_connections#callback", as: :youtube_callback
  get "account/youtube/review", to: "youtube_connections#review", as: :review_youtube
  post "account/youtube/confirm", to: "youtube_connections#confirm", as: :confirm_youtube
  delete "account/youtube", to: "youtube_connections#destroy", as: :disconnect_youtube
  get "privacy", to: "policies#privacy", as: :privacy
  get "terms", to: "policies#terms", as: :terms
  delete "session", to: "sessions#destroy", as: :sign_out
  get "favicon.ico", to: redirect(status: 307) { ActionController::Base.helpers.image_path("we-beat-games-favicon.ico") }
  get "up" => "rails/health#show", as: :rails_health_check
end

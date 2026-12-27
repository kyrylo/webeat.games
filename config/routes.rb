Rails.application.routes.draw do
  root "home#show"
  post "auth/discord", to: "sessions#start", as: :discord_sign_in
  get "auth/discord/callback", to: "sessions#callback", as: :discord_callback
  delete "session", to: "sessions#destroy", as: :sign_out
  get "favicon.ico", to: redirect(status: 307) { ActionController::Base.helpers.image_path("we-beat-games-favicon.ico") }
  get "up" => "rails/health#show", as: :rails_health_check
end

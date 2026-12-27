Rails.application.routes.draw do
  root "home#show"
  get "favicon.ico", to: redirect(status: 307) { ActionController::Base.helpers.image_path("we-beat-games-favicon.ico") }
  get "up" => "rails/health#show", as: :rails_health_check
end

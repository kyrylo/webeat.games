require "rails/welcome_controller"

Rails.application.routes.draw do
  # Serve the framework's welcome page without enabling development-only routes.
  root "rails/welcome#index"
  get "up" => "rails/health#show", as: :rails_health_check
end

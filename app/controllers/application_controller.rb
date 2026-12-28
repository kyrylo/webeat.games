class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :current_user

  private

  def current_user
    @current_user ||= User.find_by(id: session[:user_id]) if session[:user_id].present?
  end

  def after_sign_in_path
    current_user&.onboarding_complete? ? profile_path : onboarding_path
  end

  def require_finished_onboarding
    return unless current_user
    return if current_user.onboarding_complete?

    redirect_to onboarding_path, status: :see_other
  end
end

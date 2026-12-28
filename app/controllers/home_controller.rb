class HomeController < ApplicationController
  def show
    return redirect_to onboarding_path, status: :see_other if current_user && !current_user.onboarding_complete?

    @signed_in = current_user.present?
    no_store if @signed_in
  end
end

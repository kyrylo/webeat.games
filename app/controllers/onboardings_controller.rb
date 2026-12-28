class OnboardingsController < ApplicationController
  before_action :protect_onboarding_response
  before_action :require_account

  def show
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    if current_user.nickname.present?
      return finish_linked_youtube if current_user.youtube_connection&.linked?

      load_youtube_prompt
      render :youtube
    else
      @user = current_user
    end
  end

  def update
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    @user = current_user
    @user.assign_attributes(profile_params)
    if @user.nickname.blank?
      @user.errors.add(:nickname, "is required")
      return render :show, status: :unprocessable_entity
    end

    if @user.save
      if @user.youtube_connection&.linked?
        finish_linked_youtube
      else
        redirect_to onboarding_path, status: :see_other
      end
    else
      render :show, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    @user.errors.add(:nickname, "is already taken")
    render :show, status: :unprocessable_entity
  end

  def skip_youtube
    return redirect_to onboarding_path, status: :see_other if current_user.nickname.blank?
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    current_user.complete_youtube_onboarding!
    redirect_to profile_path, notice: "You’re in. Watch beats, keep a quest list, and cheer a finish. Connect YouTube later if you want to post one.",
      status: :see_other
  end

  private

  def require_account
    redirect_to new_session_path, status: :see_other unless current_user
  end

  def protect_onboarding_response
    no_store
    response.headers["Referrer-Policy"] = "same-origin"
  end

  def profile_params
    params.require(:user).permit(:nickname, :gender, :country)
  end

  def load_youtube_prompt
    @youtube_connection = current_user.youtube_connection
    @youtube_enabled = YoutubeOauth.configured.present?
  end

  def finish_linked_youtube
    current_user.complete_youtube_onboarding!
    redirect_to profile_path, status: :see_other
  end
end

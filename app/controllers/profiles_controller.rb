class ProfilesController < ApplicationController
  before_action :require_account
  before_action :require_finished_onboarding

  def show
    load_account
  end

  def update
    current_user.assign_attributes(profile_params)
    if current_user.nickname.blank?
      current_user.errors.add(:nickname, "is required")
      load_account
      return render :show, status: :unprocessable_entity
    end

    if current_user.save
      redirect_to profile_path, notice: "Profile saved.", status: :see_other
    else
      load_account
      render :show, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    current_user.errors.add(:nickname, "is already taken")
    load_account
    render :show, status: :unprocessable_entity
  end

  private

  def require_account
    redirect_to new_session_path, status: :see_other unless current_user
  end

  def load_account
    @youtube_connection = current_user.youtube_connection
    @youtube_enabled = YoutubeOauth.configured.present?
    @sign_in_provider = current_user.sign_in_provider
    no_store
    response.headers["Referrer-Policy"] = "same-origin"
  end

  def profile_params
    params.require(:user).permit(:nickname, :gender, :country)
  end
end

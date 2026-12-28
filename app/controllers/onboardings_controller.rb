class OnboardingsController < ApplicationController
  PREVIOUS_STEP = {
    "nickname" => "welcome",
    "gender" => "nickname",
    "country" => "gender",
    "youtube" => "country"
  }.freeze

  before_action :protect_onboarding_response
  before_action :require_account

  def show
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    if current_user.current_onboarding_step == "youtube" && current_user.youtube_connection&.linked?
      return finish_linked_youtube
    end

    prepare_screen
  end

  def update
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    @user = current_user
    case @user.current_onboarding_step
    when "welcome"
      advance_to("nickname")
    when "nickname"
      save_nickname
    when "gender"
      save_optional_field(:gender, "country")
    when "country"
      save_optional_field(:country, "youtube")
    else
      redirect_to onboarding_path, status: :see_other
    end
  end

  def back
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?

    previous = PREVIOUS_STEP[current_user.current_onboarding_step]
    current_user.update!(onboarding_step: previous) if previous
    redirect_to onboarding_path, status: :see_other
  end

  def skip_youtube
    return redirect_to onboarding_path, status: :see_other if current_user.nickname.blank?
    return redirect_to profile_path, status: :see_other if current_user.onboarding_complete?
    return redirect_to onboarding_path, status: :see_other unless current_user.current_onboarding_step == "youtube"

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
    user_params = params[:user]
    return ActionController::Parameters.new.permit(:nickname, :gender, :country) unless user_params

    user_params.permit(:nickname, :gender, :country)
  end

  def prepare_screen
    @user = current_user
    @step = current_user.current_onboarding_step
    load_youtube_prompt if @step == "youtube"
  end

  def advance_to(step)
    current_user.update!(onboarding_step: step)
    redirect_to onboarding_path, status: :see_other
  end

  def save_nickname
    @user.nickname = profile_params[:nickname]
    if @user.nickname.blank?
      @user.errors.add(:nickname, "is required")
      prepare_screen
      return render :show, status: :unprocessable_entity
    end

    @user.onboarding_step = "gender"
    if @user.save
      redirect_to onboarding_path, status: :see_other
    else
      prepare_screen
      render :show, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    @user.errors.add(:nickname, "is already taken")
    prepare_screen
    render :show, status: :unprocessable_entity
  end

  def save_optional_field(field, next_step)
    @user.public_send("#{field}=", params[:skip].present? ? nil : profile_params[field])
    @user.onboarding_step = next_step
    if @user.save
      if next_step == "youtube" && @user.youtube_connection&.linked?
        finish_linked_youtube
      else
        redirect_to onboarding_path, status: :see_other
      end
    else
      @user.onboarding_step = field.to_s
      prepare_screen
      render :show, status: :unprocessable_entity
    end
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

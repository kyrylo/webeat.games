require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "nickname is trimmed, unique regardless of case, and optional fields stay blank" do
    user = User.create!(discord_id: "1", nickname: "  Fox  ", gender: "  ", country: "")
    assert_equal "Fox", user.nickname
    assert_nil user.gender
    assert_nil user.country

    duplicate = User.new(discord_id: "2", nickname: "fox")
    refute duplicate.valid?
    assert_includes duplicate.errors[:nickname], "has already been taken"
  end

  test "nickname rejects empty and unsafe marks" do
    user = User.new(google_id: "g1", nickname: "!!!")
    refute user.valid?
    user.nickname = "Good Name"
    assert user.valid?
  end

  test "gender accepts Male Female or Other and stores Not specified as blank" do
    user = User.new(discord_id: "1", nickname: "Fox", gender: "Not specified")
    assert user.valid?
    assert_nil user.gender
    assert_equal "Not specified", user.gender_choice

    user.gender = "Female"
    assert user.valid?

    user.gender = "fox"
    refute user.valid?
  end

  test "country accepts listed names and stores a blank choice as nothing" do
    user = User.new(discord_id: "1", nickname: "Fox", country: "")
    assert user.valid?
    assert_nil user.country

    user.country = "Philippines"
    assert user.valid?
    assert_equal "circle-flags/ph.svg", user.country_flag_asset

    user.country = "Narnia"
    refute user.valid?
  end

  test "onboarding starts at welcome and resumes YouTube after a nickname" do
    user = User.new(discord_id: "1")
    assert_equal "welcome", user.current_onboarding_step

    user.nickname = "Fox"
    assert_equal "youtube", user.current_onboarding_step

    user.onboarding_step = "gender"
    assert_equal "gender", user.current_onboarding_step

    user.onboarding_completed_at = Time.current
    assert_nil user.current_onboarding_step
  end
end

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
end

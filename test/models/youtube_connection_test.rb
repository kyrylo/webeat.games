require "test_helper"
require "webmock/minitest"
require "rake"

class YoutubeConnectionMaintenanceTest < ActiveSupport::TestCase
  CHANNEL_ID = "UC#{"A" * 22}"
  TOKEN_URL = "https://oauth2.googleapis.com/token"
  REVOKE_URL = "https://oauth2.googleapis.com/revoke"
  CHANNELS_URL = "https://youtube.googleapis.com/youtube/v3/channels"

  setup do
    @user = User.create!(discord_id: "9876543210")
    @oauth = YoutubeOauth.new("fake-client.apps.googleusercontent.com", "fake-secret", "http://localhost:3000/auth/youtube/callback")
    @connection = @user.create_youtube_connection!(status: :linked, channel_id: CHANNEL_ID,
      channel_title: "Original title", checked_at: 2.days.ago)
    @connection.store_refresh_token!("fake-refresh")
  end

  test "rechecks authorization and refreshes the same API channel ID and title" do
    refresh = stub_refresh(response: { access_token: "fake-access", refresh_token: "rotated-fake-refresh" })
    channel_check = stub_channel(CHANNEL_ID, "Renamed channel")
    freeze_time do
      assert @connection.maintain!(@oauth)
      assert_equal Time.current, @connection.reload.checked_at
      assert_equal CHANNEL_ID, @connection.channel_id
      assert_equal "Renamed channel", @connection.channel_title
      assert_equal "rotated-fake-refresh", @connection.refresh_token
      refute_includes @connection.attributes.to_s, "rotated-fake-refresh"
      refute_includes @connection.attributes.to_s, "fake-access"
      assert @connection.maintain!(@oauth)
    end
    assert_requested refresh, times: 1
    assert_requested channel_check, times: 1
  end

  test "authorization revoked at Google clears the local link and discards an already invalid token" do
    stub_refresh(status: 400, response: { error: "invalid_grant" })
    revoke = stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh")
      .to_return_json(status: 400, body: { error: "invalid_token" })

    assert @connection.maintain!(@oauth)
    assert_requested revoke
    assert_nil @user.reload.youtube_connection
  end

  test "a different channel returned during recheck is never substituted for the confirmed channel" do
    stub_refresh
    stub_channel("UC#{"B" * 22}")
    revoke = stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh").to_return(status: 200)

    assert @connection.maintain!(@oauth)
    assert_requested revoke
    assert_nil @user.reload.youtube_connection
  end

  test "a provider outage doesn't advance the check date, and stale API data expires even without Google configuration" do
    original_date = @connection.checked_at
    stub_refresh(status: 503, response: { error: "unavailable" })
    refute @connection.maintain!(@oauth)
    assert_equal original_date, @connection.reload.checked_at
    assert_predicate @connection, :visible_link?

    travel 28.days do
      refute_predicate @connection, :visible_link?
      stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh").to_timeout
      refute @connection.maintain!(nil)
      assert_predicate @connection.reload, :revoking?
      assert_nil @connection.channel_id
      assert_nil @connection.channel_title
      assert_nil @connection.checked_at
      revoke = stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh").to_return(status: 200)
      assert @connection.maintain!(nil)
      assert_requested revoke, times: 2
      assert_nil @user.reload.youtube_connection
    end
  end

  test "unconfirmed channel details and authorization are removed after the review expires" do
    @connection.update!(status: :reviewing, channel_title: "Unconfirmed channel", expires_at: 1.second.ago)
    revoke = stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh").to_return(status: 200)
    assert @connection.maintain!(nil)
    assert_requested revoke
    assert_nil @user.reload.youtube_connection
  end

  test "an in-flight revocation blocks duplicate calls until its lease expires" do
    @connection.update!(status: :revoking, revocation_started_at: Time.current)
    refute @connection.maintain!(nil)
    travel 2.minutes do
      revoke = stub_request(:post, REVOKE_URL).with(body: "token=fake-refresh").to_return(status: 200)
      assert @connection.maintain!(nil)
      assert_requested revoke
    end
  end

  test "the maintenance task processes expired reviews and skips a recent check" do
    @connection.update!(checked_at: Time.current)
    abandoned = User.create!(discord_id: "1111111111").create_youtube_connection!(
      status: :reviewing, expires_at: 1.second.ago, channel_id: CHANNEL_ID, channel_title: "An abandoned channel")
    task_name = "youtube:maintain"
    Rails.application.load_tasks unless Rake::Task.task_defined?(task_name)
    Rake::Task[task_name].reenable
    Rake::Task[task_name].invoke

    refute YoutubeConnection.exists?(abandoned.id)
    assert_predicate @connection.reload, :linked?
  end

  private

  def stub_refresh(status: 200, response: { access_token: "fake-access" })
    stub_request(:post, TOKEN_URL).with(body: {
      "grant_type" => "refresh_token", "refresh_token" => "fake-refresh",
      "client_id" => "fake-client.apps.googleusercontent.com", "client_secret" => "fake-secret"
    }).to_return_json(status: status, body: response)
  end

  def stub_channel(id, title = "The channel")
    stub_request(:get, CHANNELS_URL).with(
      query: { mine: "true", part: "snippet", fields: "nextPageToken,items(id,snippet(title))" },
      headers: { "Authorization" => "Bearer fake-access" }
    ).to_return_json(body: { items: [ { id: id, snippet: { title: title } } ] })
  end
end

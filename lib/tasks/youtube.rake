namespace :youtube do
  desc "Recheck YouTube links, remove stale data, and retry pending revocations"
  task maintain: :environment do
    oauth = YoutubeOauth.configured
    failed = false
    YoutubeConnection.where(status: :revoking)
      .or(YoutubeConnection.where.not(status: :linked).where(expires_at: ..Time.current))
      .or(YoutubeConnection.where(status: :linked, checked_at: ..YoutubeConnection::RECHECK_INTERVAL.ago))
      .find_each do |connection|
      failed = true unless connection.maintain!(oauth)
    end
    abort "Some YouTube connections could not be maintained; rerun the task." if failed
  end
end

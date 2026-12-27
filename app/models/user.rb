class User < ApplicationRecord
  has_one :youtube_connection, inverse_of: :user
end

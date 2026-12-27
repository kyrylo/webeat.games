require "test_helper"

class WelcomeTest < ActionDispatch::IntegrationTest
  test "root renders the default Rails welcome page" do
    get root_url

    assert_response :success
    assert_select "title", "Ruby on Rails #{Rails.version}"
    assert_select "img[alt='Ruby on Rails Logo']"
  end

  test "health check is available" do
    get rails_health_check_url

    assert_response :success
  end
end

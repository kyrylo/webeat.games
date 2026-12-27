require "test_helper"

class HomeTest < ActionDispatch::IntegrationTest
  test "root presents the site, its mascot, and community links" do
    get root_url

    assert_response :success
    assert_select "html[lang=en]"
    assert_select "title", "We Beat Games"
    assert_select "link[rel=icon][type='image/png'][href*='we-beat-games-logo-transparent']", count: 1
    assert_select "main > *", count: 4
    assert_select "main > h1 + img + p + nav", count: 1
    assert_select "main h1", "We Beat Games"
    assert_select "main .slogan", "What if beating video games was a game itself?"
    assert_select "main nav a", count: 2
    assert_select "main nav a[href='https://discord.gg/ZjxGbSxHS']", "Discord"
    assert_select "main nav a[href='https://github.com/kyrylo/webeat.games']", "GitHub"
    assert_select "main img[src*='we-beat-games-logo-transparent'][alt][width='1408'][height='1408']", count: 1
  end

  test "health check is available" do
    get rails_health_check_url

    assert_response :success
  end
end

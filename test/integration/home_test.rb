require "test_helper"

class HomeTest < ActionDispatch::IntegrationTest
  test "root presents the site, its mascot, and community links" do
    get root_url

    assert_response :success
    assert_select "html[lang=en]"
    assert_select "title", "We Beat Games"
    assert_select "main > *", count: 2
    assert_select "main > h1 + .home-scene", count: 1
    assert_select ".home-scene > .speech-bubble + img", count: 1
    assert_select "main h1", "We Beat Games"
    assert_select ".speech-bubble > p.slogan", "What if beating video games was a game itself?"
    assert_select ".speech-bubble > p.slogan + svg[aria-hidden=true] + nav.home-links", count: 1
    assert_select "main nav a", count: 2
    assert_select "main nav a[aria-label='Discord'][href='https://discord.gg/ZjxGbSxHS']", text: "", count: 1 do
      assert_select "svg[aria-hidden=true] > path[d]", count: 1
    end
    assert_select "main nav a[aria-label='GitHub'][href='https://github.com/kyrylo/webeat.games']", text: "", count: 1 do
      assert_select "svg[aria-hidden=true] > path[d]", count: 1
    end
    assert_select "main img[src*='we-beat-games-logo-transparent'][alt][width='1408'][height='1408']", count: 1
  end

  test "root links to fingerprinted fox favicons with an ICO fallback" do
    get root_url

    png = css_select("link[rel=icon][type='image/png'][sizes='64x64']").sole["href"]
    ico = css_select("link[rel=icon][type='image/vnd.microsoft.icon'][sizes='16x16 32x32 48x48']").sole["href"]
    assert_match %r{\A/assets/we-beat-games-favicon-[a-f0-9]+\.png\z}, png
    assert_match %r{\A/assets/we-beat-games-favicon-[a-f0-9]+\.ico\z}, ico

    get png
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal Rails.root.join("app/assets/images/we-beat-games-favicon.png").binread, response.body.b

    get "/favicon.ico"
    assert_response :temporary_redirect
    assert_redirected_to ico
    assert_match(/\bno-cache\b/, response.headers["Cache-Control"])
    follow_redirect!
    assert_response :success
    assert_equal "image/vnd.microsoft.icon", response.media_type
    assert_equal Rails.root.join("app/assets/images/we-beat-games-favicon.ico").binread, response.body.b
  end

  test "health check is available" do
    get rails_health_check_url

    assert_response :success
  end
end

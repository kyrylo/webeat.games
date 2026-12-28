require "test_helper"

class HomeTest < ActionDispatch::IntegrationTest
  test "root presents the site, its mascot, and community links" do
    get root_url

    assert_response :success
    assert_select "html[lang=en]"
    assert_select "main > *", count: 3
    assert_select "main > h1 + .home-scene", count: 1
    assert_select "footer.site-policies a[href='/privacy']"
    assert_select "footer.site-policies a[href='/terms']"
    assert_select ".home-scene > .speech-bubble + img", count: 1
    assert_select "main h1", "We Beat Games"
    assert_select ".speech-bubble > p.slogan", "What if beating video games was a game itself?"
    assert_select ".speech-bubble > p.slogan + svg[aria-hidden=true] + nav.home-links", count: 1
    assert_select "main nav a", count: 2
    assert_select "form", count: 0
    assert_select "header.site-header a[href='#{new_session_path}']", "Sign in"
    assert_select "a[href='#{profile_path}']", count: 0
    assert_select "footer.site-policies", text: /A community for beating video games/, count: 0
    refute_includes css_select("footer.site-policies").sole.text, "·"
    assert_select "footer.site-policies a[href='#{new_session_path}']", count: 0
    assert_select "main nav a[aria-label='Discord'][href='https://discord.gg/ZjxGbSxHS']", text: "", count: 1 do
      assert_select "svg[aria-hidden=true] > path[d]", count: 1
    end
    assert_select "main nav a[aria-label='GitHub'][href='https://github.com/kyrylo/webeat.games']", text: "", count: 1 do
      assert_select "svg[aria-hidden=true] > path[d]", count: 1
    end
    assert_select "main img[src*='we-beat-games-logo-transparent'][alt][width='1408'][height='1408']", count: 1
  end

  test "root provides canonical homepage metadata and a crawlable social image" do
    host! "preview.example"
    crawler = { "User-Agent" => "Twitterbot/1.0" }
    get root_path, headers: crawler

    assert_response :success
    title = "We Beat Games | A Community for Beating Video Games"
    description = "What if beating video games was a game itself? We Beat Games is a community for people who love finishing games. Find us on Discord and GitHub."
    alt = "An orange fox in a blue cap above “We Beat Games” and “What if beating video games was a game itself?”"
    canonical = "https://webeat.games/"
    assert_equal title, css_select("head title").sole.text
    assert_equal canonical, css_select("head link[rel=canonical]").sole["href"]
    assert_equal description, css_select("head meta[name=description]").sole["content"]
    assert_select "head meta[name=robots]", count: 0
    assert_nil response.headers["X-Robots-Tag"]

    image = css_select("head meta[property='og:image']").sole["content"]
    assert_match %r{\Ahttps://webeat\.games/assets/we-beat-games-social-[a-f0-9]+\.png\z}, image
    {
      "og:type" => "website",
      "og:site_name" => "We Beat Games",
      "og:title" => title,
      "og:description" => description,
      "og:url" => canonical,
      "og:image:type" => "image/png",
      "og:image:width" => "1200",
      "og:image:height" => "630",
      "og:image:alt" => alt
    }.each do |property, expected|
      assert_equal expected, css_select("head meta[property='#{property}']").sole["content"]
    end
    {
      "twitter:card" => "summary_large_image",
      "twitter:title" => title,
      "twitter:description" => description,
      "twitter:image" => image,
      "twitter:image:alt" => alt
    }.each do |name, expected|
      assert_equal expected, css_select("head meta[name='#{name}']").sole["content"]
    end
    assert_select "head meta[name='twitter:site'], head meta[name='twitter:creator']", count: 0

    get URI.parse(image).path, headers: crawler

    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal Rails.root.join("app/assets/images/we-beat-games-social.png").binread, response.body.b
    assert_equal "\x89PNG\r\n\x1A\n".b, response.body.b.byteslice(0, 8)
    assert_equal [ 1200, 630 ], response.body.b.unpack("NN", offset: 16)
    assert_operator response.body.bytesize, :<, 300_000
    assert_nil response.headers["X-Robots-Tag"]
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
    assert_select "link[rel=canonical], meta[property^='og:'], meta[name^='twitter:']", count: 0
  end

  test "not found responses do not advertise the homepage" do
    get "/missing-page"

    assert_response :not_found
    assert_select "link[rel=canonical], meta[property^='og:'], meta[name^='twitter:']", count: 0
  end
end

module ApplicationHelper
  def country_flag_tag(country_name, **options)
    asset = Country.flag_asset(country_name)
    return unless asset

    image_tag asset, { class: "country-flag", alt: "", width: 24, height: 24 }.merge(options)
  end
end

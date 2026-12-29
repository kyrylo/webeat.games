class Country
  Entry = Data.define(:id, :name)

  CATALOG = JSON.parse(Rails.root.join("config/countries.json").read).map { |row|
    Entry.new(id: row.fetch("id"), name: row.fetch("name"))
  }.freeze
  BY_NAME = CATALOG.index_by(&:name).freeze
  NAMES = CATALOG.map(&:name).freeze

  def self.all
    CATALOG
  end

  def self.names
    NAMES
  end

  def self.find_by_name(name)
    BY_NAME[name]
  end

  def self.flag_asset(name)
    country = find_by_name(name)
    "circle-flags/#{country.id}.svg" if country
  end
end

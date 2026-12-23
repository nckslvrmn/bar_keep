class Item < ApplicationRecord
  belongs_to :user
  has_and_belongs_to_many :categories
  has_many :item_metadata, dependent: :destroy
  has_one_attached :image

  MAX_QUANTITY_ADJUSTMENT = 999
  MAX_QUANTITY = 9999

  validates :name, presence: true
  validates :quantity, numericality: { only_integer: true, in: 0..MAX_QUANTITY }
  validates :low_stock_threshold, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  scope :out_of_stock, -> { where(quantity: 0) }
  scope :low_stock, -> { where("quantity > 0 AND quantity <= low_stock_threshold") }
  scope :in_stock, -> { where("quantity > 0 AND (low_stock_threshold IS NULL OR quantity > low_stock_threshold)") }
  scope :needs_restocking, -> { where("quantity = 0 OR (quantity <= low_stock_threshold AND low_stock_threshold IS NOT NULL)") }

  scope :by_categories, ->(category_ids, match_all: false) {
    return all if category_ids.blank?

    if match_all
      item_ids = joins(:categories)
                  .where(categories: { id: category_ids })
                  .group("items.id")
                  .having("COUNT(DISTINCT categories.id) = ?", category_ids.length)
                  .select(:id)
      where(id: item_ids)
    else
      joins(:categories).where(categories: { id: category_ids }).distinct
    end
  }

  scope :by_type, ->(item_type) { item_type.present? ? where(item_type: item_type) : all }

  scope :by_stock_status, ->(status) {
    case status
    when "out_of_stock" then out_of_stock
    when "low_stock" then low_stock
    when "in_stock" then in_stock
    else all
    end
  }

  RESTOCK_PRIORITY = Arel.sql(<<~SQL.squish)
    CASE
      WHEN quantity = 0 THEN 0
      WHEN low_stock_threshold IS NOT NULL AND quantity <= low_stock_threshold THEN 1
      ELSE 2
    END
  SQL

  scope :sorted_by, ->(key) {
    case key
    when "restock" then order(RESTOCK_PRIORITY, :name)
    when "quantity" then order(:quantity, :name)
    when "recent" then order(updated_at: :desc, name: :asc)
    else order(:name)
    end
  }

  scope :search, ->(query) {
    if query.present?
      pattern = "%#{sanitize_sql_like(query)}%"
      matches = Item.joins(:categories).where("categories.name LIKE ? ESCAPE '\\'", pattern)
      where("items.name LIKE ? ESCAPE '\\'", pattern).or(where(id: matches.select(:id)))
    end
  }

  ITEM_TYPES = [ "Alcohol", "Liqueur", "Juice", "Syrup", "Ingredient", "Other" ].freeze

  SORT_OPTIONS = {
    "name" => "Name",
    "restock" => "Needs restocking",
    "quantity" => "Quantity, low first",
    "recent" => "Recently updated"
  }.freeze

  validates :item_type, inclusion: { in: ITEM_TYPES }

  # Candidate URLs for the image, tried in order until one downloads. An uploaded file wins.
  attr_accessor :image_urls
  attribute :remove_image, :boolean

  before_validation :attach_image_from_urls, if: -> { image_urls.present? && !attachment_changes.key?("image") }
  before_save -> { self.image = nil }, if: -> { remove_image && !attachment_changes.key?("image") }
  after_save :sync_pending_categories

  def metadata_hash
    item_metadata.pluck(:key, :value).to_h
  end

  def update_metadata(attributes)
    entries = {}
    attributes.each { |key, value| entries[key.to_s] = value if value.present? }

    transaction do
      item_metadata.where.not(key: entries.keys).delete_all

      if entries.any?
        now = Time.current
        rows = entries.map { |key, value| { item_id: id, key: key, value: value, created_at: now, updated_at: now } }
        ItemMetadatum.upsert_all(rows, unique_by: [ :item_id, :key ], update_only: [ :value, :updated_at ])
      end
    end

    item_metadata.reset
  end

  # Returns the previous count for undo, or nil if someone has since changed it.
  def change_quantity!(delta: nil, quantity: nil, expected_quantity: nil)
    with_lock do
      previous = self.quantity
      next if expected_quantity && expected_quantity != previous

      target = quantity || previous + delta.clamp(-MAX_QUANTITY_ADJUSTMENT, MAX_QUANTITY_ADJUSTMENT)
      update!(quantity: target.clamp(0, MAX_QUANTITY))
      previous
    end
  end

  def out_of_stock?
    quantity == 0
  end

  def low_stock?
    low_stock_threshold.present? && quantity > 0 && quantity <= low_stock_threshold
  end

  def needs_restocking?
    out_of_stock? || low_stock?
  end

  def category_names
    return @pending_category_names.join(", ") if @pending_category_names

    categories.map(&:name).join(", ")
  end

  def category_names=(value)
    @pending_category_names = value.to_s.split(",").map(&:strip).reject(&:blank?).uniq
  end

  private

  def attach_image_from_urls
    attachable = Array(image_urls).compact_blank.lazy.filter_map { |url| download_image(url) }.first
    self.image_urls = nil

    if attachable
      self.image = attachable
    else
      errors.add(:image, "could not be downloaded, pick another or upload a file")
    end
  end

  def download_image(url)
    BackgroundRemoval.apply(RemoteImage.fetch(url))
  rescue RemoteImage::Error, Vips::Error => e
    Rails.logger.info("Image download failed for #{url}: #{e.message}")
    nil
  end

  def sync_pending_categories
    return if @pending_category_names.nil?

    self.categories = @pending_category_names.map { |name| Category.find_or_create_by_name(name) }
    @pending_category_names = nil
  end
end

module ItemsHelper
  FILTER_KEYS = [ :search, :item_type, :stock_status, :category_match, :sort ].freeze

  def current_filters
    params.slice(*FILTER_KEYS, :category_ids)
          .permit(*FILTER_KEYS, category_ids: []).to_h.symbolize_keys
  end

  def filter_url(overrides = {})
    items_path(current_filters.merge(overrides).compact_blank)
  end

  def filters_active?
    current_filters.except(:category_match, :sort).any? { |_key, value| value.present? }
  end

  THUMBNAIL_LIMIT = [ 320, 320 ].freeze
  DETAIL_LIMIT = [ 800, 800 ].freeze

  def optimized_item_image(item, options = {})
    return unless item.image.attached?

    image_tag item.image.variant(resize_to_limit: DETAIL_LIMIT, format: :webp),
      { loading: "lazy", decoding: "async", class: "item-image" }.merge(options)
  end

  ICON_PATHS = {
    "Alcohol" => "M10 2h4v6l3 4v10H7V12l3-4z M10 5h4 M7 14h10 M7 19h10",
    "Liqueur" => "M2 4h20L12 14z M7 9h10 M12 14v7 M7 21h10",
    "Juice" => "M5 7h14l-2 15H7z M6 12h12 M12 12l3-10h4",
    "Syrup" => "M8 2h8v4H8z M9 6v3l-3 3v10h12V12l-3-3V6 M6 14h12 M6 19h12",
    "Ingredient" => "M4 20L16 8 M6 18C1 5 13 6 20 3c0 9-2 19-14 15z",
    "Other" => "M3 7l9-5 9 5v10l-9 5-9-5z M3 7l9 5 9-5 M12 12v10"
  }.freeze

  def item_icon(item)
    tag.svg(class: "item-icon", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
            "stroke-width": 1.5, "stroke-linejoin": "round", aria: { hidden: true }) do
      tag.path(d: ICON_PATHS.fetch(item.item_type, ICON_PATHS["Other"]))
    end
  end

  def item_thumbnail(item, options = {})
    content_tag :div, class: "item-thumbnail d-flex align-items-center justify-content-center" do
      if item.image.attached?
        image_tag item.image.variant(resize_to_limit: THUMBNAIL_LIMIT, format: :webp),
          options.merge(class: "w-100 h-100", style: "object-fit: contain;", loading: "lazy", decoding: "async")
      else
        item_icon(item)
      end
    end
  end
end

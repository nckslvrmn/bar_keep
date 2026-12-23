module Inventory
  private

  def visible_items
    current_user.guest? ? Item.all : current_user.items
  end

  def load_inventory(count_only: false)
    category_ids = Array(params[:category_ids]).map(&:to_i).select(&:positive?).uniq
    matches = visible_items.by_categories(category_ids, match_all: params[:category_match] == "all")
                           .by_type(params[:item_type]).search(params[:search])

    @out_count = matches.out_of_stock.count
    return if count_only

    @items = matches.by_stock_status(params[:stock_status]).sorted_by(params[:sort])
                    .includes(:categories, :user, image_attachment: :blob)
    load_categories
    @category_counts = @items.flat_map(&:category_ids).tally
  end

  def load_categories
    @categories = Category.all.order(:name)
  end

  def restrict_guest_access
    if current_user.guest?
      redirect_to items_path, alert: "Guest accounts have read-only access."
    end
  end
end

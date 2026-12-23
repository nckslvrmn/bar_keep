class ItemsController < ApplicationController
  include Inventory

  before_action :set_item, only: [ :show, :edit, :update, :destroy ]
  before_action :load_categories, only: [ :new, :edit, :create, :update ]
  before_action :restrict_guest_access, only: [ :new, :create, :edit, :update, :destroy, :image_search ]

  def index
    load_inventory
  end

  def show
    @metadata = @item.metadata_hash
  end

  def new
    @item = current_user.items.build
    @item.quantity = 1
    @item.low_stock_threshold = 0
    @metadata = {}
  end

  def create
    @item = current_user.items.build(item_params)

    if @item.save
      @item.update_metadata(params[:metadata]) if params[:metadata].present?
      if params[:add_another]
        redirect_to new_item_path, status: :see_other, notice: "#{@item.name} added."
      else
        redirect_to @item, notice: "Item was successfully created."
      end
    else
      @metadata = submitted_metadata
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @metadata = @item.metadata_hash
  end

  def update
    if @item.update(item_params)
      Category.delete_orphaned
      @item.update_metadata(params[:metadata]) if params[:metadata].present?
      redirect_to @item, notice: "Item was successfully updated."
    else
      @metadata = submitted_metadata
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @item.destroy
    Category.delete_orphaned
    redirect_to items_url, notice: "Item was successfully destroyed."
  end

  def image_search
    return head :not_found unless BraveImageSearch.enabled?

    render json: BraveImageSearch.search(params.expect(:q))
  rescue BraveImageSearch::Error => e
    Rails.logger.warn("Brave image search failed: #{e.message}")
    render json: { error: "Image search failed." }, status: :bad_gateway
  end

  private

  def set_item
    @item = visible_items.find(params[:id])
  end

  def submitted_metadata
    params.fetch(:metadata, {}).to_unsafe_h.transform_values(&:to_s).compact_blank
  end

  def item_params
    params.expect(item: [ :name, :quantity, :low_stock_threshold, :item_type, :image, :remove_image, :category_names, image_urls: [] ])
  end
end

class Items::QuantitiesController < ApplicationController
  include Inventory

  before_action :restrict_guest_access

  def update
    @item = current_user.items.find(params[:item_id])
    @previous_quantity = @item.change_quantity!(**quantity_params)

    respond_to do |format|
      format.html { redirect_back fallback_location: items_path, status: :see_other }
      format.turbo_stream do
        if params[:origin] == "inventory"
          # The item may move in a sorted list or cross a stock filter.
          @refresh_results = params[:stock_status].present? || %w[quantity recent restock].include?(params[:sort])
          load_inventory(count_only: !@refresh_results)
        end
      end
    end
  end

  private

  def quantity_params
    if params.key?(:delta) == params.key?(:quantity)
      raise ActionController::BadRequest, "Provide either delta or quantity"
    end

    key = params.key?(:delta) ? :delta : :quantity
    values = { key => Integer(params.expect(key).to_s, 10) }
    values[:expected_quantity] = Integer(params.expect(:expected_quantity).to_s, 10) if params.key?(:expected_quantity)
    values
  rescue ArgumentError
    raise ActionController::BadRequest, "Quantities must be integers"
  end
end

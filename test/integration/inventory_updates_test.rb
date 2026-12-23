require "test_helper"

class InventoryUpdatesTest < ActionDispatch::IntegrationTest
  setup do
    login_as users(:regular)
    @gin = items(:out_of_stock_gin)
    @headers = { "Accept" => "text/vnd.turbo-stream.html" }
  end

  test "quick entry starts fresh with only the owner's matches" do
    post items_path, params: { item: { name: "Lime", quantity: 2, item_type: "Ingredient" }, add_another: "1" }
    assert_redirected_to new_item_path
    follow_redirect!
    assert_select "#item_name[autofocus]"
    assert_select "#item_quantity[value='1']"
    assert_select "details:not([open]) #item_category_names"
    matches = JSON.parse(css_select("[data-matches-items-value]").first["data-matches-items-value"])
    assert_includes matches.pluck("name"), "Lime"
    assert_not_includes matches.pluck("name"), items(:admin_item).name
  end

  test "restocking updates just the row and shortcut on the default list" do
    patch item_quantity_path(@gin, origin: "inventory", search: "gin"), params: { delta: 1 }, headers: @headers
    assert_response :success
    assert_select "turbo-stream[target='item_row_#{@gin.id}'] .low-stock"
    assert_select "turbo-stream[target='out-count'] template", text: "0"
    assert_select "turbo-stream[target='quantity-feedback'] form[action*='search=gin']" do
      assert_select "input[name=quantity][value='0']"
      assert_select "input[name=expected_quantity][value='1']"
    end
  end

  test "filtered restock removes a row and undo restores it" do
    context = { origin: "inventory", stock_status: "out_of_stock", sort: "restock" }
    patch item_quantity_path(@gin, context), params: { delta: 1 }, headers: @headers
    assert_select "turbo-stream[target='inventory-results'] .item-row", false
    assert_select "turbo-stream[target='result-count'] template", text: "0 items found"
    patch item_quantity_path(@gin, context), params: { quantity: 0, expected_quantity: 1 }, headers: @headers
    assert_select "turbo-stream[target='inventory-results'] .item-row", count: 1
    assert_select "turbo-stream[target='quantity-feedback'] button", false
  end

  test "undo leaves a newer count intact" do
    @gin.update!(quantity: 3)
    patch item_quantity_path(@gin, origin: "detail"), params: { quantity: 0, expected_quantity: 1 }, headers: @headers
    assert_equal 3, @gin.reload.quantity
    assert_select "turbo-stream[target='quantity-feedback']", text: /changed since then/
    assert_select "turbo-stream[target='stock-status'] .badge", text: "In Stock"
  end
end

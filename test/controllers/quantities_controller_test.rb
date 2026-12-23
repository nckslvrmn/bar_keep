require "test_helper"

class QuantitiesControllerTest < ActionDispatch::IntegrationTest
  setup do
    login_as users(:regular)
  end

  test "increment quantity" do
    item = items(:bourbon)
    original = item.quantity
    patch item_quantity_path(item), params: { delta: 2 }
    assert_equal original + 2, item.reload.quantity
  end

  test "decrement quantity" do
    item = items(:bourbon)
    original = item.quantity
    patch item_quantity_path(item), params: { delta: -1 }
    assert_equal original - 1, item.reload.quantity
  end

  test "quantity sets an absolute value" do
    item = items(:bourbon)
    patch item_quantity_path(item), params: { quantity: 24 }
    assert_equal 24, item.reload.quantity
  end

  test "quantity clamps out of range values" do
    item = items(:bourbon)

    patch item_quantity_path(item), params: { quantity: -5 }
    assert_equal 0, item.reload.quantity

    patch item_quantity_path(item), params: { quantity: 999_999 }
    assert_equal Item::MAX_QUANTITY, item.reload.quantity
  end

  test "quantity changes redirect back to the referring page" do
    item = items(:bourbon)
    referer = items_path(sort: "quantity")

    patch item_quantity_path(item), params: { quantity: 7 }, headers: { "Referer" => referer }
    assert_redirected_to referer
    assert_response :see_other

    patch item_quantity_path(item), params: { delta: 1 }, headers: { "Referer" => referer }
    assert_redirected_to referer

    patch item_quantity_path(item), params: { delta: -1 }, headers: { "Referer" => referer }
    assert_redirected_to referer
  end

  test "invalid or ambiguous changes leave the quantity intact" do
    item = items(:bourbon)
    assert_no_changes -> { item.reload.quantity } do
      [ {}, { delta: 1, quantity: 0 }, { quantity: "oops" }, { delta: [ 1 ] } ].each do |values|
        patch item_quantity_path(item), params: values
        assert_response :bad_request
      end
    end
  end

  test "another owner's inventory cannot be adjusted" do
    patch item_quantity_path(items(:admin_item)), params: { delta: 1 }
    assert_response :not_found
  end
end

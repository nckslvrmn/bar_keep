require "test_helper"

class GuestAccessTest < ActionDispatch::IntegrationTest
  setup do
    login_as users(:guest)
  end

  test "guest can view all items" do
    get items_path
    assert_response :success
    # Guest sees all users' items
    assert_match "Buffalo Trace", response.body
    assert_match "Admin Whiskey", response.body
  end

  test "guest can view item details" do
    get item_path(items(:bourbon))
    assert_response :success
  end

  test "guest cannot create items" do
    get new_item_path
    assert_redirected_to items_path
    assert_match "read-only", flash[:alert]
  end

  test "guest cannot search for images" do
    with_brave_api_key do
      get image_search_items_path, params: { q: "Buffalo Trace" }
    end
    assert_redirected_to items_path
  end

  test "guest is told why they were turned away" do
    get new_item_path
    follow_redirect!
    assert_match "read-only", response.body
  end

  test "guest cannot edit items" do
    get edit_item_path(items(:bourbon))
    assert_redirected_to items_path
  end

  test "guest cannot delete items" do
    assert_no_difference "Item.count" do
      delete item_path(items(:bourbon))
    end
    assert_redirected_to items_path
  end

  test "guest cannot set a quantity directly" do
    original = items(:bourbon).quantity
    patch item_quantity_path(items(:bourbon)), params: { quantity: 99 }
    assert_equal original, items(:bourbon).reload.quantity
    assert_redirected_to items_path
  end

  test "guest sees quantities as plain text" do
    get items_path
    assert_select "input.quantity-input", false
    assert_select ".quantity-value"
  end

  test "guest cannot increment quantity" do
    original = items(:bourbon).quantity
    patch item_quantity_path(items(:bourbon)), params: { delta: 1 }
    assert_equal original, items(:bourbon).reload.quantity
  end

  test "guest cannot access admin panel" do
    get admin_users_path
    assert_redirected_to root_path
  end
end

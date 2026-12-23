require "test_helper"

class BackupsTest < ActionDispatch::IntegrationTest
  setup do
    @directory = Pathname(Dir.mktmpdir)
    @original = Backup.method(:directory)
    dir = @directory
    Backup.define_singleton_method(:directory) { dir }
    @confirmation = { current_password: "password123", confirm: "1" }
  end

  teardown do
    Backup.define_singleton_method(:directory, @original)
    FileUtils.remove_entry(@directory)
  end

  test "admin downloads, browses and restores a saved backup" do
    login_as users(:admin)
    post admin_backups_path
    assert_response :success
    assert_equal "application/zip", response.media_type
    assert_includes response.headers["Cache-Control"], "no-store"
    zip = response.body
    assert zip.start_with?("PK")
    path = Backup.archives.first
    id = path.basename(".zip").to_s

    get edit_user_path
    assert_select "details:not([open]) form[action=?]", restore_admin_backups_path
    assert_select "a[href=?]", admin_backup_path(id)
    get admin_backup_path(id)
    assert_equal zip, response.body

    items(:bourbon).update!(quantity: 55)
    post restore_admin_backups_path, params: @confirmation.merge(saved_archive: id)
    assert_redirected_to login_path
    assert_equal 3, items(:bourbon).reload.quantity
    assert_empty Session.all
    get root_path
    assert_redirected_to login_path
  end

  test "initial setup offers an authenticated upload restore alongside adding the first item" do
    login_as users(:admin)
    path = Backup.create
    Item.destroy_all
    User.where.not(id: users(:admin).id).destroy_all
    get root_path
    assert_select "a", text: "Add your first item"
    assert_select "form[action=?] input[type=file]", restore_admin_backups_path
    upload = Rack::Test::UploadedFile.new(path.to_s, "application/zip")
    post restore_admin_backups_path, params: @confirmation.merge(archive: upload)
    assert_redirected_to login_path
    assert_equal 4, Item.count
    login_as users(:admin)
    get root_path
    assert_select "form[action=?]", restore_admin_backups_path, count: 0
  end

  test "anonymous, guest and regular users cannot use backup actions" do
    path = Backup.create
    [ nil, users(:guest), users(:regular) ].each do |user|
      login_as user if user
      get edit_user_path
      assert_select "form[action=?]", restore_admin_backups_path, count: 0
      post admin_backups_path
      assert_redirected_to(user ? root_path : login_path)
      get admin_backup_path(path.basename(".zip"))
      assert_redirected_to(user ? root_path : login_path)
      post restore_admin_backups_path, params: @confirmation.merge(saved_archive: path.basename(".zip").to_s)
      assert_redirected_to(user ? root_path : login_path)
      delete logout_path if user
    end
    assert_equal [ path ], Backup.archives
  end

  test "restore requires current credentials and explicit confirmation" do
    login_as users(:admin)
    id = Backup.create.basename(".zip").to_s
    [ { confirm: "0" }, { current_password: "wrong" } ].each do |params|
      post restore_admin_backups_path, params: @confirmation.merge(saved_archive: id).merge(params)
      assert_redirected_to edit_user_path(backups: "open")
      assert_match "Confirm", flash[:alert]
    end
    assert_equal 1, Backup.archives.size
  end
end

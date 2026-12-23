require "test_helper"

class BackupTest < ActiveSupport::TestCase
  def with_backups(&block)
    Dir.mktmpdir do |dir|
      stub_class_method(Backup, :directory, -> { Pathname(dir) }, &block)
    end
  end

  test "restores the database, relationships and image bytes without old sessions" do
    with_backups do
      item = items(:bourbon)
      item.categories = [ categories(:spirits) ]
      bytes = Rails.public_path.join("icon.png").binread
      item.image.attach(io: StringIO.new(bytes), filename: "bottle.png", content_type: "image/png")
      key = item.image.key
      path = Backup.create
      assert_equal [ Backup::DATABASE, "images/#{key}" ], Zip::File.open(path.to_s) { |zip| zip.map(&:name).sort }
      item.update!(quantity: 40, categories: [])
      item.update_metadata({})
      ActiveStorage::Blob.service.delete(key)
      assert_raises(Backup::Error) { Backup.create }
      assert_equal [ path ], Backup.archives
      Backup::Restore.new(path).call

      assert_equal 3, item.reload.quantity
      assert_equal "Total Wine", item.metadata_hash["purchase_location"]
      assert_equal "Spirits", item.category_names
      assert_equal bytes, item.image.download
      assert_not_equal key, item.image.key
      assert_empty Session.all
      assert users(:admin).reload.authenticate("password123")

      recovery = Backup.archives.first
      assert_match(/recovery/, recovery.basename.to_s)
      Backup::Restore.new(recovery).call
      assert_equal 40, item.reload.quantity
      assert_not item.image.attached?
    end
  end

  test "creates a single daily snapshot and rotates only its own archives" do
    with_backups do
      manual = Backup.create
      8.times do |day|
        travel_to(Time.utc(2026, 1, day + 1)) do
          assert_equal Backup.create(:daily), Backup.create(:daily)
        end
      end
      assert_equal 8, Backup.archives.size
      assert manual.file?
      assert_empty Backup.directory.glob("*20260101*daily.zip")
    end
  end

  test "rejects a damaged image and keeps the original image and inventory" do
    with_backups do
      item = items(:bourbon)
      original = Rails.public_path.join("icon.png").binread
      item.image.attach(io: StringIO.new(original), filename: "bottle.png", content_type: "image/png")
      path = Backup.create
      Zip::File.open(path.to_s) do |zip|
        zip.get_output_stream("images/#{item.image.key}") { |io| io.write("X" * original.bytesize) }
      end
      item.update!(quantity: 45)
      assert_raises(Backup::Error) { Backup::Restore.new(path).call }
      assert_equal 45, item.reload.quantity
      assert_equal original, item.image.download
      assert_equal [ path ], Backup.archives
      item.image.purge
    end
  end

  test "a database failure during import rolls back the replacement" do
    with_backups do
      path = Backup.create
      items(:bourbon).update!(quantity: 50)
      ApplicationRecord.connection_pool.with_connection do |connection|
        connection.execute("CREATE TEMP TRIGGER stop_restore BEFORE INSERT ON items BEGIN SELECT RAISE(ABORT, 'stop'); END")
        assert_raises(Backup::Error) { Backup::Restore.new(path).call }
        assert_equal 50, items(:bourbon).reload.quantity
        assert Session.exists?
      ensure
        connection.execute("DROP TRIGGER IF EXISTS stop_restore")
      end
    end
  end

  test "accepts matching schemas with a different physical column order" do
    with_backups do
      item = items(:bourbon)
      item.categories = [ categories(:spirits) ]
      path = Backup.create
      database = Backup.directory.join("reordered.sqlite3")
      Zip::File.open(path.to_s) do |zip|
        database.binwrite(zip.read(Backup::DATABASE))
        SQLite3::Database.open(database.to_s) do |db|
          db.execute_batch(<<~SQL)
            ALTER TABLE categories_items RENAME TO original;
            CREATE TABLE categories_items AS SELECT item_id, category_id FROM original;
            DROP TABLE original;
          SQL
        end
        zip.get_output_stream(Backup::DATABASE) { |io| io.write(database.binread) }
      end
      item.categories.clear
      Backup::Restore.new(path).call
      assert_equal "Spirits", item.reload.category_names
    end
  end

  test "rejects an unrelated zip before changing anything" do
    with_backups do
      path = Backup.directory.join("bad.zip")
      Zip::OutputStream.open(path.to_s) { |zip| zip.put_next_entry("other") }
      assert_raises(Backup::Error) { Backup::Restore.new(path).call }
      assert_equal 3, items(:bourbon).reload.quantity
      assert_empty Backup.archives
    end
  end
end

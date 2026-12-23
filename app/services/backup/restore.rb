class Backup::Restore
  # Import data only. Never replace an open SQLite file or execute the uploaded schema.
  TABLES = %w[users categories items categories_items item_metadata active_storage_blobs active_storage_attachments].freeze
  INVALID = "Invalid or incompatible Bar Keep backup. Check the file and app version."

  def initialize(path)
    @path = path
    @keys = {}
    @service = ActiveStorage::Blob.service
  end

  def call
    raise Backup::Error, INVALID if File.size(@path) > Backup::MAX_BYTES + 16.megabytes

    Dir.mktmpdir("bar-keep-restore") do |dir|
      Zip::File.open(@path) do |zip|
        database = File.join(dir, Backup::DATABASE)
        extract(zip.find_entry(Backup::DATABASE), database, Backup::MAX_DATABASE)
        SQLite3::Database.open(database, readonly: true) do |source|
          source.execute("PRAGMA trusted_schema = OFF")
          ApplicationRecord.connection_pool.with_connection do |connection|
            validate!(source, connection)
            stage_images(zip, source, dir)
            replace_data(source, connection)
          end
        end
      end
    end
  rescue SQLite3::Exception, Zip::Error, Zlib::Error, EOFError, ActiveStorage::IntegrityError => e
    Rails.logger.warn("Restore rejected: #{e.class}")
    raise Backup::Error, INVALID
  ensure
    @keys.each_value { |key| @service.delete(key) } unless @restored
  end

  private

  def validate!(source, connection)
    raise Backup::Error, INVALID unless source.get_first_value("PRAGMA quick_check") == "ok"
    raise Backup::Error, INVALID unless source.execute("PRAGMA foreign_key_check").empty?
    tables = source.execute("PRAGMA table_list").select { |row| row[2] == "table" }.map(&:second)
    raise Backup::Error, INVALID unless (TABLES - tables).empty?

    TABLES.each do |name|
      columns = source.execute("PRAGMA table_info(#{name})").map(&:second)
      raise Backup::Error, INVALID unless columns.sort == connection.columns(name).map(&:name).sort
    end

    raise Backup::Error, INVALID unless source.get_first_value(<<~SQL)
      SELECT 1 FROM users WHERE is_admin = 1 AND is_guest = 0 AND username != '' AND password_digest != ''
    SQL
    raise Backup::Error, INVALID if source.get_first_value(<<~SQL)
      SELECT 1 FROM active_storage_attachments a LEFT JOIN items i ON i.id = a.record_id
      WHERE a.record_type != 'Item' OR a.name != 'image' OR i.id IS NULL
    SQL
  end

  def stage_images(zip, source, dir)
    blobs = source.execute("SELECT key, byte_size, checksum FROM active_storage_blobs")
    raise Backup::Error, INVALID unless zip.size == blobs.size + 1 && zip.sum(&:size) <= Backup::MAX_BYTES

    blobs.each do |key, bytes, checksum|
      raise Backup::Error, INVALID unless key.is_a?(String) && key.match?(/\A[a-zA-Z0-9_-]+\z/) && checksum.present?
      entry = zip.find_entry("images/#{key}")
      raise Backup::Error, INVALID unless entry&.size == bytes

      # Use a fixed temporary filename and fresh storage keys, never paths from the ZIP.
      path = File.join(dir, "image")
      extract(entry, path, bytes)
      @keys[key] = ActiveStorage::Blob.generate_unique_secure_token
      File.open(path, "rb") { |io| @service.upload(@keys[key], io, checksum: checksum) }
    end
  end

  def extract(entry, path, limit)
    raise Backup::Error, INVALID unless entry&.file? && entry.size <= limit

    crc = 0
    File.open(path, "wb") do |file|
      entry.get_input_stream do |input|
        while (chunk = input.read(64.kilobytes))
          raise Backup::Error, INVALID if file.pos + chunk.bytesize > entry.size
          crc = Zlib.crc32(chunk, crc)
          file.write(chunk)
        end
      end
      raise Backup::Error, INVALID unless file.pos == entry.size && crc == entry.crc
    end
  end

  def replace_data(source, connection)
    old_keys = connection.transaction(requires_new: true) do
      replaced = ActiveStorage::Blob.pluck(:key)
      Backup.create(:recovery)
      connection.execute("DELETE FROM sessions")
      connection.execute("DELETE FROM active_storage_variant_records")
      TABLES.reverse_each { |name| connection.execute("DELETE FROM #{name}") }

      TABLES.each { |name| import_table(source, connection, name) }
      replaced
    end
    @restored = true
    ActiveRecord.after_all_transactions_commit do
      old_keys.each { |key| @service.delete(key) }
    rescue SystemCallError => e
      Rails.logger.warn("Could not remove a superseded image: #{e.class}")
    end
  end

  def import_table(source, connection, name)
    columns = connection.columns(name).map(&:name)
    fields = columns.map { |column| connection.quote_column_name(column) }.join(", ")
    placeholders = ([ "?" ] * columns.size).join(", ")
    connection.raw_connection.prepare("INSERT INTO #{name} (#{fields}) VALUES (#{placeholders})") do |statement|
      source.execute("SELECT #{fields} FROM #{name}") do |row|
        if name == "active_storage_blobs"
          row = row.dup
          row[columns.index("key")] = @keys.fetch(row[columns.index("key")])
          row[columns.index("service_name")] = @service.name.to_s
        end
        statement.execute!(row)
      end
    end
  end
end

require "tmpdir"

class Backup
  class Error < StandardError; end

  DATABASE = "bar-keep.sqlite3"
  MAX_DATABASE = 128.megabytes
  MAX_BYTES = 2.gigabytes
  RETENTION = { daily: 7, manual: 7, recovery: 3 }.freeze

  def self.directory
    default = Rails.env.production? ? "storage/backups" : "tmp/backups/#{Rails.env}"
    Rails.root.join(ENV["BACKUP_DIR"].presence || default)
  end

  def self.archives
    directory.glob("bar-keep-*.zip").select do |path|
      path.file? && !path.symlink? && path.basename.to_s.match?(/\Abar-keep-\d{8}T\d{12}Z-(daily|manual|recovery)\.zip\z/)
    end.sort.reverse
  end

  def self.create(kind = :manual)
    limit = RETENTION.fetch(kind)
    directory.mkpath
    File.open(directory.join(".lock"), "w", 0600) do |lock|
      lock.flock(File::LOCK_EX)
      now = Time.now.utc
      previous = archives.select { |path| path.basename.to_s.end_with?("-#{kind}.zip") }
      if kind == :daily && previous.first&.basename.to_s.start_with?(now.strftime("bar-keep-%Y%m%d"))
        return previous.first
      end

      archive = directory.join(now.strftime("bar-keep-%Y%m%dT%H%M%S%6NZ-#{kind}.zip"))
      Dir.mktmpdir("snapshot-", directory) do |dir|
        temporary = File.join(dir, "backup.zip")
        new.write(temporary, File.join(dir, DATABASE), recovery: kind == :recovery)
        File.chmod(0600, temporary)
        File.rename(temporary, archive)
      end
      previous.drop(limit - 1).each(&:delete)
      archive
    end
  end

  def write(path, database, recovery:)
    # SQLite serializes a consistent snapshot, including committed WAL pages.
    ApplicationRecord.connection_pool.with_connection do |connection|
      File.binwrite(database, connection.raw_connection.serialize)
    end

    Zip::OutputStream.open(path) do |zip|
      SQLite3::Database.open(database) do |db|
        db.execute_batch(<<~SQL)
          PRAGMA journal_mode = DELETE;
          DELETE FROM sessions;
          DELETE FROM active_storage_variant_records;
          DELETE FROM active_storage_attachments WHERE record_type != 'Item' OR name != 'image';
          DELETE FROM active_storage_blobs WHERE id NOT IN (SELECT blob_id FROM active_storage_attachments);
        SQL
        image_bytes = write_images(zip, db, recovery)
        db.execute("VACUUM")
        if File.size(database) > MAX_DATABASE || File.size(database) + image_bytes > MAX_BYTES
          raise Error, "Backup exceeds the supported size."
        end
      end
      zip.put_next_entry(DATABASE)
      IO.copy_stream(database, zip)
    end
  end

  private

  def write_images(zip, db, recovery)
    total = 0
    db.execute("SELECT id, key, byte_size, checksum FROM active_storage_blobs").each do |id, key, size, checksum|
      ActiveStorage::Blob.service.open(key, checksum: checksum) do |file|
        raise ActiveStorage::IntegrityError unless file.size == size
        total += size
        raise Error, "Backup exceeds the supported size." if total > MAX_BYTES
        zip.put_next_entry("images/#{key}")
        IO.copy_stream(file, zip)
      end
    rescue ActiveStorage::FileNotFoundError, ActiveStorage::IntegrityError
      raise Error, "An original image is missing or damaged." unless recovery

      # A lost image must not prevent restoring a good copy from a previous backup.
      Rails.logger.warn("Recovery snapshot omitted missing or damaged image #{id}")
      db.execute("DELETE FROM active_storage_attachments WHERE blob_id = ?", [ id ])
      db.execute("DELETE FROM active_storage_blobs WHERE id = ?", [ id ])
    end
    total
  end
end

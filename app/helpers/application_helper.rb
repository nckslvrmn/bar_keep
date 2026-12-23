module ApplicationHelper
  FLASH_ALERT_CLASSES = {
    "notice" => "alert-success",
    "success" => "alert-success",
    "alert" => "alert-danger",
    "error" => "alert-danger",
    "warning" => "alert-warning"
  }.freeze

  def backup_label(path)
    kind = path.basename(".zip").to_s.split("-").last.capitalize
    "#{kind} · #{path.mtime.utc.strftime("%Y-%m-%d %H:%M:%S UTC")}"
  end

  def flash_alert_class(type)
    FLASH_ALERT_CLASSES.fetch(type.to_s, "alert-info")
  end
end

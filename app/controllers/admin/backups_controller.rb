class Admin::BackupsController < ApplicationController
  before_action :require_admin
  before_action :no_store

  rescue_from Backup::Error do |error|
    redirect_to edit_user_path(backups: "open"), alert: error.message, status: :see_other
  end

  rescue_from SystemCallError, Zip::Error, SQLite3::Exception do |error|
    Rails.logger.error("Backup operation failed: #{error.class}")
    redirect_to edit_user_path(backups: "open"), alert: "Backup operation failed. Check storage and the server logs.", status: :see_other
  end

  def create
    download Backup.create
  end

  def show
    download saved_archive(params[:id])
  end

  def restore
    unless params[:confirm] == "1" && current_user.authenticate(params[:current_password].to_s)
      raise Backup::Error, "Confirm the restore and enter your current administrator password."
    end

    upload = params[:archive]
    saved = params[:saved_archive].presence
    if upload.is_a?(ActionDispatch::Http::UploadedFile) == saved.present?
      raise Backup::Error, "Choose one saved backup or upload one ZIP file."
    end

    Backup::Restore.new(saved ? saved_archive(saved) : upload.path).call
    reset_session
    redirect_to login_path, notice: "Backup restored. Sign in with an account from the backup.", status: :see_other
  end

  private

  def saved_archive(id)
    Backup.archives.find { |path| path.basename(".zip").to_s == id } ||
      raise(Backup::Error, "That backup is no longer available.")
  end

  def download(path)
    send_file path, type: "application/zip", disposition: "attachment"
  end
end

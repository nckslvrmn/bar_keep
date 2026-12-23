namespace :backups do
  desc "Create today's Bar Keep backup if it doesn't already exist"
  task daily: :environment do
    puts Backup.create(:daily)
  end
end

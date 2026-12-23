namespace :icons do
  desc "Generate PNG icons and favicon from public/icon.svg"
  task :generate do
    # Render the bundled SVG separately from Active Storage's restricted upload processors.
    ruby Rails.root.join("lib/tasks/generate_icons.rb").to_s, Rails.public_path.to_s
  end
end

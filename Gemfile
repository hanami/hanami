# frozen_string_literal: true

source "https://rubygems.org"
gemspec

unless ENV["CI"]
  gem "byebug", platforms: :mri
  gem "yard"
  gem "yard-junk"
end

if ENV["RACK_VERSION_CONSTRAINT"]
  gem "rack", ENV["RACK_VERSION_CONSTRAINT"]
end

gem "hanami-utils", "~> 2.3"
gem "hanami-db", "~> 2.3"
gem "hanami-router", "~> 2.3"
gem "hanami-controller", "~> 2.3"
gem "hanami-cli", "~> 2.3"
gem "hanami-view", "~> 2.3"
gem "hanami-assets", "~> 2.3"
gem "hanami-webconsole", "~> 2.3"

gem "hanami-devtools", github: "hanami/devtools", branch: "main"

# This is needed for settings specs to pass
gem "dry-types"

# For testing operation integrations
gem "dry-operation"

# For testing the DB layer
gem "sqlite3"

group :test do
  gem "capybara"
  gem "dotenv"
  gem "saharspec"
  gem "slim"
end

# hanami-view 2.3.1 does not support Tilt 2.9, which broke rendering of .html.erb templates. Remove
# this once hanami-view is released with the fix (hanami/hanami-view#284).
gem "tilt", "< 2.9"

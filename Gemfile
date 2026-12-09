source "https://rubygems.org"

gem "rails", "~> 8.1.3"
gem "sqlite3", ">= 2.1"
gem "puma", ">= 5.0"
gem "propshaft"
gem "bootsnap", require: false
gem "bcrypt", "~> 3.1"

# Tools for bin/ci only. The image skips the development group
# (BUNDLE_WITHOUT), so none of these ship.
group :development do
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
end

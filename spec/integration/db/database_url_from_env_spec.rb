# frozen_string_literal: true

# These specs cover how the :db provider uses database URLs from ENV vars. For the ENV var rules
# and URL formatting themselves, see the unit specs for Hanami::Providers::DB::EnvVars.
RSpec.describe "DB / Database URL from ENV components", :app_integration do
  subject(:database_urls) {
    Hanami.app.container.providers[:db].source.finalize_config.database_urls
  }

  before do
    @env = ENV.to_h
    allow(Hanami::Env).to receive(:loaded?).and_return(false)

    allow(Hanami).to receive(:bundled?).and_call_original
    allow(Hanami).to receive(:bundled?).with("pg").and_return(true)
    # The sqlite3 gem is not bundled on JRuby
    allow(Hanami).to receive(:bundled?).with("sqlite3").and_return(true)
  end

  after do
    ENV.replace(@env)
  end

  def with_app(provider_config: nil, &blk)
    with_tmp_directory(Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
          end
        end
      RUBY

      write "app/relations/.keep", ""
      write "config/providers/db.rb", provider_config if provider_config

      blk.call
    end
  end

  it "prefers a configured database_url over component ENV vars without a scheme" do
    provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :default do |gw|
          gw.database_url = "sqlite://db/configured.sqlite3"
        end
      end
    RUBY

    with_app(provider_config:) do
      ENV["DATABASE_HOST"] = "db.example.com"
      ENV["DATABASE_NAME"] = "other_tool_db"

      require "hanami/prepare"

      expect(database_urls).to eq(default: "sqlite://db/configured.sqlite3")
    end
  end

  it "prefers a configured database_url over DATABASE_URL and component ENV vars without a scheme" do
    provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :default do |gw|
          gw.database_url = "sqlite://db/configured.sqlite3"
        end
      end
    RUBY

    with_app(provider_config:) do
      ENV["DATABASE_URL"] = "sqlite://db/app.sqlite3"
      ENV["DATABASE_HOST"] = "db.example.com"
      ENV["DATABASE_NAME"] = "other_tool_db"

      require "hanami/prepare"

      expect(database_urls).to eq(default: "sqlite://db/configured.sqlite3")
    end
  end

  it "prefers a configured gateway database_url over gateway-suffixed component ENV vars without a scheme" do
    provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :extra do |gw|
          gw.database_url = "sqlite://db/extra.sqlite3"
        end
      end
    RUBY

    with_app(provider_config:) do
      ENV["DATABASE_URL"] = "sqlite://db/app.sqlite3"
      ENV["DATABASE_NAME__EXTRA"] = "other_tool_db"

      require "hanami/prepare"

      expect(database_urls).to eq(
        default: "sqlite://db/app.sqlite3",
        extra: "sqlite://db/extra.sqlite3"
      )
    end
  end

  it "does not add a default gateway from component ENV vars without a scheme when other gateways are configured" do
    provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :extra do |gw|
          gw.database_url = "sqlite://db/extra.sqlite3"
        end
      end
    RUBY

    with_app(provider_config:) do
      ENV["DATABASE_HOST"] = "db.example.com"
      ENV["DATABASE_NAME"] = "other_tool_db"

      require "hanami/prepare"

      expect(database_urls).to eq(extra: "sqlite://db/extra.sqlite3")
    end
  end

  it "does not build a configured gateway's URL from unsuffixed component ENV vars alone" do
    provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :extra do |gw|
          gw.adapter :sql
        end
      end
    RUBY

    with_app(provider_config:) do
      ENV["DATABASE_SCHEME"] = "sqlite"
      ENV["DATABASE_NAME"] = "db/app.sqlite3"

      require "hanami/prepare"

      expect { database_urls }.to raise_error(Hanami::ComponentLoadError, /database_url for gateway extra is required/)
    end
  end

  it "builds gateway URLs from component ENV vars with gateway name suffixes" do
    with_app do
      ENV["DATABASE_SCHEME"] = "postgres"
      ENV["DATABASE_HOST"] = "localhost"
      ENV["DATABASE_NAME"] = "app_development"
      ENV["DATABASE_HOST__EXTRA"] = "extra.example.com"
      ENV["DATABASE_NAME__EXTRA"] = "extra_development"

      require "hanami/prepare"

      expect(database_urls).to eq(
        default: "postgres://localhost/app_development",
        extra: "postgres://extra.example.com/extra_development"
      )
    end
  end

  it "builds slice gateway URLs from slice-prefixed, gateway-suffixed component ENV vars" do
    with_tmp_directory(Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
          end
        end
      RUBY

      write "app/relations/.keep", ""
      write "slices/admin/relations/.keep", ""

      ENV["DATABASE_SCHEME"] = "postgres"
      ENV["DATABASE_HOST"] = "app.example.com"
      ENV["ADMIN__DATABASE_HOST"] = "admin.example.com"
      ENV["ADMIN__DATABASE_NAME__SPECIAL"] = "admin_special_development"
      ENV["ADMIN__DATABASE_HOST__OTHER"] = "other.example.com"

      require "hanami/prepare"

      admin_database_urls =
        Admin::Slice.container.providers[:db].source.finalize_config.database_urls

      expect(database_urls).to eq(default: "postgres://app.example.com")
      expect(admin_database_urls).to eq(
        default: "postgres://admin.example.com",
        special: "postgres://admin.example.com/admin_special_development",
        other: "postgres://other.example.com"
      )
    end
  end

  it "raises an error naming the scheme ENV var when no scheme is given" do
    with_app do
      ENV["DATABASE_HOST"] = "localhost"
      ENV["DATABASE_NAME"] = "app_development"

      require "hanami/prepare"

      expect { database_urls }.to raise_error(Hanami::ComponentLoadError, /set DATABASE_SCHEME to your database URL scheme/)
    end
  end

  it "transforms the built URL in test mode" do
    with_app do
      ENV["HANAMI_ENV"] = "test"
      ENV["DATABASE_SCHEME"] = "sqlite"
      ENV["DATABASE_NAME"] = "db/app_development.sqlite3"

      require "hanami/prepare"

      expect(database_urls).to eq(default: "sqlite://db/app_test.sqlite3")
    end
  end
end

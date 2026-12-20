# frozen_string_literal: true

RSpec.describe "DB / Migrations table", :app_integration do
  before do
    @env = ENV.to_h
    allow(Hanami::Env).to receive(:loaded?).and_return(false)
  end

  after do
    ENV.replace(@env)
  end

  def migrations_tables(slice)
    slice.container.providers[:db].source.migrations_tables
  end

  before do
    with_tmp_directory(@dir = Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
            config.logger.stream = File::NULL
          end
        end
      RUBY

      write "config/db/.keep", ""
      write "slices/main/config/db/.keep", ""

      write_files if respond_to?(:write_files)

      # Main has no URL of its own, so it uses the app's
      ENV["DATABASE_URL"] = sqlite_database_url
      ENV["DATABASE_URL__EXTRA"] = sqlite_database_url

      require "hanami/prepare"
    end
  end

  it "defaults to schema_migrations for every gateway" do
    expect(migrations_tables(Hanami.app)).to eq(default: :schema_migrations, extra: :schema_migrations)
    expect(migrations_tables(Main::Slice)[:default]).to eq :schema_migrations
  end

  context "configured on the default adapter" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.adapter :sql do |a|
            a.migrations_table = :hanami_migrations
          end
        end
      RUBY
    end

    it "applies to every gateway" do
      expect(migrations_tables(Hanami.app)).to eq(default: :hanami_migrations, extra: :hanami_migrations)
    end

    it "is inherited by slices" do
      expect(migrations_tables(Main::Slice)[:default]).to eq :hanami_migrations
    end
  end

  context "configured on a single gateway" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.adapter :sql do |a|
            a.migrations_table = :hanami_migrations
          end

          config.gateway :extra do |gw|
            gw.adapter :sql do |a|
              a.migrations_table = :extra_migrations
            end
          end
        end
      RUBY
    end

    it "applies to that gateway only" do
      expect(migrations_tables(Hanami.app)).to eq(default: :hanami_migrations, extra: :extra_migrations)
    end
  end

  context "configured on a single gateway, with an unrelated default adapter config" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.adapter :sql do |a|
            a.extension :exclude_or_null
          end

          config.gateway :default do |gw|
            gw.adapter :sql do |a|
              a.migrations_table = :app_migrations
            end
          end
        end
      RUBY
    end

    it "is inherited by slices using the same gateway and database" do
      expect(migrations_tables(Main::Slice)[:default]).to eq :app_migrations
    end
  end

  context "configured on a gateway adapter that skips defaults" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.adapter :sql do |a|
            a.migrations_table = :hanami_migrations
          end

          config.gateway :default do |gw|
            gw.adapter :sql do |a|
              a.skip_defaults
            end
          end

          config.gateway :extra do |gw|
            gw.adapter :sql do |a|
              a.skip_defaults
              a.migrations_table = :extra_migrations
            end
          end
        end
      RUBY
    end

    it "uses the default adapter's table, unless the gateway sets its own" do
      expect(migrations_tables(Hanami.app)).to eq(default: :hanami_migrations, extra: :extra_migrations)
    end
  end

  context "configured in a slice" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.gateway :default do |gw|
            gw.adapter :sql do |a|
              a.migrations_table = :app_migrations
            end
          end
        end
      RUBY

      write "slices/main/config/providers/db.rb", <<~RUBY
        Main::Slice.configure_provider :db do
          config.adapter :sql do |a|
            a.migrations_table = :main_migrations
          end
        end
      RUBY
    end

    it "uses the slice's table, without changing the app's" do
      expect(migrations_tables(Main::Slice)[:default]).to eq :main_migrations
      expect(migrations_tables(Hanami.app)[:default]).to eq :app_migrations
    end
  end

  context "in a slice not configured from its parent" do
    def write_files
      write "config/providers/db.rb", <<~RUBY
        Hanami.app.configure_provider :db do
          config.adapter :sql do |a|
            a.migrations_table = :hanami_migrations
          end
        end
      RUBY

      write "config/slices/main.rb", <<~RUBY
        module Main
          class Slice < Hanami::Slice
            config.db.configure_from_parent = false
          end
        end
      RUBY

      ENV["MAIN__DATABASE_URL"] = sqlite_database_url
    end

    it "uses the default table" do
      expect(migrations_tables(Main::Slice)[:default]).to eq :schema_migrations
    end
  end
end

# frozen_string_literal: true

RSpec.describe "DB / Slice database URLs", :app_integration do
  before do
    @env = ENV.to_h
    allow(Hanami::Env).to receive(:loaded?).and_return(false)

    allow(Hanami).to receive(:bundled?).and_call_original
    allow(Hanami).to receive(:bundled?).with("pg").and_return(true)
    # The sqlite3 gem is not bundled on JRuby. These tests cover database URL logic for all Ruby
    # implementations, so skip past the gem check.
    allow(Hanami).to receive(:bundled?).with("sqlite3").and_return(true)
  end

  after do
    ENV.replace(@env)
  end

  def database_urls(slice)
    slice.container.providers[:db].source.database_urls
  end

  def with_app(app_provider_config: nil, main_slice_config: nil, main_provider_config: nil, &blk)
    with_tmp_directory(Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
          end
        end
      RUBY

      write "app/relations/.keep", ""
      write "config/providers/db.rb", app_provider_config if app_provider_config

      write "slices/main/relations/.keep", ""
      write "config/slices/main.rb", main_slice_config if main_slice_config
      write "slices/main/config/providers/db.rb", main_provider_config if main_provider_config

      blk.call
    end
  end

  let(:app_provider_config) {
    <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :default do |gw|
          gw.database_url = "sqlite://db/configured.sqlite3"
        end
      end
    RUBY
  }

  it "uses the parent's configured database_url when there are no ENV vars" do
    with_app(app_provider_config:) do
      require "hanami/prepare"

      expect(database_urls(Main::Slice)).to eq(default: "sqlite://db/configured.sqlite3")
    end
  end

  it "uses the parent's configured database_url over unprefixed ENV vars" do
    with_app(app_provider_config:) do
      ENV["DATABASE_URL"] = "sqlite://db/app.sqlite3"
      ENV["DATABASE_SCHEME"] = "postgres"
      ENV["DATABASE_NAME"] = "app"

      require "hanami/prepare"

      expect(database_urls(Main::Slice)).to eq(default: "sqlite://db/configured.sqlite3")
    end
  end

  it "prefers the slice's own ENV vars over the parent's database_url" do
    with_app(app_provider_config:) do
      ENV["MAIN__DATABASE_URL"] = "sqlite://db/main.sqlite3"

      require "hanami/prepare"

      expect(database_urls(Main::Slice)).to eq(default: "sqlite://db/main.sqlite3")
    end
  end

  context "with multiple parent gateways" do
    let(:app_provider_config) {
      <<~RUBY
        Hanami.app.configure_provider :db do
          config.gateway :default do |gw|
            gw.database_url = "sqlite://db/configured.sqlite3"
          end

          config.gateway :extra do |gw|
            gw.database_url = "sqlite://db/extra.sqlite3"
          end
        end
      RUBY
    }

    it "uses the parent's database_url for a non-default gateway configured in the slice" do
      main_provider_config = <<~RUBY
        Main::Slice.configure_provider :db do
          config.gateway :extra
        end
      RUBY

      with_app(app_provider_config:, main_provider_config:) do
        require "hanami/prepare"

        expect(database_urls(Main::Slice)).to eq(extra: "sqlite://db/extra.sqlite3")
      end
    end

    it "does not add the parent's other gateways to the slice" do
      with_app(app_provider_config:) do
        require "hanami/prepare"

        expect(database_urls(Main::Slice)).to eq(default: "sqlite://db/configured.sqlite3")
      end
    end
  end

  it "uses the parent's test database URL in test mode, without transforming it again" do
    app_provider_config = <<~RUBY
      Hanami.app.configure_provider :db do
        config.gateway :default do |gw|
          gw.database_url = "sqlite://db/development.sqlite3"
        end
      end
    RUBY

    with_app(app_provider_config:) do
      ENV["HANAMI_ENV"] = "test"

      require "hanami/prepare"

      expect(database_urls(Hanami.app)).to eq(default: "sqlite://db/test.sqlite3")
      expect(database_urls(Main::Slice)).to eq(default: "sqlite://db/test.sqlite3")
    end
  end

  it "uses the nearest parent's database_url in nested slices" do
    with_app do
      write "slices/main/slices/nested/relations/.keep", ""

      ENV["DATABASE_URL"] = "sqlite://db/app.sqlite3"
      ENV["MAIN__DATABASE_URL"] = "sqlite://db/main.sqlite3"

      require "hanami/prepare"

      expect(database_urls(Main::Nested::Slice)).to eq(default: "sqlite://db/main.sqlite3")
    end
  end

  it "does not use the parent's database_url with configure_from_parent disabled" do
    main_slice_config = <<~RUBY
      module Main
        class Slice < Hanami::Slice
          config.db.configure_from_parent = false
        end
      end
    RUBY

    with_app(app_provider_config:, main_slice_config:) do
      require "hanami/prepare"

      expect { database_urls(Main::Slice) }
        .to raise_error(Hanami::ComponentLoadError, /database_url for gateway default is required/)
    end
  end
end

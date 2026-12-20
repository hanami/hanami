# frozen_string_literal: true

require "dry/system"
require "hanami/providers/db"

RSpec.describe Hanami::Providers::DB::EnvVars do
  describe "#gateway_names" do
    it "includes gateways with complete URLs" do
      env = {"DATABASE_URL" => "sqlite://db/app.sqlite3", "DATABASE_URL__EXTRA" => "sqlite://db/extra.sqlite3"}

      expect(described_class.new(env:).gateway_names).to contain_exactly(:default, :extra)
    end

    it "includes gateways with gateway-suffixed component vars, even without a scheme" do
      env = {"DATABASE_NAME__EXTRA" => "extra"}

      expect(described_class.new(env:).gateway_names).to eq [:extra]
    end

    it "ignores empty vars" do
      env = {"DATABASE_URL__EXTRA" => "", "DATABASE_NAME__OTHER" => ""}

      expect(described_class.new(env:).gateway_names).to eq []
    end

    it "includes the default gateway for unsuffixed component vars with a scheme" do
      env = {"DATABASE_SCHEME" => "postgres", "DATABASE_HOST" => "localhost"}

      expect(described_class.new(env:).gateway_names).to eq [:default]
    end

    it "does not include the default gateway for unsuffixed component vars without a scheme" do
      env = {"DATABASE_HOST" => "localhost", "DATABASE_NAME" => "other_tool_db"}

      expect(described_class.new(env:).gateway_names).to eq []
    end

    it "uses only the slice-prefixed vars for gateway-suffixed vars" do
      env = {"DATABASE_NAME__APP_ONLY" => "x", "MAIN__DATABASE_NAME__EXTRA" => "extra"}

      expect(described_class.new(prefix: "MAIN__", env:).gateway_names).to eq [:extra]
    end
  end

  describe "#database_url" do
    it "prefers complete URLs over component vars" do
      env = {
        "DATABASE_URL" => "sqlite://db/app.sqlite3",
        "DATABASE_URL__EXTRA" => "sqlite://db/extra.sqlite3",
        "DATABASE_SCHEME" => "postgres",
        "DATABASE_NAME" => "app",
        "DATABASE_NAME__EXTRA" => "extra"
      }
      env_vars = described_class.new(env:)

      expect(env_vars.database_url(:default)).to eq "sqlite://db/app.sqlite3"
      expect(env_vars.database_url(:extra)).to eq "sqlite://db/extra.sqlite3"
    end

    it "ignores empty complete URLs" do
      env = {"MAIN__DATABASE_URL" => "", "DATABASE_URL" => "sqlite://db/app.sqlite3"}

      expect(described_class.new(prefix: "MAIN__", env:).database_url(:default)).to eq "sqlite://db/app.sqlite3"
    end

    it "builds a URL from component vars" do
      env = {"DATABASE_SCHEME" => "postgres", "DATABASE_USER" => "hanami", "DATABASE_NAME" => "app"}

      expect(described_class.new(env:).database_url(:default)).to eq "postgres://hanami@localhost/app"
    end

    it "takes each component from the most specific var giving it" do
      env = {
        "DATABASE_SCHEME" => "postgres",
        "MAIN__DATABASE_PORT__EXTRA" => "5433",
        "MAIN__DATABASE_NAME__EXTRA" => "main_extra",
        "MAIN__DATABASE_NAME" => "main",
        "DATABASE_NAME__EXTRA" => "extra",
        "DATABASE_NAME" => "app"
      }

      database_url = -> { described_class.new(prefix: "MAIN__", env:).database_url(:extra) }

      expect(database_url.()).to eq "postgres://localhost:5433/main_extra"
      env.delete("MAIN__DATABASE_NAME__EXTRA")
      expect(database_url.()).to eq "postgres://localhost:5433/main"
      env.delete("MAIN__DATABASE_NAME")
      expect(database_url.()).to eq "postgres://localhost:5433/extra"
      env.delete("DATABASE_NAME__EXTRA")
      expect(database_url.()).to eq "postgres://localhost:5433/app"
    end

    it "builds a gateway's URL from its own component vars, sharing the unsuffixed vars" do
      env = {"DATABASE_SCHEME" => "postgres", "DATABASE_HOST" => "db.example.com", "DATABASE_NAME__EXTRA" => "extra"}

      expect(described_class.new(env:).database_url(:extra)).to eq "postgres://db.example.com/extra"
    end

    it "builds the default gateway's URL from __DEFAULT component vars" do
      env = {"DATABASE_SCHEME__DEFAULT" => "postgres", "DATABASE_NAME__DEFAULT" => "app"}
      env_vars = described_class.new(env:)

      expect(env_vars.gateway_names).to eq [:default]
      expect(env_vars.database_url(:default)).to eq "postgres://localhost/app"
    end

    it "returns nil for a gateway without component vars of its own" do
      env = {"DATABASE_SCHEME" => "postgres", "DATABASE_NAME" => "app"}

      expect(described_class.new(env:).database_url(:extra)).to be_nil
    end

    it "returns nil when no vars are given" do
      expect(described_class.new(env: {}).database_url(:default)).to be_nil
    end

    it "raises an error naming the scheme var when component vars are given without a scheme" do
      env = {"MAIN__DATABASE_NAME__EXTRA" => "extra"}

      expect { described_class.new(prefix: "MAIN__", env:).database_url(:extra) }
        .to raise_error(Hanami::ComponentLoadError, /set MAIN__DATABASE_SCHEME__EXTRA \(or DATABASE_SCHEME\)/)
    end

    it "prefers a slice's own vars over unprefixed vars" do
      unprefixed = {"DATABASE_URL" => "sqlite://db/app.sqlite3", "DATABASE_SCHEME" => "postgres"}
      database_url = ->(env) { described_class.new(prefix: "MAIN__", env: unprefixed.merge(env)).database_url(:default) }

      expect(database_url.({"MAIN__DATABASE_URL" => "sqlite://db/main.sqlite3"})).to eq "sqlite://db/main.sqlite3"
      expect(database_url.({"MAIN__DATABASE_URL__DEFAULT" => "sqlite://db/main.sqlite3"})).to eq "sqlite://db/main.sqlite3"
      expect(database_url.({"MAIN__DATABASE_NAME" => "main"})).to eq "postgres://localhost/main"
    end

    it "uses unprefixed vars for a slice's default gateway" do
      env = {"DATABASE_URL__DEFAULT" => "sqlite://db/app.sqlite3"}
      expect(described_class.new(prefix: "MAIN__", env:).database_url(:default)).to eq "sqlite://db/app.sqlite3"

      env = {"DATABASE_SCHEME" => "postgres", "DATABASE_NAME" => "app"}
      expect(described_class.new(prefix: "MAIN__", env:).database_url(:default)).to eq "postgres://localhost/app"
    end

    it "does not use unprefixed vars for a slice's other gateways" do
      env = {"DATABASE_URL__EXTRA" => "sqlite://db/extra.sqlite3", "DATABASE_SCHEME" => "postgres", "DATABASE_NAME__EXTRA" => "extra"}

      expect(described_class.new(prefix: "MAIN__", env:).database_url(:extra)).to be_nil
    end

    context "with slice_only: true" do
      def database_url(env)
        described_class.new(prefix: "MAIN__", env:).database_url(:default, slice_only: true)
      end

      it "returns nil when only unprefixed vars are given" do
        expect(database_url({"DATABASE_URL" => "sqlite://db/app.sqlite3"})).to be_nil
        expect(database_url({"DATABASE_SCHEME" => "postgres", "DATABASE_NAME" => "app", "DATABASE_NAME__DEFAULT" => "app"})).to be_nil
      end

      it "builds a URL from the slice's own component vars, filling the rest from unprefixed vars" do
        env = {"DATABASE_SCHEME" => "postgres", "DATABASE_HOST" => "db.example.com", "MAIN__DATABASE_NAME__DEFAULT" => "main"}

        expect(database_url(env)).to eq "postgres://db.example.com/main"
      end
    end
  end
end

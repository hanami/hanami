# frozen_string_literal: true

require "dry/system"
require "hanami/providers/db"

RSpec.describe Hanami::Providers::DB::EnvVars::Components do
  describe "#url" do
    def url(**components) = described_class.new(**components).url

    it "builds a URL from all the components" do
      expect(url(scheme: "postgres", user: "hanami", password: "s3cret", host: "db.example.com", port: "5432", name: "app"))
        .to eq "postgres://hanami:s3cret@db.example.com:5432/app"
    end

    it "escapes the user, password and name" do
      expect(url(scheme: "postgres", user: "user@example.com", password: "p@ss word", name: "app/dev?"))
        .to eq "postgres://user%40example.com:p%40ss%20word@localhost/app/dev%3F"
    end

    it "defaults the host to localhost, leaving the port to the driver" do
      expect(url(scheme: "postgres", name: "app")).to eq "postgres://localhost/app"
    end

    it "omits the user, password and name when they are not given" do
      expect(url(scheme: "postgres", port: "5432")).to eq "postgres://localhost:5432"
    end

    it "omits the password when only the user is given" do
      expect(url(scheme: "postgres", user: "hanami")).to eq "postgres://hanami@localhost"
    end

    it "builds a SQLite URL from the name alone" do
      expect(url(scheme: "sqlite", user: "hanami", password: "s3cret", host: "db.example.com", port: "5432", name: "db/my app.sqlite3"))
        .to eq "sqlite://db/my%20app.sqlite3"
    end

    it "builds an absolute SQLite path" do
      expect(url(scheme: "sqlite", name: "/var/db/app.sqlite3")).to eq "sqlite:///var/db/app.sqlite3"
    end

    it "builds a JDBC URL, giving the user and password as query params" do
      expect(url(scheme: "jdbc:postgresql", user: "hanami", password: "p@ss word", host: "db.example.com", port: "5433", name: "app"))
        .to eq "jdbc:postgresql://db.example.com:5433/app?user=hanami&password=p%40ss+word"
    end

    it "builds a JDBC URL without query params when no user or password is given" do
      expect(url(scheme: "jdbc:postgresql", name: "app")).to eq "jdbc:postgresql://localhost/app"
    end

    it "builds a JDBC SQLite URL from the name alone" do
      expect(url(scheme: "jdbc:sqlite", host: "db.example.com", name: "/var/db/app.sqlite3"))
        .to eq "jdbc:sqlite:/var/db/app.sqlite3"
    end
  end

  describe "#empty?" do
    it "returns true when no components are given" do
      expect(described_class.new).to be_empty
      expect(described_class.new(host: "localhost")).not_to be_empty
    end
  end
end

# frozen_string_literal: true

require "hanami/config"

RSpec.describe Hanami::Config, "#reloader" do
  let(:config) { described_class.new(app_name: app_name, env: :development) }
  let(:app_name) { "MyApp::App" }

  subject(:reloader) { config.reloader }

  it "is a reloader configuration" do
    is_expected.to be_an_instance_of(Hanami::Config::Reloader)
  end

  it "can be finalized" do
    is_expected.to respond_to(:finalize!)
  end

  describe "#watch_dirs" do
    it "defaults to the directories Hanami loads code from" do
      expect(reloader.watch_dirs).to eq %w[app config lib slices]
    end

    it "can be added to" do
      reloader.watch_dirs += ["auth_app"]

      expect(reloader.watch_dirs).to eq %w[app config lib slices auth_app]
    end

    it "can be replaced" do
      reloader.watch_dirs = %w[app lib]

      expect(reloader.watch_dirs).to eq %w[app lib]
    end

    it "wraps a single directory in an array" do
      reloader.watch_dirs = "app"

      expect(reloader.watch_dirs).to eq ["app"]
    end

    it "does not share changes with other configs" do
      reloader.watch_dirs << "auth_app"
      other = described_class.new(app_name: app_name, env: :development)

      expect(other.reloader.watch_dirs).to eq %w[app config lib slices]
    end

    it "is copied when the config is duplicated" do
      reloader.watch_dirs += ["auth_app"]
      copy = config.dup
      copy.reloader.watch_dirs += ["other"]

      expect(config.reloader.watch_dirs).to eq %w[app config lib slices auth_app]
      expect(copy.reloader.watch_dirs).to eq %w[app config lib slices auth_app other]
    end
  end
end

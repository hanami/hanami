# frozen_string_literal: true

require "hanami/config"

RSpec.describe Hanami::Config, "#reloading" do
  let(:config) { described_class.new(app_name: app_name, env: env) }
  let(:app_name) { "MyApp::App" }
  let(:env) { :development }

  subject(:reloading) { config.reloading }

  it "is a reloading configuration" do
    is_expected.to be_an_instance_of(Hanami::Config::Reloading)
  end

  it "cannot be changed once finalized" do
    config.finalize!

    expect { reloading.enabled = false }.to raise_error(Dry::Configurable::FrozenConfigError)
    expect { reloading.watch_dirs = %w[app] }.to raise_error(Dry::Configurable::FrozenConfigError)
  end

  describe "#enabled" do
    it "defaults to true in development" do
      expect(reloading.enabled).to be true
    end

    context "in production" do
      let(:env) { :production }

      it "defaults to false" do
        expect(reloading.enabled).to be false
      end
    end

    context "in test" do
      let(:env) { :test }

      it "defaults to false" do
        expect(reloading.enabled).to be false
      end
    end

    it "is copied when the config is duplicated" do
      reloading.enabled = false
      copy = config.dup

      expect(copy.reloading.enabled).to be false
    end
  end

  describe "#enabled?" do
    it "returns the enabled setting" do
      expect(reloading.enabled?).to be true

      reloading.enabled = false

      expect(reloading.enabled?).to be false
    end
  end

  describe "#watch_dirs" do
    it "defaults to the directories Hanami loads code from" do
      expect(reloading.watch_dirs).to eq %w[app config lib slices]
    end

    it "can be added to" do
      reloading.watch_dirs += ["auth_app"]

      expect(reloading.watch_dirs).to eq %w[app config lib slices auth_app]
    end

    it "can be replaced" do
      reloading.watch_dirs = %w[app lib]

      expect(reloading.watch_dirs).to eq %w[app lib]
    end

    it "wraps a single directory in an array" do
      reloading.watch_dirs = "app"

      expect(reloading.watch_dirs).to eq ["app"]
    end

    it "does not share changes with other configs" do
      reloading.watch_dirs << "auth_app"
      other = described_class.new(app_name: app_name, env: env)

      expect(other.reloading.watch_dirs).to eq %w[app config lib slices]
    end

    it "is copied when the config is duplicated" do
      reloading.watch_dirs += ["auth_app"]
      copy = config.dup
      copy.reloading.watch_dirs += ["other"]

      expect(config.reloading.watch_dirs).to eq %w[app config lib slices auth_app]
      expect(copy.reloading.watch_dirs).to eq %w[app config lib slices auth_app other]
    end
  end
end

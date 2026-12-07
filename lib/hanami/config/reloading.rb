# frozen_string_literal: true

require "dry/configurable"

module Hanami
  class Config
    # Hanami code reloading config
    #
    # @since 3.1.0
    # @api public
    class Reloading
      include Dry::Configurable

      # @!attribute [rw] enabled
      #   Sets whether the app can be reloaded in place via `Hanami.app.reload`.
      #
      #   App-wide: slices copy their config from the app, but only the app's value is used. Must
      #   be set before the app is prepared.
      #
      #   Defaults to `true` in development mode, `false` in all others.
      #
      #   @example
      #     config.reloading.enabled = false
      #
      #   @return [Boolean]
      #
      #   @see Hanami::Slice::ClassMethods#reload
      #
      #   @api public
      #   @since 3.1.0
      setting :enabled, default: false

      # @!attribute [rw] watch_dirs
      #   Sets the directories to watch for changes. hanami-reloader reloads the app when a file in
      #   one of these directories changes.
      #
      #   Paths are relative to the app root. Absolute paths are also accepted.
      #
      #   Add a directory here when its code is loaded outside of Hanami's own autoloading, and is
      #   unloaded and loaded again when the app reloads, such as by a provider with its own
      #   Zeitwerk loader. Watching a directory does not by itself make its code reloadable.
      #
      #   App-wide: slices copy their config from the app, but only the app's value is used.
      #
      #   Defaults to `["app", "config", "lib", "slices"]`.
      #
      #   @example
      #     config.reloading.watch_dirs += ["auth_app"]
      #
      #   @return [Array<String, Pathname>]
      #
      #   @api public
      #   @since 3.1.0
      setting :watch_dirs, default: %w[app config lib slices], constructor: ->(dirs) { Array(dirs) }

      # @api private
      def initialize(env:)
        config.enabled = (env == :development)
      end

      # Returns true if the app can be reloaded in place.
      #
      # @return [Boolean]
      #
      # @see #enabled
      #
      # @api public
      # @since 3.1.0
      def enabled?
        config.enabled
      end

      private

      def method_missing(name, *args, &block)
        if config.respond_to?(name)
          config.public_send(name, *args, &block)
        else
          super
        end
      end

      def respond_to_missing?(name, _include_all = false)
        config.respond_to?(name) || super
      end
    end
  end
end

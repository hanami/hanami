# frozen_string_literal: true

require "dry/configurable"

module Hanami
  class Config
    # Hanami reloader config
    #
    # @since 3.1.0
    # @api public
    class Reloader
      include Dry::Configurable

      # @!attribute [rw] watch_dirs
      #   Sets the directories that hanami-reloader watches for changes. A change to a file in one
      #   of these directories reloads the app.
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
      #     config.reloader.watch_dirs += ["auth_app"]
      #
      #   @return [Array<String, Pathname>]
      #
      #   @api public
      #   @since 3.1.0
      setting :watch_dirs, default: %w[app config lib slices], constructor: ->(dirs) { Array(dirs) }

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

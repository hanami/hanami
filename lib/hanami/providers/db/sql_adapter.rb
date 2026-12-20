# frozen_string_literal: true

module Hanami
  module Providers
    class DB < Hanami::Provider::Source
      # @api public
      # @since 2.2.0
      class SQLAdapter < Adapter
        # @api public
        # @since 2.2.0
        setting :extensions, mutable: true

        # @api private
        setting :connect_sqls, mutable: true

        # @api private
        setting :migrations_table, default: :schema_migrations

        # @api public
        # @since 2.2.0
        def extension(*extensions)
          self.extensions.concat(extensions).uniq!
        end

        # @api public
        # @since 2.2.0
        def extensions
          config.extensions ||= []
        end

        # Returns the name of the table that records which migrations have run.
        #
        # Defaults to `:schema_migrations`.
        #
        # @return [Symbol, String, Sequel::SQL::QualifiedIdentifier]
        #
        # @see #migrations_table=
        #
        # @api public
        # @since 3.1.0
        def migrations_table
          config.migrations_table
        end

        # Sets the name of the table that records which migrations have run.
        #
        # Set this on the default SQL adapter to apply it to every SQL gateway. Set it on a
        # gateway's own adapter to apply it to that gateway only.
        #
        # A gateway adapter that calls {#skip_defaults} still uses the table set on the default
        # adapter.
        #
        # Give a schema-qualified table as `Sequel[:schema][:table]`.
        #
        # @example Set for every gateway
        #   config.adapter :sql do |a|
        #     a.migrations_table = :hanami_migrations
        #   end
        #
        # @example Set for one gateway
        #   config.gateway :legacy do |gw|
        #     gw.adapter :sql do |a|
        #       a.migrations_table = :hanami_migrations
        #     end
        #   end
        #
        # @param table [Symbol, String, Sequel::SQL::QualifiedIdentifier]
        #
        # @api public
        # @since 3.1.0
        def migrations_table=(table)
          config.migrations_table = table
        end

        # @api private
        def connect_sqls
          config.connect_sqls ||= []
        end

        # @api private
        def configure_from_adapter(other_adapter)
          super

          # As part of gateway configuration, every gateway will receive the "any adapter" here,
          # which is a plain `Adapter`, not an `SQLAdapter`. Its configuration will have been merged
          # by `super`, so no further work is required.
          return unless other_adapter.is_a?(self.class)

          # Copy this even when skipping defaults. Unlike plugins and extensions, a gateway cannot
          # work without a migrations table, so skipping it would silently fall back to
          # `schema_migrations` and point the gateway at the wrong table.
          unless config.configured?(:migrations_table)
            config.migrations_table = other_adapter.migrations_table
          end

          return if skip_defaults?

          extensions.concat(other_adapter.extensions).uniq! unless skip_defaults?(:extensions)
        end

        # @api private
        def configure_for_gateway(gateway)
          return if skip_defaults?

          configure_plugins
          configure_extensions(gateway.database_url)
          configure_connect_sqls(gateway)
        end

        # @api private
        private def configure_plugins
          return if skip_defaults?(:plugins)

          # Configure the plugin via a frozen proc, so it can be properly uniq'ed when configured
          # for multiple gateways. See `Hanami::Providers::DB::Config#each_plugin`.
          plugin(relations: :instrumentation, &INSTRUMENTATION_PLUGIN_CONFIG)

          plugin relations: :auto_restrictions
        end

        # @api private
        INSTRUMENTATION_PLUGIN_CONFIG = -> plugin {
          plugin.notifications = target["notifications"]
        }.freeze
        private_constant :INSTRUMENTATION_PLUGIN_CONFIG

        # @api private
        private def configure_extensions(database_url)
          return if skip_defaults?(:extensions)

          # Extensions for all SQL databases
          extension(
            :caller_logging,
            :error_sql,
            :sql_comments
          )

          # Extensions for specific databases
          if database_url.to_s.start_with?(%r{postgres(ql)*://})
            extension(
              :pg_array,
              :pg_enum,
              :pg_json,
              :pg_range
            )
          end
        end

        # @api private
        private def configure_connect_sqls(gateway)
          return if skip_defaults?(:connect_sqls)

          # Pragmas for SQLite databases, run on every new connection. Matches "sqlite://",
          # "sqlite:" and "jdbc:sqlite:" URLs.
          #
          # Read-only connections skip the pragmas that write to the database file. This currently
          # checks for `readonly: true` in `connection_options` only. It does not look for
          # `?readonly=true` in the database URL.
          if gateway.database_url.to_s.start_with?(/(jdbc:)?sqlite:/)
            readonly = gateway.connection_options.fetch(:readonly, false)
            config.connect_sqls = Hanami::DB::SQLite::Pragmas.new(readonly:).connect_sqls
          end
        end

        # @api private
        def gateway_options
          options = {extensions: extensions}
          options[:connect_sqls] = connect_sqls if connect_sqls.any?
          options
        end

        # @api public
        # @since 2.2.0
        def clear
          config.extensions = nil
          config.connect_sqls = nil
          super
        end
      end
    end
  end
end

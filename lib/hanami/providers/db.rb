# frozen_string_literal: true

require "dry/configurable"
require "dry/core"
require_relative "../constants"

module Hanami
  module Providers
    # rubocop:disable Metrics/AbcSize, Metrics/PerceivedComplexity

    # @api private
    # @since 2.2.0
    class DB < Hanami::Provider::Source
      extend Dry::Core::Cache

      include Dry::Configurable(config_class: Providers::DB::Config)

      setting :adapters, mutable: true, default: Adapters.new
      setting :gateways, default: {}

      # Use explicit args rather than `(...)` to avoid a JRuby 10.1.3.0 bug where keywords forwarded
      # via `super(...)` lose their keyword flag: https://github.com/jruby/jruby/issues/10026
      def initialize(*args, **kwargs, &block)
        super(*args, **kwargs, &block)

        @config_finalized = false
      end

      def finalize_config
        return self if @config_finalized

        apply_parent_config if apply_parent_config?

        configure_gateways

        @config_finalized = true

        self
      end

      def prepare
        prepare_and_import_parent_db and return if import_from_parent?

        override_rom_inflector

        finalize_config

        require "hanami-db"

        gateways = prepare_gateways

        if gateways[:default]
          register "gateway", gateways[:default]
        elsif gateways.length == 1
          register "gateway", gateways.values.first
        end
        gateways.each do |key, gateway|
          register "gateways.#{key}", gateway
        end

        @rom_config = ROM::Configuration.new(gateways)

        config.each_plugin do |adapter_name, plugin_spec, config_block|
          if config_block
            @rom_config.plugin(adapter_name, plugin_spec) do |plugin_config|
              instance_exec(plugin_config, &config_block)
            end
          else
            @rom_config.plugin(adapter_name, plugin_spec)
          end
        end

        register "config", @rom_config
      end

      def start
        start_and_import_parent_db and return if import_from_parent?

        # Set up DB logging for the whole app. We share the app's notifications bus across all
        # slices, so we only need to configure the subsciprtion for DB logging just once.
        slice.app.start :db_logging

        # Register ROM components
        register_rom_components :relation, "relations"
        register_rom_components :command, File.join("db", "commands")
        register_rom_components :mapper, File.join("db", "mappers")

        rom = ROM.container(@rom_config)

        register "rom", rom
      end

      def stop
        slice["db.rom"].disconnect
      end

      # @api private
      # @since 2.2.0
      def database_urls
        finalize_config
        config.gateways.transform_values { _1.database_url }
      end

      # Returns the migrations table for each SQL gateway, keyed by gateway name (for CLI commands).
      #
      # @api private
      # @since 3.1.0
      def migrations_tables
        finalize_config

        config.gateways.each_with_object({}) { |(key, gw_config), tables|
          adapter = gw_config.adapter
          tables[key] = adapter.migrations_table if adapter.respond_to?(:migrations_table)
        }
      end

      private

      def parent_db_provider
        return @parent_db_provider if instance_variable_defined?(:@parent_db_provider)

        @parent_db_provider = slice.parent && slice.parent.container.providers[:db]
      end

      def apply_parent_config
        parent_db_provider.source.finalize_config

        # Remember the adapters configured within this slice, before we copy in the parent's. This
        # lets #apply_parent_gateway_config tell them apart from the copies.
        @local_adapter_names = config.adapters.to_h.keys

        self.class.settings.keys.each do |key|
          # Preserve settings already configured locally
          next if config.configured?(key)

          # Skip gateway config, we handle this in #configure_gateways
          next if key == :gateways

          # Skip adapter config, we handle this below
          next if key == :adapters

          config[key] = parent_db_provider.source.config[key]
        end

        parent_db_provider.source.config.adapters.each do |adapter_name, parent_adapter|
          adapter = config.adapter(adapter_name)

          adapter.class.settings.keys.each do |key|
            next if adapter.config.configured?(key)

            adapter.config[key] = parent_adapter.config[key].dup
          end
        end
      end

      def apply_parent_config?
        slice.config.db.configure_from_parent && parent_db_provider
      end

      def import_from_parent?
        slice.config.db.import_from_parent && slice.parent
      end

      def prepare_and_import_parent_db
        return unless parent_db_provider

        slice.parent.prepare :db
        @rom_config = slice.parent["db.config"]

        register "config", (@rom_config = slice.parent["db.config"])
        register "gateway", slice.parent["db.gateway"]
      end

      def start_and_import_parent_db
        return unless parent_db_provider

        slice.parent.start :db

        register "rom", slice.parent["db.rom"]
      end

      # ROM 5.3 doesn't have a configurable inflector.
      #
      # This is a problem in Hanami because using different
      # inflection rules for ROM will lead to constant loading
      # errors.
      def override_rom_inflector
        inflector = slice.app["inflector"]
        return if ROM::Inflector == inflector

        ROM.instance_eval {
          remove_const :Inflector
          const_set :Inflector, inflector
        }
      end

      def configure_gateways
        # Create empty gateway configs for gateways given by ENV vars
        env_vars.gateway_names.each do |key|
          config.gateways[key] ||= Gateway.new
        end

        # Create a single default gateway if none is configured or given by ENV vars
        config.gateways[:default] = Gateway.new if config.gateways.empty?

        # Leave gateways in a stable order: :default first, followed by others in sort order
        if config.gateways.length > 1
          gateways = config.gateways
          config.gateways = {default: gateways[:default], **gateways.sort.to_h}.compact
        end

        config.gateways.each do |key, gw_config|
          gw_config.database_url = database_url_for(key, configured_url: gw_config.database_url)

          unless gw_config.database_url
            raise Hanami::ComponentLoadError, "A database_url for gateway #{key} is required to start :db."
          end

          ensure_database_gem(gw_config.database_url)

          apply_parent_gateway_config(key, gw_config) if apply_parent_config?

          gw_config.configure_adapter(config.adapters)
        end
      end

      def apply_parent_gateway_config(key, gw_config)
        parent_gw_config = parent_db_provider.source.config.gateways[key]

        # Only copy config from a parent gateway with the same name _and_ database URL
        return unless parent_gw_config&.database_url == gw_config.database_url

        # Copy config from matching parent gateway
        (gw_config.class.settings.keys - [:adapter]).each do |key|
          next if gw_config.config.configured?(key)

          gw_config.config[key] = parent_gw_config.config[key].dup
        end

        # If there is an adapter configured within this slice, prefer that, and do not copy the
        # adapter from the parent gateway
        unless @local_adapter_names.include?(gw_config.adapter_name) || gw_config.configured?(:adapter)
          gw_config.adapter = parent_gw_config.adapter.dup
        end
      end

      def prepare_gateways
        config.gateways.transform_values { |gw_config|
          # Avoid spurious connections by reusing identically configured gateways across slices
          fetch_or_store(gw_config.cache_keys) {
            ROM::Gateway.setup(
              gw_config.adapter_name,
              gw_config.database_url,
              **gw_config.options
            )
          }
        }
      end

      # Returns the gateway's database URL, or nil if there is none.
      #
      # A slice configuring from its parent uses the same database as its parent, unless it has a
      # URL of its own.
      def database_url_for(gateway_name, configured_url:)
        # With a parent to configure from, check only the slice's own prefixed ENV vars, such as
        # MAIN__DATABASE_URL. The parent has already checked the unprefixed vars, such as
        # DATABASE_URL, to find its own URL, which we use below.
        url = configured_url || env_vars.database_url(gateway_name, slice_only: apply_parent_config?)

        return Hanami::DB::Testing.database_url(url) if url && Hanami.env?(:test)
        return url if url

        # Use the parent's URL as is. In the test env, the parent has already made it a test
        # database URL, and making it again may change it. For example, db/development.sqlite3
        # becomes db/test.sqlite3, and then db/test_test.sqlite3.
        parent_db_provider.source.config.gateways[gateway_name]&.database_url if apply_parent_config?
      end

      def env_vars
        @env_vars ||= EnvVars.new(prefix: env_var_prefix)
      end

      # Returns the prefix for this slice's database ENV vars, such as "MAIN__". Returns nil for the
      # app.
      def env_var_prefix
        slice.slice_name.name.gsub("/", "__").upcase + "__" unless slice.app?
      end

      # Raises an error if the relevant database gem for the configured database_url is not
      # installed.
      #
      # Takes a conservative approach to raising errors. It only does so for the database_url
      # schemes generated by the `hanami new` CLI command. Unknown schemes are ignored and no errors
      # are raised.
      def ensure_database_gem(database_url)
        database_gem = Hanami::DB::DatabaseURL.gem_name(database_url)
        return unless database_gem

        return if Hanami.bundled?(database_gem)

        # Give only the URL's scheme, since the full URL may contain credentials
        scheme = Hanami::DB::DatabaseURL.scheme(database_url)

        raise Hanami::ComponentLoadError, <<~STR
          The "#{database_gem}" gem is required to connect to a #{scheme} database. Please add it to your Gemfile.
        STR
      end

      def register_rom_components(component_type, path)
        # Classes already registered by an earlier start that raised, which is then retried. ROM
        # raises if a component is registered twice.
        #
        # TODO: This is a temporary measure. When a step raises, dry-system retries it on the same
        # provider, so `start` runs again with the state the failed attempt left behind (here, the
        # classes it added to `@rom_config` during `prepare`). We hope to remove this once
        # dry-system lets a failed provider start again from a clean state, so that providers need
        # not be safe to start twice.
        registered = @rom_config.public_send(:"#{component_type}_classes")

        components_path = target.source_path.join(path)
        components_path.glob("**/*.rb").each do |component_file|
          component_name = component_file
            .relative_path_from(components_path)
            .sub(RB_EXT_REGEXP, "")
            .to_s

          component_class = target.inflector.camelize(
            "#{target.slice_name.name}/#{path}/#{component_name}"
          ).then { target.inflector.constantize(_1) }

          next unless rom_component_class?(component_type, component_class)
          next if registered.include?(component_class)

          @rom_config.public_send(:"register_#{component_type}", component_class)
        end
      end

      # Returns true if the class is a ROM component of the given type.
      #
      # Only these classes are registered with ROM, which leaves apps free to keep their own
      # classes alongside their ROM components in the same directories.
      def rom_component_class?(component_type, component_class)
        return false unless component_class.is_a?(Class)

        case component_type
        when :relation
          component_class < ROM::Relation
        when :command
          component_class < ROM::Command
        when :mapper
          # ROM mappers may be built from either of these two unrelated classes. ROM::Transformer
          # must be required explicitly, so it may not be loaded at this point.
          component_class < ROM::Mapper ||
            (defined?(ROM::Transformer) && component_class < ROM::Transformer)
        else
          false
        end
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/PerceivedComplexity

    Dry::System.register_provider_source(
      :db,
      source: DB,
      group: :hanami,
      provider_options: {namespace: true}
    )
  end
end

# frozen_string_literal: true

require "dry/configurable"
require "dry/core"
require "uri"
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

      private

      def parent_db_provider
        return @parent_db_provider if instance_variable_defined?(:@parent_db_provider)

        @parent_db_provider = slice.parent && slice.parent.container.providers[:db]
      end

      def apply_parent_config
        parent_db_provider.source.finalize_config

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
        database_urls_from_env = detect_database_urls_from_env
        component_gateway_names = detect_gateway_names_from_env_components

        # Create empty gateway configs for gateways detected from ENV vars
        detect_gateway_names_from_env(database_urls_from_env, component_gateway_names).each do |key|
          config.gateways[key] ||= Gateway.new
        end

        # Create a single default gateway if none is configured or detected from database URLs
        config.gateways[:default] = Gateway.new if config.gateways.empty?

        # Leave gateways in a stable order: :default first, followed by others in sort order
        if config.gateways.length > 1
          gateways = config.gateways
          config.gateways = {default: gateways[:default], **gateways.sort.to_h}.compact
        end

        config.gateways.each do |key, gw_config|
          # A configured database_url takes precedence over ENV vars. Build a URL from component ENV
          # vars only for gateways still needing one, so that component ENV vars set for other
          # tools (such as DATABASE_HOST) do not raise errors for gateways that have a URL already.
          #
          # Other than the default gateway, a gateway uses component ENV vars only when it has at
          # least one of its own (such as DATABASE_NAME__EXTRA). Otherwise it would silently share
          # the default gateway's database.
          gw_config.database_url ||= database_urls_from_env.fetch(key) {
            if key == :default || component_gateway_names.include?(key)
              url = build_database_url_from_env(key)
            end

            url or raise Hanami::ComponentLoadError, "A database_url for gateway #{key} is required to start :db."
          }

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
        unless config.adapters[gw_config.adapter_name] || gw_config.configured?(:adapter)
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

      # Returns the complete database URLs given in ENV vars, such as DATABASE_URL and
      # DATABASE_URL__EXTRA.
      #
      # URLs built from component ENV vars are not included here. See #build_database_url_from_env.
      def detect_database_urls_from_env
        database_urls = {}

        # Build gateway URLs from ENV vars with specific gateway named suffixes
        gateway_prefix = "#{database_env_var_prefix}DATABASE_URL__"
        ENV.select { |(k, _)| k.start_with?(gateway_prefix) }
          .each do |(var, _)|
            gateway_name = var.split(gateway_prefix).last.downcase

            database_urls[gateway_name.to_sym] = ENV[var]
          end

        # Set the default gateway from ENV var without suffix
        unless database_urls.key?(:default)
          fallback_vars = ["#{database_env_var_prefix}DATABASE_URL", "DATABASE_URL"].uniq

          fallback_vars.each do |var|
            url = ENV[var]
            database_urls[:default] = url and break if url
          end
        end

        database_urls.transform_values { database_url_for_env(_1) }
      end

      # Returns the names of the gateways detected from ENV vars: those with complete URLs, plus
      # those with component ENV vars.
      #
      # Gateway-suffixed component ENV vars (such as DATABASE_HOST__EXTRA) detect their gateway.
      #
      # The unsuffixed component ENV vars (such as DATABASE_HOST) may be set for other tools, so
      # they are included for the default gateway only when a scheme is also given. Without a
      # scheme, the default gateway is still created when no other gateways exist, and then its URL
      # is built (or an error raised) as usual.
      def detect_gateway_names_from_env(database_urls_from_env, component_gateway_names)
        names = [*database_urls_from_env.keys, *component_gateway_names]
        # A nil gateway suffix looks up the unsuffixed vars, for the default gateway
        names << :default if database_url_component_from_env("DATABASE_SCHEME", nil)
        names.uniq
      end

      # ENV vars (without any slice prefix or gateway name suffix) from which a database URL can be
      # built when no complete URL is given.
      #
      # @api private
      DATABASE_URL_COMPONENT_VARS = %w[
        DATABASE_SCHEME
        DATABASE_USER
        DATABASE_PASSWORD
        DATABASE_HOST
        DATABASE_PORT
        DATABASE_NAME
      ].freeze
      private_constant :DATABASE_URL_COMPONENT_VARS

      # Host to use when no DATABASE_HOST is given.
      #
      # @api private
      DEFAULT_DATABASE_HOST = "localhost"
      private_constant :DEFAULT_DATABASE_HOST

      # Returns the names of the gateways with component ENV vars carrying a gateway name suffix,
      # such as DATABASE_HOST__EXTRA.
      def detect_gateway_names_from_env_components
        DATABASE_URL_COMPONENT_VARS.flat_map { |var|
          gateway_prefix = "#{database_env_var_prefix}#{var}__"

          ENV.select { |k, v| k.start_with?(gateway_prefix) && !v.empty? }
            .keys
            .map { _1.delete_prefix(gateway_prefix).downcase.to_sym }
        }.uniq
      end

      # Builds the given gateway's database URL from component ENV vars, such as DATABASE_HOST and
      # DATABASE_PORT.
      #
      # DATABASE_SCHEME is used exactly as it would be written in a full database URL, such as
      # "postgres", "mysql2", "sqlite", or "jdbc:postgresql" on JRuby. The host defaults to
      # localhost, and the port is left to the database driver's default when not given.
      #
      # SQLite has no server to connect to, so its URL is built from the name alone, which is the
      # path to the database file, such as "db/app.sqlite3".
      #
      # In the test env, the built URL is for a test database (see #database_url_for_env).
      #
      # Returns nil if no components are given. Raises an error if components are given without a
      # scheme.
      def build_database_url_from_env(gateway_name)
        gateway_suffix = "__#{gateway_name.to_s.upcase}" unless gateway_name == :default

        components = DATABASE_URL_COMPONENT_VARS.to_h { |var|
          [var, database_url_component_from_env(var, gateway_suffix)]
        }

        return if components.values.all?(&:nil?)

        scheme = components["DATABASE_SCHEME"]
        raise_missing_database_scheme(gateway_name, gateway_suffix) unless scheme

        database_url_for_env(database_url_from_components(scheme, components))
      end

      # Returns a database URL for the scheme, made from the given component values.
      def database_url_from_components(scheme, components)
        name = escape_database_url_path(components["DATABASE_NAME"])

        case scheme
        when "sqlite"
          "sqlite://#{name}"
        when "jdbc:sqlite"
          "jdbc:sqlite:#{name}"
        when /\Ajdbc:/
          "#{scheme}://#{database_url_host(components)}#{"/#{name}" if name}#{jdbc_database_url_query(components)}"
        else
          userinfo = database_url_userinfo(components)

          "#{scheme}://#{"#{userinfo}@" if userinfo}#{database_url_host(components)}#{"/#{name}" if name}"
        end
      end

      # JDBC drivers take the user and password as query params rather than userinfo.
      def jdbc_database_url_query(components)
        query = URI.encode_www_form(
          {user: components["DATABASE_USER"], password: components["DATABASE_PASSWORD"]}.compact
        )

        "?#{query}" unless query.empty?
      end

      def raise_missing_database_scheme(gateway_name, gateway_suffix)
        var = "#{database_env_var_prefix}DATABASE_SCHEME#{gateway_suffix}"
        alternative = " (or DATABASE_SCHEME)" unless var == "DATABASE_SCHEME"

        raise Hanami::ComponentLoadError, <<~STR
          A database_url for gateway #{gateway_name} could not be built from DATABASE_* ENV vars because no scheme is given. Please set #{var}#{alternative} to your database URL scheme, such as "postgres", "mysql2", "sqlite" or "jdbc:postgresql".
        STR
      end

      # Returns the value of the first ENV var giving the component, from the most to the least
      # specific:
      #
      #   {SLICE_NAME__}DATABASE_HOST{__GATEWAY_NAME}
      #   {SLICE_NAME__}DATABASE_HOST
      #   DATABASE_HOST__GATEWAY_NAME
      #   DATABASE_HOST
      #
      # This way, gateways and slices can share the components they have in common, and give their
      # own values for the components they do not.
      def database_url_component_from_env(var, gateway_suffix)
        vars = [
          "#{database_env_var_prefix}#{var}#{gateway_suffix}",
          "#{database_env_var_prefix}#{var}",
          "#{var}#{gateway_suffix}",
          var
        ].uniq

        vars.each do |env_var|
          value = ENV[env_var]
          return value unless value.nil? || value.empty?
        end

        nil
      end

      def database_url_host(components)
        host = components["DATABASE_HOST"] || DEFAULT_DATABASE_HOST
        port = components["DATABASE_PORT"]

        "#{host}#{":#{port}" if port}"
      end

      def database_url_userinfo(components)
        user = components["DATABASE_USER"]
        password = components["DATABASE_PASSWORD"]

        if user && password
          "#{escape_database_url_component(user)}:#{escape_database_url_component(password)}"
        elsif user
          escape_database_url_component(user)
        elsif password
          ":#{escape_database_url_component(password)}"
        end
      end

      # Escapes each segment on its own, keeping the slashes in SQLite file paths.
      def escape_database_url_path(value)
        value&.split("/", -1)&.map { escape_database_url_component(_1) }&.join("/")
      end

      def escape_database_url_component(value)
        value.gsub(/[^A-Za-z0-9\-._~]/) { |char| char.bytes.map { format("%%%02X", _1) }.join }
      end

      # Returns the database URL to use for the given URL from ENV vars. In the test env, this
      # makes sure the URL is for a test database.
      def database_url_for_env(url)
        Hanami.env?(:test) ? Hanami::DB::Testing.database_url(url) : url
      end

      # Returns the prefix for this slice's database ENV vars, such as "MAIN__". Returns nil for the
      # app.
      def database_env_var_prefix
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

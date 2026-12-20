# frozen_string_literal: true

module Hanami
  module Providers
    class DB < Hanami::Provider::Source
      # Reads database settings for gateways from ENV vars.
      #
      # A gateway's database URL comes from a complete URL in DATABASE_URL, or is built from
      # component vars: DATABASE_SCHEME, DATABASE_USER, DATABASE_PASSWORD, DATABASE_HOST,
      # DATABASE_PORT and DATABASE_NAME.
      #
      # All these vars may have a slice prefix (such as MAIN__DATABASE_URL) and a gateway suffix
      # (such as DATABASE_URL__EXTRA). Empty vars are ignored.
      #
      # For a slice, the vars are in two tiers, checked in order:
      #
      # 1. The slice's own vars, with its prefix, such as MAIN__DATABASE_URL or MAIN__DATABASE_NAME
      # 2. The unprefixed vars, such as DATABASE_URL or DATABASE_NAME
      #
      # When building a URL from the slice's own component vars, any components it does not give
      # still come from the unprefixed vars. For example, MAIN__DATABASE_NAME may be combined with
      # DATABASE_SCHEME and DATABASE_HOST.
      #
      # Only the default gateway uses the unprefixed tier, so that a slice does not get the app's
      # other gateways. For the app, which has no prefix, all its vars are its own, in the first
      # tier.
      #
      # @api private
      class EnvVars
        # The var (without any slice prefix or gateway suffix) for each URL component.
        COMPONENT_VARS = {
          scheme: "DATABASE_SCHEME",
          user: "DATABASE_USER",
          password: "DATABASE_PASSWORD",
          host: "DATABASE_HOST",
          port: "DATABASE_PORT",
          name: "DATABASE_NAME"
        }.freeze
        private_constant :COMPONENT_VARS

        # @param prefix [String, nil] the slice prefix for ENV vars, such as "MAIN__", or nil for
        #   the app
        # @param env [Hash, ENV] the ENV vars to read
        def initialize(prefix: nil, env: ENV)
          @prefix = prefix
          @env = env.to_h
        end

        # Returns the names of the gateways that the ENV vars create.
        #
        # A complete URL (such as DATABASE_URL__EXTRA) or gateway-suffixed component vars (such as
        # DATABASE_HOST__EXTRA) create their gateway.
        #
        # Since unsuffixed component vars (such as DATABASE_HOST) may be set for other tools, they
        # create a default gateway only when they include a scheme.
        def gateway_names
          names = [*urls.keys, *gateway_names_from_component_suffixes]
          if slice_complete_url(:default) || unprefixed_complete_url || components_for(:default).scheme
            names << :default
          end
          names.uniq
        end

        # Returns the database URL that the ENV vars give for the gateway, or nil if there is none.
        #
        # Checks the slice's own vars first, then the unprefixed vars (see the class docs). Within
        # each tier, a complete URL is preferred. Otherwise, the URL is built from component vars.
        #
        # A URL is built only when this method is called, so that component vars set for other
        # tools (such as DATABASE_HOST) cannot raise errors for gateways that have a URL from
        # elsewhere.
        #
        # Pass `slice_only: true` to check only the slice's own vars. A URL built from the slice's
        # own component vars may still take its other components from the unprefixed vars. A slice
        # that configures its :db provider from its parent does this, since its parent has already
        # checked the unprefixed vars.
        #
        # Raises an error if component vars are given without a scheme.
        def database_url(gateway_name, slice_only: false)
          slice_database_url(gateway_name) || (unprefixed_url(gateway_name) unless slice_only)
        end

        private

        # Returns the URL from the slice's own vars.
        def slice_database_url(gateway_name)
          slice_complete_url(gateway_name) || (build_url(gateway_name) if slice_components?(gateway_name))
        end

        # Returns the complete URL from the slice's own vars, such as MAIN__DATABASE_URL or
        # MAIN__DATABASE_URL__EXTRA.
        def slice_complete_url(gateway_name)
          urls[gateway_name] || (first_value(["#{@prefix}DATABASE_URL"]) if gateway_name == :default)
        end

        # Returns true if the slice has any component vars of its own for the gateway.
        #
        # Other than the default gateway, these must have the gateway's suffix (such as
        # MAIN__DATABASE_NAME__EXTRA). Otherwise the gateway would silently share the default
        # gateway's database.
        def slice_components?(gateway_name)
          suffix = gateway_suffix(gateway_name)

          COMPONENT_VARS.values.any? { |var|
            first_value(["#{@prefix}#{var}#{suffix}", *("#{@prefix}#{var}" if gateway_name == :default)])
          }
        end

        # Returns the URL from the unprefixed vars. Only the default gateway uses these, and only for
        # a slice. For the app, all its vars are its own.
        def unprefixed_url(gateway_name)
          return unless @prefix && gateway_name == :default

          unprefixed_complete_url || build_url(:default)
        end

        # Returns the unprefixed complete URL for the default gateway, or nil for the app.
        def unprefixed_complete_url
          first_value(["DATABASE_URL__DEFAULT", "DATABASE_URL"]) if @prefix
        end

        # Returns the complete URLs from the slice's own gateway-suffixed vars, such as
        # MAIN__DATABASE_URL__EXTRA, keyed by gateway name.
        def urls
          @urls ||= values_by_gateway("DATABASE_URL")
        end

        # Returns the names of the gateways with component vars carrying a gateway name suffix, such
        # as DATABASE_HOST__EXTRA.
        def gateway_names_from_component_suffixes
          @gateway_names_from_component_suffixes ||=
            COMPONENT_VARS.values.flat_map { values_by_gateway(_1).keys }.uniq
        end

        # Builds the gateway's database URL from component vars.
        #
        # Returns nil if no components are given. Raises an error if components are given without
        # a scheme.
        def build_url(gateway_name)
          components = components_for(gateway_name)
          return if components.empty?

          raise_missing_scheme(gateway_name) unless components.scheme

          components.url
        end

        # Returns the gateway's URL components. Each component comes from the first var giving it,
        # from the most to the least specific:
        #
        #   {SLICE_NAME__}DATABASE_HOST__GATEWAY_NAME
        #   {SLICE_NAME__}DATABASE_HOST
        #   DATABASE_HOST__GATEWAY_NAME
        #   DATABASE_HOST
        #
        # This way, gateways and slices can share the components they have in common, and give
        # their own values for the components they do not. The default gateway's suffix is
        # __DEFAULT, as with DATABASE_URL__DEFAULT.
        def components_for(gateway_name)
          suffix = gateway_suffix(gateway_name)

          Components.new(
            **COMPONENT_VARS.transform_values { |var|
              first_value([
                "#{@prefix}#{var}#{suffix}",
                "#{@prefix}#{var}",
                "#{var}#{suffix}",
                var
              ])
            }
          )
        end

        def raise_missing_scheme(gateway_name)
          var = "#{@prefix}DATABASE_SCHEME#{gateway_suffix(gateway_name) unless gateway_name == :default}"
          alternative = " (or DATABASE_SCHEME)" unless var == "DATABASE_SCHEME"

          raise Hanami::ComponentLoadError, <<~STR
            A database_url for gateway #{gateway_name} could not be built from DATABASE_* ENV vars because no scheme is given. Please set #{var}#{alternative} to your database URL scheme, such as "postgres", "mysql2", "sqlite" or "jdbc:postgresql".
          STR
        end

        # Returns the non-empty values of the vars with a gateway name suffix, keyed by gateway
        # name. For example, given "DATABASE_HOST", returns {extra: "..."} for DATABASE_HOST__EXTRA.
        def values_by_gateway(var)
          gateway_prefix = "#{@prefix}#{var}__"

          @env.each_with_object({}) do |(name, value), values|
            next unless name.start_with?(gateway_prefix) && !value.empty?

            values[name.delete_prefix(gateway_prefix).downcase.to_sym] = value
          end
        end

        # Returns the value of the first of the vars that is given and not empty.
        def first_value(vars)
          @env.values_at(*vars.uniq).find { !_1.to_s.empty? }
        end

        # Returns the suffix for the gateway's vars, such as "__EXTRA".
        def gateway_suffix(gateway_name)
          "__#{gateway_name.to_s.upcase}"
        end
      end
    end
  end
end

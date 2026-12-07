# frozen_string_literal: true

require "uri"
require "pathname"
require "dry/configurable"
require "dry/inflector"

require_relative "constants"
require_relative "universal_logger"

module Hanami
  # Hanami app config
  #
  # @since 2.0.0
  class Config
    include Dry::Configurable

    # @!attribute [rw] root
    #   Sets the root for the app or slice.
    #
    #   For the app, this defaults to `Dir.pwd`. For slices detected in `slices/` `config/slices/`,
    #   this defaults to `slices/[slice_name]/`.
    #
    #   Accepts a string path and will return a `Pathname`.
    #
    #   @return [Pathname]
    #
    #   @api public
    #   @since 2.0.0
    setting :root, constructor: ->(path) { Pathname(path) if path }

    # @!attribute [rw] inflector
    #   Sets the app's inflector.
    #
    #   This expects a `Dry::Inflector` (or compatible) inflector instance.
    #
    #   To configure custom inflection rules without having to assign a whole inflector, see
    #   {#inflections}.
    #
    #   @return [Dry::Inflector]
    #
    #   @see #inflections
    #
    #   @api public
    #   @since 2.0.0
    setting :inflector, default: Dry::Inflector.new

    # @!attribute [rw] settings_store
    #   Sets the store used to retrieve {Hanami::Settings} values.
    #
    #   Defaults to a {Hanami::Settings::CompositeStore} that resolves each setting from, in order:
    #   `ENV`, `config/settings/[HANAMI_ENV].yml`, then `config/settings/default.yml`.
    #
    #   The YAML files are read from the app root only, and are shared by the app and all its
    #   slices, in the same way as `ENV`.
    #
    #   @return [#fetch]
    #
    #   @see Hanami::Settings
    #   @see Hanami::Settings::CompositeStore#fetch
    #   @see Hanami::Settings::EnvStore#fetch
    #   @see Hanami::Settings::YAMLFileStore#fetch
    #
    #   @api public
    #   @since 2.0.0
    setting :settings_store

    # @!attribute [rw] slices
    #   Sets the slices to load when the app is preared or booted.
    #
    #   Defaults to `nil`, which will load all slices. Set this to an array of slice names to load
    #   only those slices.
    #
    #   This attribute is also populated from the `HANAMI_SLICES` environment variable.
    #
    #   @example
    #     config.slices = ["admin", "search"]
    #
    #   @example
    #     ENV["HANAMI_SLICES"] # => "admin,search"
    #     config.slices # => ["admin", "search"]
    #
    #   @return [Array<String>, nil]
    #
    #   @api public
    #   @since 2.0.0
    setting :slices

    # @!attribute [rw] shared_app_component_keys
    #   Sets the keys for the components to be imported from the app into all other slices.
    #
    #   You should append items to this array, since the default shared components are essential for
    #   slices to operate within the app.
    #
    #   @example
    #     config.shared_app_component_keys += ["shared_component_a", "shared_component_b"]
    #
    #   @return [Array<String>]
    #
    #   @api public
    #   @since 2.0.0
    setting :shared_app_component_keys, default: %w[
      inflector
      logger
      notifications
      rack.monitor
      routes
      settings
    ]

    # @!attribute [rw] no_auto_register_paths
    #   Sets the paths to skip from container auto-registration.
    #
    #   Paths are relative to `/app` or a slice root.
    #
    #   Defaults to `["db", "entities", "relations", "structs"]`.
    #
    #   @return [Array<String>] array of relative paths
    #
    #   @api public
    #   @since 2.0.0
    setting :no_auto_register_paths, default: [
      "db",
      "entities",
      "relations",
      "structs"
    ]

    # @!attribute [rw] no_memoize
    #   Sets the components that should not be memoized in the container.
    #
    #   All auto-registered components are memoized by default, meaning each component is resolved
    #   only once, with the same instance returned on every subsequent resolution.
    #
    #   Use this setting to opt specific components out of memoization. It accepts an array of key
    #   prefixes (strings) for the simple case, or a proc for full control. The proc receives a
    #   `Dry::System::Component` and should return `true` for components that should _not_ be
    #   memoized.
    #
    #   Individual components can also opt out by adding a `# memoize: false` magic comment at the
    #   top of their source file.
    #
    #   Defaults to `[]` (all components memoized).
    #
    #   @example Opt out by key prefix
    #     config.no_memoize = ["workers", "jobs"]
    #
    #   @example Opt out with a proc
    #     config.no_memoize = ->(component) {
    #       component.key.start_with?("workers")
    #     }
    #
    #   @return [Array<String>, Proc]
    #
    #   @api public
    #   @since 2.3.0
    setting :no_memoize, default: []

    # @!attribute [rw] base_url
    #   Sets the base URL for app's web server.
    #
    #   This is passed to the {Slice::ClassMethods#router router} and used for generating links.
    #
    #   Defaults to `"http://0.0.0.0:2300"`. String values passed are turned into `URI` instances.
    #
    #   @return [URI]
    #
    #   @see Slice::ClassMethods#router
    #
    #   @api public
    #   @since 2.0.0
    setting :base_url, default: "http://0.0.0.0:2300", constructor: ->(url) { URI(url) }

    # @!attribute [rw] render_errors
    #   Sets whether to catch exceptions and render error pages.
    #
    #   For HTML responses, these error pages are in `public/{404,500}.html`.
    #
    #   Defaults to `true` in production mode, `false` in all others.
    #
    #   @return [Boolean]
    #
    #   @api public
    #   @since 2.1.0
    setting :render_errors, default: false

    # @!attribute [rw] render_detailed_errors
    #   Sets whether to catch exceptions and render detailed, interactive error pages.
    #
    #   Requires the hanami-webconsole gem to be available.
    #
    #   Defaults to `true` in development mode, `false` in all others.
    #
    #   @return [Boolean]
    #
    #   @api public
    #   @since 2.1.0
    setting :render_detailed_errors, default: false

    # @!attribute [rw] code_reloading
    #   Sets whether the app can be reloaded in place via `Hanami::Slice.reload`.
    #
    #   App-wide: slices copy their config from the app, but only the app's value is used. Must
    #   be set before the app is prepared.
    #
    #   Defaults to `true` in development mode, `false` in all others.
    #
    #   @return [Boolean]
    #
    #   @see Hanami::Slice::ClassMethods#reload
    #
    #   @api public
    #   @since 3.1.0
    setting :code_reloading, default: false

    # @!attribute [rw] render_error_responses
    #   Sets a mapping of exception class names (as strings) to response status codes used for
    #   rendering error responses. Status codes may be symbols (such as `:not_found`) or integers
    #   (such as `404`).
    #
    #   The response status codes will be passed to `Rack::Utils.status_code`.
    #
    #   In ordinary usage, you should not replace this hash. Instead, add keys and values for the
    #   errors you want handled.
    #
    #   @example
    #     config.render_error_responses
    #     # => {
    #     #   "Hanami::Router::NotAllowedError" => :not_found,
    #     #   "Hanami::Router::NotFoundError" => :not_found,
    #     #   "Hanami::Action::InvalidCSRFTokenError" => 422
    #     # }
    #
    #     config.render_error_responses["MyNotFoundError"] = :not_found
    #
    #   @return [Hash{String => Symbol, Integer}]
    #
    #   @see #render_errors
    #
    #   @api public
    #   @since 2.1.0
    setting :render_error_responses, default: Hash.new(:internal_server_error).merge!(
      "Hanami::Router::NotAllowedError" => :not_found,
      "Hanami::Router::NotFoundError" => :not_found,
      # Use an integer, since Rack 2 and 3 have different symbols for this status
      "Hanami::Action::InvalidCSRFTokenError" => 422
    )

    # @!attribute [rw] console
    #   Returns the app's console config
    #
    #   @example
    #     config.console.engine # => :irb
    #
    #   @return [Hanami::Config::Console]
    #
    #   @api public
    #   @since 2.3.0
    setting :console, default: Hanami::Config::Console.new

    # Returns the app or slice's {Hanami::SliceName slice_name}.
    #
    # This is useful for default config values that depend on this name.
    #
    # @return [Hanami::SliceName]
    #
    # @api private
    # @since 2.0.0
    attr_reader :app_name

    # Returns the app's environment.
    #
    # @example
    #   config.env # => :development
    #
    # @return [Symbol]
    #
    # @see #environment
    #
    # @api private
    # @since 2.0.0
    attr_reader :env

    # Returns the app's actions config, or a null config if hanami-action is not bundled.
    #
    # @example When hanami-action is bundled
    #   config.actions.default_request_format # => :html
    #
    # @example When hanami-action is not bundled
    #   config.actions.default_request_format # => NoMethodError
    #
    # @return [Hanami::Config::Actions, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.0.0
    attr_reader :actions

    # Returns the app's db config, or a null config if hanami-db is not bundled.
    #
    # @example When hanami-db is bundled
    #   config.db.import_from_parent # => false
    #
    # @example When hanami-db is not bundle
    #   config.db.import_from_parent # => NoMethodError
    #
    # @return [Hanami::Config::DB, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.2.0
    attr_reader :db

    # Returns the app's i18n config, or a null config if i18n is not bundled.
    #
    # @example When i18n is bundled
    #   config.i18n.default_locale # => :en
    #
    # @example When i18n is not bundled
    #   config.i18n.default_locale # => NoMethodError
    #
    # @return [Hanami::Config::I18n, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.2.0
    attr_reader :i18n

    # Returns the app's reloader config, used by hanami-reloader.
    #
    # Unlike the configs for other gems, this is available whether or not hanami-reloader is
    # bundled. That gem is usually bundled in development only, and this lets `config/app.rb` set
    # its config without having to check for it.
    #
    # @example
    #   config.reloader.watch_dirs += ["auth_app"]
    #
    # @return [Hanami::Config::Reloader]
    #
    # @api public
    # @since 3.1.0
    attr_reader :reloader

    # Returns the app's middleware stack, or nil if hanami-router is not bundled.
    #
    # Use this to configure middleware that should apply to all routes.
    #
    # @example
    #   config.middleware.use :body_parser, :json
    #   config.middleware.use MyCustomMiddleware
    #
    # @return [Hanami::Slice::Routing::Middleware::Stack, nil]
    #
    # @api public
    # @since 2.0.0
    attr_reader :middleware

    # @api private
    # @since 2.0.0
    alias_method :middleware_stack, :middleware

    # Returns the app's router config, or a null config if hanami-router is not bundled.
    #
    # @example When hanami-router is bundled
    #   config.router.resolver # => Hanami::Slice::Routing::Resolver
    #
    # @example When hanami-router is not bundled
    #   config.router.resolver # => NoMethodError
    #
    # @return [Hanami::Config::Router, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.0.0
    attr_reader :router

    # Returns the app's views config, or a null config if hanami-view is not bundled.
    #
    # @example When hanami-view is bundled
    #   config.views.paths # => [...]
    #
    # @example When hanami-view is not bundled
    #   config.views.paths # => NoMethodError
    #
    # @return [Hanami::Config::Views, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.1.0
    attr_reader :views

    # Returns the app's views config, or a null config if hanami-view is not bundled.
    #
    # @example When hanami-view is bundled
    #   config.views.paths # => [...]
    #
    # @example When hanami-view is not bundled
    #   config.views.paths # => NoMethodError
    #
    # @return [Hanami::Config::Assets, Hanami::Config::NullConfig]
    #
    # @api public
    # @since 2.1.0
    attr_reader :assets

    # @api private
    # rubocop:disable Metrics/AbcSize
    def initialize(app_name:, env:)
      @app_name = app_name
      @env = env

      # Apply default values that are only knowable at initialize-time (vs require-time)
      self.root = Dir.pwd
      self.settings_store = default_settings_store
      self.render_errors = (env == :production)
      self.render_detailed_errors = (env == :development)
      self.code_reloading = (env == :development)
      load_from_env

      @actions = load_dependent_config("hanami-action") {
        require_relative "config/actions"
        Actions.new
      }

      @assets = load_dependent_config("hanami-assets") {
        require_relative "config/assets"
        Hanami::Config::Assets.new
      }

      @db = load_dependent_config("hanami-db") { DB.new }

      @i18n = load_dependent_config("i18n") {
        require_relative "config/i18n"
        I18n.new
      }

      @logger = Config::Logger.new(env: env, app_name: app_name)

      @middleware = load_dependent_config("hanami-router") {
        require_relative "slice/routing/middleware/stack"
        Slice::Routing::Middleware::Stack.new
      }

      @reloader = Config::Reloader.new

      @router = load_dependent_config("hanami-router") {
        require_relative "config/router"
        Router.new(self)
      }

      @views = load_dependent_config("hanami-view") {
        require_relative "config/views"
        Views.new
      }

      yield self if block_given?
    end
    # rubocop:enable Metrics/AbcSize

    # @api private
    def initialize_copy(source)
      super

      @app_name = app_name.dup

      @actions = source.actions.dup
      @assets = source.assets.dup
      @db = source.db.dup
      @i18n = source.i18n.dup
      @logger = source.logger.dup
      @middleware = source.middleware.dup
      @reloader = source.reloader.dup
      @router = source.router.dup.tap do |router|
        router.instance_variable_set(:@base_config, self)
      end
      @views = source.views.dup
    end
    private :initialize_copy

    # Finalizes the config.
    #
    # This is called when the app or slice is prepared. After this, no further changes to config can
    # be made.
    #
    # @api private
    def finalize!
      # Finalize nested configs
      assets.finalize!
      actions.finalize!(self)
      views.finalize!
      logger.finalize!
      reloader.finalize!
      router.finalize!

      super
    end

    # Configures the app's custom inflections.
    #
    # You should call this one time only. Subsequent calls will override previously configured
    # inflections.
    #
    # @example
    #   config.inflections do |inflections|
    #     inflections.acronym "WNBA"
    #   end
    #
    # @see https://dry-rb.org/gems/dry-inflector
    #
    # @return [Dry::Inflector] the configured inflector
    #
    # @api public
    # @since 2.0.0
    def inflections(&block)
      self.inflector = Dry::Inflector.new(&block)
    end

    # Disabling this to permit distinct documentation for `#logger` vs `#logger=`
    #
    # rubocop:disable Style/TrivialAccessors

    # Returns the logger config.
    #
    # Use this to configure various options for the default `Dry::Logger::Dispatcher` logger instance.
    #
    # @example
    #   config.logger.level = :debug
    #
    # @return [Hanami::Config::Logger]
    #
    # @see Hanami::Config::Logger
    #
    # @api public
    # @since 2.0.0
    def logger
      @logger
    end

    # Sets the app's logger instance.
    #
    # This entirely replaces the default `Dry::Logger::Dispatcher` instance that would have been
    # configured via {#logger}.
    #
    # The provided logger will be wrapped with {Hanami::UniversalLogger} if it doesn't support both
    # keyword arguments and `#tagged` logging, ensuring compatibility with Hanami's logging
    # interface.
    #
    # @see #logger_instance
    # @see Hanami::UniversalLogger
    #
    # @api public
    # @since 2.0.0
    def logger=(logger_instance)
      @logger_instance = Hanami::UniversalLogger[logger_instance]
    end

    # rubocop:enable Style/TrivialAccessors

    # Returns the configured logger instance.
    #
    # Unless you've replaced the logger with {#logger=}, this returns a `Dry::Logger::Dispatcher` configured
    # with the options configured through {#logger}.
    #
    # This configured logger is registered in all app and slice containers as `"logger"`. For
    # typical usage, you should access the logger via this component, not directly from config.
    #
    # @example Accessing the logger component
    #   Hanami.app["logger"] # => #<Dry::Logger::Dispatcher>
    #
    # @example Injecting the logger as a dependency
    #   module MyApp
    #     class MyClass
    #       include Deps["logger"]
    #
    #       def my_method
    #         logger.info("hello")
    #       end
    #     end
    #   end
    #
    # @return [Dry::Logger::Dispatcher]
    #
    # @see #logger
    # @see Hanami::Config::Logger
    #
    # @api public
    # @since 2.0.0
    def logger_instance
      @logger_instance || logger.instance
    end

    private

    # Returns the store used to retrieve settings values when none is configured.
    #
    # The YAML file paths are resolved lazily, since the root may be configured after this config is
    # initialized.
    def default_settings_store
      Settings::CompositeStore.new(
        Settings::EnvStore.new,
        Settings::YAMLFileStore.new { root.join(SETTINGS_PATH, "#{env}.yml") },
        Settings::YAMLFileStore.new { root.join(SETTINGS_PATH, "default.yml") }
      )
    end

    def load_from_env
      self.slices = ENV["HANAMI_SLICES"]&.split(",")&.map(&:strip)
    end

    def load_dependent_config(gem_name)
      if Hanami.bundled?(gem_name)
        yield
      else
        require_relative "config/null_config"
        NullConfig.new
      end
    end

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

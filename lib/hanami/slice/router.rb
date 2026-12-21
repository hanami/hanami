# frozen_string_literal: true

require "hanami/router"
require_relative "routing/resolver"
require_relative "routing/middleware/stack"

module Hanami
  class Slice
    # `Hanami::Router` subclass with enhancements for use within Hanami apps.
    #
    # This is loaded from Hanami apps and slices and made available as their
    # {Hanami::Slice::ClassMethods#router router}.
    #
    # @api private
    class Router < ::Hanami::Router
      # @api private
      attr_reader :inflector

      # Returns the middleware for every request, which the router runs before routing: the
      # middleware Hanami adds, then the app's `config.middleware`, then any middleware given to
      # `use` outside a `scope` or `slice` block in the routes.
      #
      # @return [Hanami::Slice::Routing::Middleware::Stack]
      #
      # @api private
      attr_reader :root_middleware

      # @api private
      attr_reader :path_prefix

      # @api private
      def initialize(routes:, inflector:, prefix: Hanami::Router::DEFAULT_PREFIX, **kwargs, &block)
        @path_prefix = Hanami::Router::Prefix.new(prefix)
        @inflector = inflector

        @root_middleware = Routing::Middleware::Stack.new
        # The middleware given to `use` inside a `scope` or `slice` block, by router scope.
        @scope_middleware = {}
        # The path prefix of each scope in @scope_middleware, for listing the middleware.
        @scope_path_prefixes = {}

        @resource_stack = []

        super(**kwargs) do
          instance_eval(&block)
          instance_eval(&routes) if routes
        end
      end

      # Gives the collected middleware to the router's scopes, then freezes the router, which builds
      # the middleware.
      #
      # @api private
      def freeze
        return self if frozen?

        apply_middleware
        super
      end

      # Returns the router, frozen, as the slice's Rack app. The router runs the middleware itself.
      #
      # @api private
      def to_rack_app
        unless Hanami.bundled?("rack")
          raise "Add \"rack\" to your `Gemfile` to run Hanami as a rack app"
        end

        freeze
      end

      # Adds a middleware for the routes in the current scope (see `Hanami::Router#use`), or for
      # every request when called outside any `scope` or `slice` block.
      #
      # Supports the same arguments as `config.middleware.use`, including `before:` and `after:`.
      #
      # @api private
      def use(*args, **kwargs, &block)
        scope = current_scope
        middleware =
          if scope.root?
            root_middleware
          else
            @scope_path_prefixes[scope] ||= @path_prefix.to_s
            @scope_middleware[scope] ||= Routing::Middleware::Stack.new
          end

        middleware.use(*args, **kwargs, &block)
      end

      # Returns the middleware as `[path, entries]` pairs: one for the root middleware, with "/" as
      # its path, and one for each router scope given middleware with {#use}, with the scope's path.
      # The entries are those yielded by {Routing::Middleware::Stack#each}. This is for listing the
      # middleware, such as in the `hanami middleware` command.
      #
      # A scope that does not change the path (a scope without a path, or `scope "/"`) has the path
      # prefix of its routes followed by " (scope)", such as "/ (scope)" or "/admin (scope)". This
      # shows that its middleware runs only for the routes in its blocks, unlike the root middleware
      # at "/", or the middleware of the scope that encloses it.
      #
      # Two scopes can have the same path, such as `scope("a") { scope("b") }` and `scope("a/b")`.
      # Each gets its own pair.
      #
      # This is available only until the router is frozen, when it gives the middleware to its
      # scopes.
      #
      # @return [Array<Array(String, Array)>]
      #
      # @api private
      def middleware_with_paths
        [[::Hanami::Router::DEFAULT_PREFIX, root_middleware.to_a]] +
          @scope_middleware.map { |scope, middleware|
            [scope.path || "#{@scope_path_prefixes[scope]} (scope)", middleware.to_a]
          }
      end

      # Yields a block for routes to resolve their action components from the given slice.
      #
      # An optional URL prefix may be supplied with `at:`.
      #
      # @example
      #   # config/routes.rb
      #
      #   module MyApp
      #     class Routes < Hanami::Routes
      #       slice :admin, at: "/admin" do
      #         # Will route to the "actions.posts.index" component in Admin::Slice
      #         get "posts", to: "posts.index"
      #       end
      #     end
      #   end
      #
      # @param slice_name [Symbol] the slice's name
      # @param at [String, nil] optional URL prefix for the routes
      #
      # @api public
      # @since 2.0.0
      def slice(slice_name, at:, as: nil, &block)
        block ||= @resolver.find_slice(slice_name).routes

        prev_resolver = @resolver
        @resolver = @resolver.to_slice(slice_name)

        scope(at, as:, &block)
      ensure
        @resolver = prev_resolver
      end

      # Generates RESTful routes for a plural resource.
      #
      # @param name [Symbol] the resource name (plural)
      # @param options [Hash] options for customizing the routes
      # @option options [Array<Symbol>] :only Limit to specific actions
      # @option options [Array<Symbol>] :except Exclude specific actions
      # @option options [String] :to the action key namespace, e.g. "namespace.action"
      # @option options [String] :path the URL path
      # @option options [String, Symbol] :as the route name prefix
      #
      # @example
      #   resources :users
      #   # Generates:
      #   # GET    /users          users.index
      #   # GET    /users/new      users.new
      #   # POST   /users          users.create
      #   # GET    /users/:id      users.show
      #   # GET    /users/:id/edit users.edit
      #   # PATCH  /users/:id      users.update
      #   # DELETE /users/:id      users.destroy
      #
      # @api public
      # @since 2.3.0
      def resources(name, **options, &block)
        build_resource(name, :plural, options, &block)
      end

      # Generates RESTful routes for a singular resource.
      #
      # @param name [Symbol] the resource name (singular)
      # @param options [Hash] options for customizing the routes
      # @option options [Array<Symbol>] :only limit to specific actions
      # @option options [Array<Symbol>] :except exclude specific actions
      # @option options [String] :to the action key namespace, e.g. "namespace.action"
      # @option options [String] :path the URL path
      # @option options [String, Symbol] :as the route name prefix
      #
      # @example
      #   resource :profile
      #   # Generates (singular, no index):
      #   # GET    /profile/new    profile.new
      #   # POST   /profile        profile.create
      #   # GET    /profile        profile.show
      #   # GET    /profile/edit   profile.edit
      #   # PATCH  /profile        profile.update
      #   # DELETE /profile        profile.destroy
      #
      # @api public
      # @since 2.3.0
      def resource(name, **options, &block)
        build_resource(name, :singular, options, &block)
      end

      # Defines routes on the collection of a plural resource, rather than on a single member.
      #
      # Use this inside a `resources` block. Routes in the block are nested under the resource path,
      # without the resource's ID param.
      #
      # Route names in the block follow the resource name, such as `books_latest`. To put the route
      # name first, like the `new_book` and `edit_book` routes, give `as: [:latest, nil]`, which
      # names the route `latest_books`.
      #
      # Middleware added with `use` in this block runs for the routes in the block, and also for the
      # resource's own collection routes: `index`, `new` and `create`. It runs after any middleware
      # from the `resources` block.
      #
      # @example
      #   resources :books do
      #     collection do
      #       get "/latest", to: "books.latest", as: :latest
      #     end
      #
      #     get "/reviews", to: "books.reviews", as: :reviews
      #   end
      #
      #   # Generates (in addition to the RESTful routes):
      #   # GET /books/latest            books.latest   (named :books_latest)
      #   # GET /books/:book_id/reviews  books.reviews  (named :book_reviews)
      #
      # @raise [ArgumentError] if not called directly inside a `resources` block
      #
      # @api public
      # @since 3.1.0
      def collection(&block)
        resource_builder = plural_resource_builder_for(:collection)

        within_resource_path_scope(
          resource_builder,
          resource_builder.collection_path,
          resource_builder.collection_path_prefix,
          resource_builder.collection_name_prefix,
          &block
        )
      end

      # Defines routes on a single member of a plural resource.
      #
      # Use this inside a `resources` block. Routes in the block are nested under the resource path,
      # with the resource's ID given as the `:id` param, the same as the resource's `show` route.
      #
      # Without this block, routes inside a `resources` block use a `:<name>_id` param instead (such
      # as `:book_id`), so they do not clash with the `:id` param of any nested resources.
      #
      # Use this for actions on the resource itself, such as `books.publish`. For child resources
      # with their own actions, such as `books.reviews`, use `resource` or `resources` directly
      # inside the `resources` block instead, so their actions receive the parent's ID as
      # `:book_id`.
      #
      # Route names in the block follow the resource name, such as `book_publish`. To put the route
      # name first, like the `new_book` and `edit_book` routes, give `as: [:publish, nil]`, which
      # names the route `publish_book`.
      #
      # Middleware added with `use` in this block runs for the routes in the block, and also for the
      # resource's own member routes: `show`, `edit`, `update` and `destroy`. It runs after any
      # middleware from the `resources` block.
      #
      # @example
      #   resources :books do
      #     member do
      #       post "/publish", to: "books.publish", as: :publish
      #     end
      #
      #     resources :reviews, only: :index
      #   end
      #
      #   # Generates (in addition to the RESTful routes):
      #   # POST /books/:id/publish       books.publish        (named :book_publish)
      #   # GET  /books/:book_id/reviews  books.reviews.index  (named :book_reviews)
      #
      # @raise [ArgumentError] if not called directly inside a `resources` block
      #
      # @api public
      # @since 3.1.0
      def member(&block)
        resource_builder = plural_resource_builder_for(:member)

        within_resource_path_scope(
          resource_builder,
          resource_builder.member_path,
          resource_builder.member_path_prefix,
          resource_builder.member_name_prefix,
          &block
        )
      end

      private

      # Gives each list of middleware to its router scope. The router builds each scope's middleware
      # when it is frozen, so this must happen first.
      def apply_middleware
        root_middleware.apply_to(root_scope)
        @scope_middleware.each { |scope, middleware| middleware.apply_to(scope) }

        # The scopes now hold the middleware, and the frozen router can't take more, so these lists
        # are no longer needed.
        remove_instance_variable(:@root_middleware)
        remove_instance_variable(:@scope_middleware)
        remove_instance_variable(:@scope_path_prefixes)
      end

      # Returns the builder for the current `resources` block, for use by the `collection` and
      # `member` blocks.
      #
      # @raise [ArgumentError] if the current routes are not directly inside a `resources` block
      def plural_resource_builder_for(block_name)
        resource_builder = @resource_stack.last

        unless resource_builder
          raise ArgumentError, "#{block_name} must be used inside a `resources` block"
        end

        unless resource_builder.plural?
          raise ArgumentError,
            "#{block_name} must be used inside a `resources` block, not a singular `resource` block"
        end

        unless resource_builder.directly_inside?(@path_prefix, @name_prefix, current_scope)
          raise ArgumentError,
            "#{block_name} must be used directly inside a `resources` block, not inside a nested scope"
        end

        resource_builder
      end

      def build_resource(name, type, options, &block)
        resource_builder = ResourceBuilder.new(
          name:,
          type:,
          parents: @resource_stack.dup,
          path_prefix: @path_prefix,
          name_prefix: @name_prefix,
          options:,
          inflector:
        )

        within_resource_path_scope(resource_builder, resource_builder.path) do
          within_resource_path_scope(resource_builder, resource_builder.collection_path) do
            resource_builder.add_collection_routes(self)
          end

          within_resource_path_scope(resource_builder, resource_builder.member_path) do
            resource_builder.add_member_routes(self)
          end

          within_resource(resource_builder, &block) if block
        end
      end

      # Runs the block in the router scope at the given path, which is relative to the resource's
      # path prefix, as if the block were in `scope(path)` placed where the resource is defined.
      # Routes in the block use the given prefixes, which default to those outside the resource.
      #
      # A resource's routes and blocks live in three router scopes: one at the resource's path (such
      # as `/books`) for everything in the resource, and two inside it, for the collection routes
      # (at `/books`) and the member routes (at `/books/:id`). The router gives blocks at the same
      # path the same scope, so the resource's own routes and every `collection` or `member` block
      # find these same scopes. This means `use` in a `member` block covers `show`, `edit`, `update`
      # and `destroy` too, which matters for middleware such as an owner check, and `use` in a
      # `collection` block covers `index`, `new` and `create`.
      def within_resource_path_scope(
        resource_builder,
        path,
        path_prefix = resource_builder.path_prefix,
        name_prefix = resource_builder.name_prefix,
        &block
      )
        within_prefixes(resource_builder.path_prefix, resource_builder.name_prefix) do
          scope(path) { within_prefixes(path_prefix, name_prefix, &block) }
        end
      end

      def within_resource(resource_builder, &block)
        @resource_stack.push(resource_builder)

        # Change only the prefixes, and stay in the resource's router scope (see #build_resource).
        within_prefixes(
          resource_builder.scope_path_prefix,
          resource_builder.scope_name_prefix,
          &block
        )
      ensure
        @resource_stack.pop
      end

      def within_prefixes(path_prefix, name_prefix, &block)
        prev_path_prefix, prev_name_prefix = @path_prefix, @name_prefix
        @path_prefix = path_prefix
        @name_prefix = name_prefix

        instance_eval(&block)
      ensure
        @path_prefix, @name_prefix = prev_path_prefix, prev_name_prefix
      end

      # Builds RESTful routes for a resource
      #
      # @api private
      class ResourceBuilder
        # The routes on the resource's collection, with paths relative to {#collection_path}.
        COLLECTION_ROUTES = {
          index: {method: :get},
          new: {method: :get, path: "/new", name_prefix: "new"},
          create: {method: :post}
        }.freeze

        # The routes on a single member of the resource, with paths relative to {#member_path}.
        MEMBER_ROUTES = {
          show: {method: :get},
          edit: {method: :get, path: "/edit", name_prefix: "edit"},
          update: {method: :patch},
          destroy: {method: :delete}
        }.freeze

        PLURAL_ACTIONS = (COLLECTION_ROUTES.keys + MEMBER_ROUTES.keys).freeze
        SINGULAR_ACTIONS = (PLURAL_ACTIONS - %i[index]).freeze

        attr_reader :name

        # The resource's path, relative to {#path_prefix}.
        attr_reader :path

        # The router's path and name prefixes outside this resource.
        attr_reader :path_prefix, :name_prefix

        # @param path_prefix [Hanami::Router::Prefix] the router's path prefix outside this resource
        # @param name_prefix [Hanami::Router::Prefix] the router's name prefix outside this resource
        def initialize(name:, type:, parents:, path_prefix:, name_prefix:, options:, inflector:)
          @name = name
          @type = type
          @parents = parents
          @path_prefix = path_prefix
          @name_prefix = name_prefix
          @options = options
          @inflector = inflector

          @path = options[:path] || name.to_s
        end

        # Returns the router's path prefix for the routes in this resource's block.
        def scope_path_prefix
          @path_prefix.join(scope_path)
        end

        # Returns the router's name prefix for the routes in this resource's block.
        def scope_name_prefix
          @name_prefix.join(scope_name)
        end

        def add_collection_routes(router)
          add_routes(router, COLLECTION_ROUTES, collection_path)
        end

        def add_member_routes(router)
          add_routes(router, MEMBER_ROUTES, member_path)
        end

        def plural?
          @type == :plural
        end

        # Returns true if the given router prefixes and router scope are those of this resource's
        # block. This is false if another scope has been opened inside the block, with or without a
        # path. A scope without a path keeps the prefixes, so only the router scope shows it.
        def directly_inside?(path_prefix, name_prefix, router_scope)
          path_prefix.to_s == scope_path_prefix.to_s &&
            name_prefix.to_s == scope_name_prefix.to_s &&
            router_scope.path == @path_prefix.join(@path).to_s
        end

        # Returns the path of this resource's collection routes, relative to {#path_prefix}.
        def collection_path
          @path
        end

        # Returns the router's path prefix for this resource's collection routes.
        #
        # Collection routes are added from inside the resource's member scope (where paths include
        # the resource's ID param), so this is built from the path prefix outside the resource.
        def collection_path_prefix
          @path_prefix.join(collection_path)
        end

        # Returns the router's name prefix for this resource's collection routes.
        def collection_name_prefix
          @name_prefix.join(collection_route_name)
        end

        # Returns the router's path prefix for this resource's member routes.
        #
        # This is the same as the resource's own scope, except it uses an `:id` param rather than a
        # `:<name>_id` param.
        def member_path_prefix
          @path_prefix.join(member_path)
        end

        # Returns the path of this resource's member routes, relative to {#path_prefix}. A singular
        # resource has just one member, so its member routes need no ID.
        def member_path
          plural? ? "#{@path}/:id" : @path
        end

        # Returns the router's name prefix for this resource's member routes.
        def member_name_prefix
          @name_prefix.join(scope_name)
        end

        private

        def scope_path
          if plural?
            "#{@path}/:#{@inflector.singularize(@name.to_s)}_id"
          else
            @path
          end
        end

        def scope_name
          route_name_base
        end

        def actions
          default_actions = plural? ? PLURAL_ACTIONS : SINGULAR_ACTIONS
          if @options[:only]
            Array(@options[:only]) & default_actions
          elsif @options[:except]
            default_actions - Array(@options[:except])
          else
            default_actions
          end
        end

        # Adds a route for each of the given routes whose action this resource has.
        def add_routes(router, routes, base_path)
          routes.each do |action, options|
            next unless actions.include?(action)

            path = "/#{base_path}#{options[:path]}"
            to = "#{key_path_base}#{CONTAINER_KEY_DELIMITER}#{action}"
            as = route_name(action, options[:name_prefix])

            router.public_send(options[:method], path, to:, as:)
          end
        end

        def key_path_base
          @key_path_base ||= @options[:to] || begin
            if @parents.any?
              prefix = @parents.map(&:name).join(CONTAINER_KEY_DELIMITER)
              "#{prefix}#{CONTAINER_KEY_DELIMITER}#{@name}"
            else
              @name.to_s
            end
          end
        end

        def route_name(action, prefix)
          name = route_name_base
          name = collection_route_name if plural? && PLURALIZED_NAME_ACTIONS.include?(action)

          [prefix, name]
        end
        PLURALIZED_NAME_ACTIONS = %i[index create].freeze

        # Returns the name for the collection routes. Adds an "_index" suffix for uncountable names
        # (like "news"), so that these routes have different names from the member routes.
        def collection_route_name
          name = @inflector.pluralize(route_name_base)
          name == route_name_base ? "#{name}_index" : name
        end

        def route_name_base
          @route_name_base ||= begin
            name = (@options[:as] || @name).to_s
            plural? ? @inflector.singularize(name) : name
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

require "hanami/router"
require "hanami/middleware"
require "hanami/errors"

module Hanami
  class Slice
    module Routing
      # @since 2.0.0
      # @api private
      module Middleware
        # An ordered list of middleware, such as the app's `config.middleware`.
        #
        # A {Hanami::Slice::Router} keeps one list for its root scope, whose middleware runs for
        # every request, and one for each router scope given middleware with `use` in the routes.
        # When the router is frozen, it gives each list to its scope (see {#apply_to}).
        #
        # ```
        # stack = Hanami::Slice::Routing::Middleware::Stack.new
        # stack.use(Rack::ContentType, "text/html")
        # stack.apply_to(router.root_scope)
        # ```
        #
        # @see Hanami::Config#middleware
        #
        # @since 2.0.0
        # @api private
        class Stack
          include Enumerable

          # Returns an array of Ruby namespaces from which to load middleware classes specified by
          # symbol names given to {#use}.
          #
          # Defaults to `[Hanami::Middleware]`.
          #
          # @return [Array<Object>]
          #
          # @api public
          # @since 2.0.0
          attr_reader :namespaces

          # @api private
          def initialize
            # Each entry is `[middleware, args, kwargs, block]`, as given to `Scope#use`.
            @entries = []
            @namespaces = [Hanami::Middleware]
          end

          # @api private
          def initialize_copy(source)
            super
            @entries = @entries.dup
            @namespaces = namespaces.dup
          end

          # Adds a middleware to the stack.
          #
          # @example
          #   # Using a symbol name; adds Hanami::Middleware::BodyParser.new([:json])
          #   middleware.use :body_parser, :json
          #
          #   # Using a class name
          #   middleware.use MyMiddleware
          #
          #   # Adding a middleware before or after others
          #   middleware.use MyMiddleware, before: SomeMiddleware
          #   middleware.use MyMiddleware, after: OtherMiddleware
          #
          # @param spec [Symbol, Class] the middleware name or class name
          # @param args [Array, nil] Arguments to pass to the middleware's `.new` method
          # @param path_prefix [String] only "/" is supported, which is the default. For middleware
          #   that runs only for some routes, call `use` inside a `scope` or `slice` block in the
          #   routes instead.
          # @param before [Class, nil] an optional (already added) middleware class to add the
          #   middleware before
          # @param after [Class, nil] an optional (already added) middleware class to add the
          #   middleware after
          #
          # @return [self]
          #
          # @raise [UnsupportedMiddlewareSpecError] if given a `path_prefix:` other than "/"
          #
          # @api public
          # @since 2.0.0
          def use(spec, *args, path_prefix: ::Hanami::Router::DEFAULT_PREFIX, before: nil, after: nil, **kwargs, &blk)
            unless path_prefix.to_s == ::Hanami::Router::DEFAULT_PREFIX
              raise UnsupportedMiddlewareSpecError,
                "Middleware for path prefix #{path_prefix.to_s.inspect} is not supported. " \
                "Call `use` inside a `scope` or `slice` block in your routes instead."
            end

            entry = [resolve_middleware_class(spec), args, kwargs, blk]

            if before
              @entries.insert((idx = index_of(before)).zero? ? 0 : idx - 1, entry)
            elsif after
              @entries.insert(index_of(after) + 1, entry)
            else
              @entries.push(entry)
            end

            self
          end

          # Adds the middleware from another stack to the end of this one.
          #
          # @api private
          def update(other)
            @entries.concat(other.to_a)
            self
          end

          # Adds the middleware to the given router scope, in order.
          #
          # @param scope [Hanami::Router::Scope]
          #
          # @api private
          def apply_to(scope)
            @entries.each do |middleware, args, kwargs, blk|
              scope.use(middleware, *args, **kwargs, &blk)
            end
          end

          # @api private
          def empty?
            @entries.empty?
          end

          # Yields each entry: `[middleware, args, kwargs, block]`.
          #
          # @api private
          def each(&blk)
            @entries.each(&blk)
          end

          private

          def index_of(middleware)
            @entries.index { |(m, *)| m.equal?(middleware) }
          end

          def resolve_middleware_class(spec)
            case spec
            when Symbol then load_middleware_class(spec)
            when Class, Module then spec
            else
              if spec.respond_to?(:call)
                spec
              else
                raise UnsupportedMiddlewareSpecError, spec
              end
            end
          end

          def load_middleware_class(spec)
            begin
              require "hanami/middleware/#{spec}"
            rescue LoadError # rubocop:disable Lint/SuppressedException
            end

            # FIXME: Classify must use App inflector
            class_name = Hanami::Utils::String.classify(spec.to_s)
            namespace = namespaces.detect { |ns| ns.const_defined?(class_name) }

            if namespace
              namespace.const_get(class_name)
            else
              raise(
                UnsupportedMiddlewareSpecError,
                "Failed to find corresponding middleware class for `#{spec}` in #{namespaces.join(', ')}"
              )
            end
          end
        end
      end
    end
  end
end

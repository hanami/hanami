# frozen_string_literal: true

require "dry/inflector"
require "hanami/slice/router"
require "rack/mock"

RSpec.describe "Router / Scoped middleware" do
  # Records its name in the env, then calls the app.
  tag = Class.new do
    def initialize(app, name)
      @app = app
      @name = name
    end

    def call(env)
      (env["test.chain"] ||= []) << @name
      @app.call(env)
    end
  end

  before { stub_const("Tag", tag) }

  let(:router) do
    Hanami::Slice::Router.new(routes:, resolver:, inflector: Dry::Inflector.new) do
      use Tag, "root"
    end
  end

  # Resolves each action key to an endpoint that responds with the key and the middleware that ran.
  let(:resolver) do
    lambda do |_path, to|
      next to unless to.is_a?(String)

      ->(env) { [200, {}, ["#{to} chain=#{env.fetch("test.chain", []).join(",")}"]] }
    end
  end

  let(:app) { Rack::MockRequest.new(router.to_rack_app) }

  def routed(method, url)
    app.request(method, url).body
  end

  describe "resources" do
    let(:routes) do
      proc do
        resources :books do
          use Tag, "books"

          member do
            use Tag, "member"
            post "/publish", to: "books.publish"
          end

          collection do
            use Tag, "collection"
            get "/search", to: "books.search"
          end

          resources :reviews, only: :index
        end

        get "/about", to: "about"
      end
    end

    it "runs the resources block's middleware, then the collection block's, for the resource's own collection routes" do
      expect(routed("GET", "/books")).to eq "books.index chain=root,books,collection"
      expect(routed("GET", "/books/new")).to eq "books.new chain=root,books,collection"
      expect(routed("POST", "/books")).to eq "books.create chain=root,books,collection"
    end

    context "for requests that match no route" do
      let(:router) do
        unrouted = ->(env, *) { [404, {}, ["chain=#{env.fetch("test.chain", []).join(",")}"]] }

        Hanami::Slice::Router.new(
          routes:,
          resolver:,
          inflector: Dry::Inflector.new,
          not_found: unrouted,
          not_allowed: unrouted
        ) do
          use Tag, "root"
        end
      end

      it "runs the middleware of the innermost block whose path matches" do
        expect(routed("DELETE", "/books")).to eq "chain=root,books,collection"
        expect(routed("GET", "/books/1/missing")).to eq "chain=root,books,member"
        expect(routed("GET", "/missing")).to eq "chain=root"
      end
    end

    it "runs the resources block's middleware, then the member block's, for member routes" do
      expect(routed("POST", "/books/1/publish")).to eq "books.publish chain=root,books,member"
    end

    it "runs the resources block's middleware, then the member block's, for the resource's own member routes" do
      expect(routed("GET", "/books/1")).to eq "books.show chain=root,books,member"
      expect(routed("GET", "/books/1/edit")).to eq "books.edit chain=root,books,member"
      expect(routed("PATCH", "/books/1")).to eq "books.update chain=root,books,member"
      expect(routed("DELETE", "/books/1")).to eq "books.destroy chain=root,books,member"
    end

    it "runs the resources block's middleware, then the collection block's, for collection routes" do
      expect(routed("GET", "/books/search")).to eq "books.search chain=root,books,collection"
    end

    it "runs the resources block's middleware for nested resources" do
      expect(routed("GET", "/books/1/reviews")).to eq "books.reviews.index chain=root,books"
    end

    it "does not run the resources block's middleware for other routes" do
      expect(routed("GET", "/about")).to eq "about chain=root"
    end
  end

  describe "member blocks" do
    context "with use after the member block, and two member blocks" do
      let(:routes) do
        proc do
          resources :books do
            member do
              use Tag, "member"
              post "/publish", to: "books.publish"
            end

            use Tag, "books"

            member do
              use Tag, "member 2"
              post "/archive", to: "books.archive"
            end

            resources :reviews, only: :index
          end
        end
      end

      it "runs the resources block's middleware first, then every member block's, for all member routes" do
        expect(routed("GET", "/books/1")).to eq "books.show chain=root,books,member,member 2"
        expect(routed("POST", "/books/1/publish"))
          .to eq "books.publish chain=root,books,member,member 2"
        expect(routed("POST", "/books/1/archive"))
          .to eq "books.archive chain=root,books,member,member 2"
      end

      it "does not run the member blocks' middleware for collection routes or nested resources" do
        expect(routed("GET", "/books")).to eq "books.index chain=root,books"
        expect(routed("GET", "/books/1/reviews")).to eq "books.reviews.index chain=root,books"
      end
    end

    context "inside a nested resources block, inside a scope" do
      let(:routes) do
        proc do
          scope ":locale" do
            use Tag, "locale"

            resources :books, only: [] do
              use Tag, "books"

              resources :reviews do
                member do
                  use Tag, "member"
                  post "/approve", to: "books.reviews.approve"
                end

                use Tag, "reviews"
              end
            end
          end
        end
      end

      it "runs the middleware from each enclosing block, outermost first" do
        expect(routed("GET", "/en/books/1/reviews"))
          .to eq "books.reviews.index chain=root,locale,books,reviews"
        expect(routed("GET", "/en/books/1/reviews/2"))
          .to eq "books.reviews.show chain=root,locale,books,reviews,member"
        expect(routed("POST", "/en/books/1/reviews/2/approve"))
          .to eq "books.reviews.approve chain=root,locale,books,reviews,member"
      end
    end

    context "with only collection actions" do
      let(:routes) do
        proc do
          resources :books, only: :index do
            member do
              use Tag, "member"
              post "/publish", to: "books.publish"
            end
          end
        end
      end

      it "runs the member block's middleware for its routes only" do
        expect(routed("GET", "/books")).to eq "books.index chain=root"
        expect(routed("POST", "/books/1/publish")).to eq "books.publish chain=root,member"
        expect(app.request("GET", "/books/1").status).to eq 404
      end
    end
  end

  describe "resources without middleware" do
    let(:routes) do
      proc do
        resources(:books, only: :index) { use Tag, "books" }
        resources :authors, only: :index
      end
    end

    it "runs each resources block's middleware only for its own routes" do
      expect(routed("GET", "/books")).to eq "books.index chain=root,books"
      expect(routed("GET", "/authors")).to eq "authors.index chain=root"
    end
  end

  describe "scopes and slices" do
    let(:routes) do
      proc do
        scope "api" do
          use Tag, "api"
          use Tag, "api first", before: Tag
          get "/x", to: "api.x"
        end

        scope ":locale" do
          use Tag, "locale"
          get "/about", to: "locale.about"
        end
      end
    end

    it "runs a scope's middleware only for its routes, in order, with `before:` and `after:`" do
      expect(routed("GET", "/api/x")).to eq "api.x chain=root,api first,api"
      expect(routed("GET", "/en/about")).to eq "locale.about chain=root,locale"
    end

    it "runs a scope's middleware only for its own routes, when another scope's path also matches" do
      expect(routed("GET", "/api/about")).to eq "locale.about chain=root,locale"
    end
  end

  describe "middleware with a path prefix in config" do
    it "raises an error when added, since middleware for some routes belongs in a scope" do
      middleware = Hanami::Slice::Routing::Middleware::Stack.new

      expect { middleware.use(Tag, "admin", path_prefix: "/admin") }
        .to raise_error(Hanami::UnsupportedMiddlewareSpecError, %r{"/admin"})
    end
  end

  describe "listing the middleware" do
    let(:routes) do
      proc do
        scope "api" do
          use Tag, "api"
          get "/x", to: "api.x"
        end

        get "/about", to: "about"
      end
    end

    it "returns the middleware with the path of the scope each runs for" do
      expect(router.middleware_with_paths).to eq [
        ["/", [[Tag, ["root"], {}, nil]]],
        ["/api", [[Tag, ["api"], {}, nil]]]
      ]
    end

    context "with scopes that do not change the path" do
      let(:resolver) { Hanami::Slice::Routing::Resolver.new(slice:) }
      let(:slice) { double(:slice, slices: {admin: admin_slice}, booted?: false) }
      let(:admin_slice) { double(:admin_slice, booted?: false) }

      let(:routes) do
        proc do
          scope do
            use Tag, "pathless"
          end

          scope "/" do
            use Tag, "slash"
          end

          scope "admin" do
            use Tag, "admin"

            scope do
              use Tag, "admin pathless"
            end
          end

          scope "admin" do
            use Tag, "admin again"
          end

          resources :books, only: :index do
            scope do
              use Tag, "books pathless"
            end
          end

          slice :admin, at: "/x" do
            scope do
              use Tag, "slice pathless"
            end
          end
        end
      end

      it "returns the path prefix of each, marked as a scope" do
        expect(router.middleware_with_paths).to eq [
          ["/", [[Tag, ["root"], {}, nil]]],
          ["/ (scope)", [[Tag, ["pathless"], {}, nil]]],
          ["/ (scope)", [[Tag, ["slash"], {}, nil]]],
          ["/admin", [[Tag, ["admin"], {}, nil], [Tag, ["admin again"], {}, nil]]],
          ["/admin (scope)", [[Tag, ["admin pathless"], {}, nil]]],
          ["/books/:book_id (scope)", [[Tag, ["books pathless"], {}, nil]]],
          ["/x (scope)", [[Tag, ["slice pathless"], {}, nil]]]
        ]
      end
    end
  end
end

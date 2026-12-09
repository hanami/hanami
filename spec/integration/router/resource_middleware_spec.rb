# frozen_string_literal: true

require "dry/inflector"
require "hanami/slice/router"

RSpec.describe "Router / Resource routes / Middleware" do
  let(:router) { Hanami::Slice::Router.new(routes:, resolver:, inflector: Dry::Inflector.new) {} }

  let(:resolver) { Hanami::Slice::Routing::Resolver.new(slice:) }
  let(:slice) {
    Class.new(Hanami::Slice).tap { |slice|
      allow(slice).to receive(:container) { actions_container }
    }
  }

  # Each action returns its key and the names of the middleware that ran before it, in order.
  def actions_container
    Hash.new { |_hsh, key|
      ->(env) { [200, {}, ["#{key.delete_prefix('actions.')} #{env['tags'].join(',')}"]] }
    }.tap { |container|
      def container.resolve(key) = self[key]
    }
  end

  before do
    stub_const("Tag", Class.new {
      def initialize(app, name)
        @app = app
        @name = name
      end

      def call(env)
        (env["tags"] ||= []) << @name
        @app.call(env)
      end
    })
  end

  let(:app) { Rack::MockRequest.new(router.to_rack_app) }
  def routed(method, url)
    app.request(method, url).body
  end

  describe "use in a resources block" do
    let(:routes) {
      proc {
        use Tag, "root"

        resources :books do
          use Tag, "books"

          resources :reviews
        end
      }
    }

    it "runs the middleware for the member routes" do
      expect(routed("GET", "/books/1")).to eq "books.show root,books"
      expect(routed("GET", "/books/1/edit")).to eq "books.edit root,books"
      expect(routed("PATCH", "/books/1")).to eq "books.update root,books"
      expect(routed("DELETE", "/books/1")).to eq "books.destroy root,books"
    end

    it "runs the middleware for nested resources" do
      expect(routed("GET", "/books/1/reviews")).to eq "books.reviews.index root,books"
      expect(routed("GET", "/books/1/reviews/2")).to eq "books.reviews.show root,books"
    end

    # The block's routes are under `/books/:book_id`, which does not include the `/books` path of
    # the index and create routes. Use `collection` or an enclosing scope for middleware on these.
    it "does not run the middleware for the index and create routes" do
      expect(routed("GET", "/books")).to eq "books.index root"
      expect(routed("POST", "/books")).to eq "books.create root"
    end
  end

  describe "use in a resources block with a member block" do
    shared_examples "member middleware" do
      it "runs the resources block's middleware and then the member block's for member routes" do
        expect(routed("GET", "/books/1")).to eq "books.show root,books,member"
        expect(routed("GET", "/books/1/edit")).to eq "books.edit root,books,member"
        expect(routed("PATCH", "/books/1")).to eq "books.update root,books,member"
        expect(routed("DELETE", "/books/1")).to eq "books.destroy root,books,member"
        expect(routed("POST", "/books/1/publish")).to eq "books.publish root,books,member"
      end

      it "does not run the member block's middleware for nested resources" do
        expect(routed("GET", "/books/1/reviews")).to eq "books.reviews.index root,books"
        expect(routed("GET", "/books/1/reviews/2")).to eq "books.reviews.show root,books"
      end
    end

    context "with use before the member block" do
      let(:routes) {
        proc {
          use Tag, "root"

          resources :books do
            use Tag, "books"

            member do
              use Tag, "member"
              post "/publish", to: "books.publish"
            end

            resources :reviews
          end
        }
      }

      include_examples "member middleware"
    end

    context "with use after the member block" do
      let(:routes) {
        proc {
          use Tag, "root"

          resources :books do
            member do
              use Tag, "member"
              post "/publish", to: "books.publish"
            end

            use Tag, "books"

            resources :reviews
          end
        }
      }

      include_examples "member middleware"
    end

    context "with a resource name that starts with 'id'" do
      let(:routes) {
        proc {
          use Tag, "root"

          resources :ideas do
            use Tag, "ideas"

            member do
              use Tag, "member"
              post "/publish", to: "ideas.publish"
            end

            resources :comments
          end
        }
      }

      it "runs the member block's middleware only for member routes" do
        expect(routed("GET", "/ideas/1")).to eq "ideas.show root,ideas,member"
        expect(routed("POST", "/ideas/1/publish")).to eq "ideas.publish root,ideas,member"

        expect(routed("GET", "/ideas/1/comments")).to eq "ideas.comments.index root,ideas"
      end
    end

    context "inside a scope with its own middleware" do
      let(:routes) {
        proc {
          use Tag, "root"

          scope ":locale" do
            use Tag, "locale"

            resources :books do
              use Tag, "books"

              member do
                use Tag, "member"
                post "/publish", to: "books.publish"
              end

              resources :reviews
            end
          end
        }
      }

      it "runs the middleware from each enclosing scope, outermost first" do
        expect(routed("GET", "/en/books")).to eq "books.index root,locale"
        expect(routed("GET", "/en/books/1")).to eq "books.show root,locale,books,member"
        expect(routed("POST", "/en/books/1/publish")).to eq "books.publish root,locale,books,member"
        expect(routed("GET", "/en/books/1/reviews")).to eq "books.reviews.index root,locale,books"
      end
    end

    context "inside a nested resources block" do
      let(:routes) {
        proc {
          use Tag, "root"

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
        }
      }

      it "runs the middleware from each enclosing block, outermost first" do
        expect(routed("GET", "/books/1/reviews")).to eq "books.reviews.index root,books"
        expect(routed("GET", "/books/1/reviews/2")).to eq "books.reviews.show root,books,reviews,member"
        expect(routed("POST", "/books/1/reviews/2/approve")).to eq "books.reviews.approve root,books,reviews,member"
      end
    end
  end

  describe "use in a collection block" do
    let(:routes) {
      proc {
        use Tag, "root"

        resources :books do
          collection do
            use Tag, "collection"
            get "/latest", to: "books.latest"
          end
        end
      }
    }

    # The collection block's path prefix (`/books`) starts every path of the resource, so its
    # middleware runs for all of the resource's routes, the same as for `scope "books"`.
    it "runs the middleware for all of the resource's routes" do
      expect(routed("GET", "/books")).to eq "books.index root,collection"
      expect(routed("POST", "/books")).to eq "books.create root,collection"
      expect(routed("GET", "/books/new")).to eq "books.new root,collection"
      expect(routed("GET", "/books/latest")).to eq "books.latest root,collection"
      expect(routed("GET", "/books/1")).to eq "books.show root,collection"
    end
  end
end

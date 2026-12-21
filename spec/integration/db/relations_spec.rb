# frozen_string_literal: true

RSpec.describe "DB / Relations", :app_integration do
  before do
    @env = ENV.to_h
    allow(Hanami::Env).to receive(:loaded?).and_return(false)
  end

  after do
    ENV.replace(@env)
  end

  it "registers nested relations" do
    with_tmp_directory(@dir = Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
            config.logger.stream = File::NULL
          end
        end
      RUBY

      write "app/relations/nested/posts.rb", <<~RUBY
        module TestApp
          module Relations
            module Nested
              class Posts < Hanami::DB::Relation
                schema :posts, infer: true
              end
            end
          end
        end
      RUBY

      ENV["DATABASE_URL"] = sqlite_database_url

      require "hanami/prepare"

      Hanami.app.prepare :db

      # Manually run a migration and add a test record
      gateway = TestApp::App["db.gateway"]
      migration = gateway.migration do
        change do
          create_table :posts do
            primary_key :id
            column :title, :text
          end
        end
      end
      migration.apply(gateway, :up)
      gateway.connection.execute("INSERT INTO posts (title) VALUES ('Hi from nested relation')")

      post = TestApp::App["relations.posts"].to_a[0]
      expect(post[:title]).to eq "Hi from nested relation"
    end
  end

  it "starts once a missing table is created, after a start that failed to infer its schema" do
    with_tmp_directory(@dir = Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
            config.logger.stream = File::NULL
          end
        end
      RUBY

      write "app/relations/posts.rb", <<~RUBY
        module TestApp
          module Relations
            class Posts < Hanami::DB::Relation
              schema :posts, infer: true
            end
          end
        end
      RUBY

      ENV["DATABASE_URL"] = sqlite_database_url

      require "hanami/prepare"

      # The table is missing, so inferring its schema fails each time, as when a relation is
      # added before its migration is run.
      expect { Hanami.app["relations.posts"] }.to raise_error(Sequel::Error, /posts/)
      expect { Hanami.app["relations.posts"] }.to raise_error(Sequel::Error, /posts/)

      gateway = TestApp::App["db.gateway"]
      migration = gateway.migration do
        change do
          create_table :posts do
            primary_key :id
            column :title, :text
          end
        end
      end
      migration.apply(gateway, :up)
      gateway.connection.execute("INSERT INTO posts (title) VALUES ('Migrated at last')")

      expect(Hanami.app["db.rom"].relations[:posts].to_a.map { _1[:title] }).to eq ["Migrated at last"]
      expect(Hanami.app["relations.posts"].to_a.map { _1[:title] }).to eq ["Migrated at last"]
    end
  end

  it "does not register classes that are not ROM relations" do
    with_tmp_directory(@dir = Dir.mktmpdir) do
      write "config/app.rb", <<~RUBY
        require "hanami"

        module TestApp
          class App < Hanami::App
            config.logger.stream = File::NULL
          end
        end
      RUBY

      write "app/relations/posts.rb", <<~RUBY
        module TestApp
          module Relations
            class Posts < Hanami::DB::Relation
              schema :posts, infer: true
            end
          end
        end
      RUBY

      # A class of the app's own making, living alongside the ROM relations
      write "app/relations/cached_posts.rb", <<~RUBY
        module TestApp
          module Relations
            class CachedPosts
            end
          end
        end
      RUBY

      ENV["DATABASE_URL"] = sqlite_database_url

      require "hanami/prepare"

      Hanami.app.prepare :db

      # Manually run a migration and add a test record
      gateway = TestApp::App["db.gateway"]
      migration = gateway.migration do
        change do
          create_table :posts do
            primary_key :id
            column :title, :text
          end
        end
      end
      migration.apply(gateway, :up)
      gateway.connection.execute("INSERT INTO posts (title) VALUES ('Hi from posts relation')")

      post = TestApp::App["relations.posts"].to_a[0]
      expect(post[:title]).to eq "Hi from posts relation"

      expect(TestApp::App["db.rom"].relations.elements.keys).to eq [:posts]
    end
  end
end

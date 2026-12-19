# frozen_string_literal: true

require "uri"

module Hanami
  module Providers
    class DB < Hanami::Provider::Source
      class EnvVars
        # The parts of a database URL, from which the URL can be built.
        #
        # @api private
        Components = Data.define(:scheme, :user, :password, :host, :port, :name) do
          def initialize(scheme: nil, user: nil, password: nil, host: nil, port: nil, name: nil)
            super
          end

          # Returns true if no parts are given.
          def empty?
            to_h.values.none?
          end

          # Returns the database URL built from the parts. Expects a scheme.
          #
          # The scheme is used exactly as it would be written in a full database URL, such as
          # "postgres", "mysql2", "sqlite", or "jdbc:postgresql" on JRuby. The host defaults to
          # localhost, and the port is left to the database driver's default when not given.
          #
          # SQLite has no server to connect to, so its URL is built from the name alone, which is
          # the path to the database file, such as "db/app.sqlite3".
          def url
            case scheme
            when "sqlite"
              "sqlite://#{escaped_name}"
            when "jdbc:sqlite"
              "jdbc:sqlite:#{escaped_name}"
            when /\Ajdbc:/
              "#{scheme}://#{host_and_port}#{path}#{jdbc_query}"
            else
              "#{scheme}://#{"#{userinfo}@" if userinfo}#{host_and_port}#{path}"
            end
          end

          private

          def host_and_port
            "#{host || "localhost"}#{":#{port}" if port}"
          end

          def path
            "/#{escaped_name}" if name
          end

          def userinfo
            if user && password
              "#{escape(user)}:#{escape(password)}"
            elsif user
              escape(user)
            elsif password
              ":#{escape(password)}"
            end
          end

          # JDBC drivers take the user and password as query params rather than userinfo.
          def jdbc_query
            query = URI.encode_www_form({user:, password:}.compact)

            "?#{query}" unless query.empty?
          end

          # Escapes each segment on its own, keeping the slashes in SQLite file paths.
          def escaped_name
            name&.split("/", -1)&.map { escape(_1) }&.join("/")
          end

          def escape(value)
            value.gsub(/[^A-Za-z0-9\-._~]/) { |char| char.bytes.map { format("%%%02X", _1) }.join }
          end
        end
      end
    end
  end
end

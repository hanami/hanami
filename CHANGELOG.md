# Hanami

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Break Versioning](https://www.taoensso.com/break-versioning).

A complete Hanami app is composed of multiple gems. For a complete overview of changes, see also these CHANGELOGs:

[Assets], [Assets JS], [CLI], [Action], [DB], [Mailer], [Minitest],
[RSpec], [Reloader], [Router], [Utils], [View], [Webconsole]

[Assets]: https://github.com/hanami/hanami-assets/blob/main/CHANGELOG.md
[Assets JS]: https://github.com/hanami/hanami-assets-js/blob/main/CHANGELOG.md
[CLI]: https://github.com/hanami/hanami-cli/blob/main/CHANGELOG.md
[Action]: https://github.com/hanami/hanami-action/blob/main/CHANGELOG.md
[DB]: https://github.com/hanami/hanami-db/blob/main/CHANGELOG.md
[Mailer]: https://github.com/hanami/hanami-mailer/blob/main/CHANGELOG.md
[Minitest]: https://github.com/hanami/hanami-minitest/blob/main/CHANGELOG.md
[RSpec]: https://github.com/hanami/hanami-rspec/blob/main/CHANGELOG.md
[Reloader]: https://github.com/hanami/hanami-reloader/blob/main/CHANGELOG.md
[Router]: https://github.com/hanami/hanami-router/blob/main/CHANGELOG.md
[Utils]: https://github.com/hanami/hanami-utils/blob/main/CHANGELOG.md
[View]: https://github.com/hanami/hanami-view/blob/main/CHANGELOG.md
[Webconsole]: https://github.com/hanami/hanami-webconsole/blob/main/CHANGELOG.md

## [Unreleased]

### Added

- Prepare, boot and serve a slice as a Rack app without an `Hanami::App` defined in the process. With no app defined, the outermost slice acts as the app: `Hanami::Slice.app` returns it, and `Hanami::Slice.app?` is true for it. (@parndt in #1614)

### Changed

### Deprecated

### Removed

### Fixed

### Security

[Unreleased]: https://github.com/hanami/hanami/compare/v3.1.0...main

## [3.1.0] - 2026-12-21

### Added

- Add `migrations_table` to the SQL adapter config, to change the name of the table that records which migrations have run. It defaults to `:schema_migrations`. (@sandbergja and @timriley in #1615)

    Set it on the default SQL adapter to apply it to every SQL gateway, or on a single gateway's adapter to apply it to that gateway only. Slices inherit the value from their parent. For a table in a specific schema, give `Sequel[:schema][:table]`.

    ```ruby
    # config/providers/db.rb
    Hanami.app.configure_provider :db do
      # Use this table for every SQL gateway
      config.adapter :sql do |a|
        a.migrations_table = :hanami_migrations
      end

      # Use a different table for the legacy gateway only
      config.gateway :legacy do |gw|
        gw.adapter :sql do |a|
          a.migrations_table = :legacy_migrations
        end
      end
    end
    ```

    If you change this for an existing database, rename its migrations table to match, then run `hanami db structure dump` to update `config/db/structure.sql`. Otherwise `hanami db migrate` will try to run every migration again.

    The `hanami db` commands use this setting. The `#run_migrations` and `#pending_migrations?` methods on a ROM gateway currently do not.

    If you use a custom table, add it to the `except:` list in `spec/support/db/cleaning.rb` (when using hanami-rspec) or `test/support/db/cleaning.rb` (hanami-minitest), so the test database keeps its record of which migrations have run.

- Reload an app's code in place via `Hanami.app.reload`, without restarting the Ruby process. (@afomera and @timriley in #1625, #1672)

    This unloads the app and all its slices, then prepares them again, picking up changes to code, settings, providers, routes and slices themselves. The app class itself is kept, so `run Hanami.app` in `config.ru` continues to work, which means that `config/app.rb` itself is not reloaded.

    To support this, Hanami now loads slice files (such as `config/slices/admin.rb`), `config/routes.rb` and `config/settings.rb` with `load` rather than `require`. Code in these files runs again each time the app is prepared after a reload.

    Configure this with `config.reloading.enabled`, which defaults to `true` in development and `false` in all other environments. When it is `false`, `Hanami.app.reload` raises a `Hanami::SliceLoadError`.

    Set `config.reloading.watch_dirs` to choose the directories that hanami-reloader watches for changes. Use this to reload the app when files change in a directory outside the default `app/`, `config/`, `lib/` and `slices/`, such as one loaded by a provider with its own Zeitwerk loader: `config.reloading.watch_dirs += ["auth_app"]`.

    For this, require dry-system 1.3 or later.
- Add `member` and `collection` blocks to `resources` in routes. (@timriley in #1646, #1669, #1677)

    Routes in a `member` block are for a single member, and receive the resource's ID as `:id`, the same as its `show` route. Other routes inside a `resources` block receive it as `:<name>_id`, which suits nested child resources. For example, `resources :books do member do post "/publish", to: "books.publish", as: :publish end end` gives `POST /books/:id/publish`, named `book_publish`.

    Routes in a `collection` block are for the resource's collection rather than a single member. For example, `resources :books do collection do get "/latest", to: "books.latest", as: :latest end end` gives `GET /books/latest`, named `books_latest`.

    Middleware added with `use` in a `member` block runs for `show`, `edit`, `update`, `destroy` and the routes in the block. In a `collection` block, it runs for `index`, `new`, `create` and the routes in the block. Middleware from the `resources` block runs first, then middleware from a `member` or `collection` block, whatever their order in the routes file.

    `member` and `collection` blocks must be directly inside a plural `resources` block. Elsewhere, including inside a `scope` within the `resources` block, they raise an `ArgumentError`.
- Add `#slice` to `Hanami::Router::NotFoundError` and `Hanami::Router::NotAllowedError`, returning the slice whose router could not match the request. Error handling such as the hanami-webconsole detailed error page uses this to list the slice's routes. (@afomera in #1624)
- Load settings from `config/settings/default.yml` and `config/settings/[HANAMI_ENV].yml`, via the new `Hanami::Settings::YAMLFileStore`. Values in `ENV` continue to take precedence. (@aaronmallen in #1627)
- Make `Hanami::Settings::EnvStore` public API, for use when building your own `config.settings_store`. (@timriley in #1670)
- Apply sensible SQLite pragmas to every connection for apps using SQLite, via hanami-db's `Hanami::DB::SQLite::Pragmas`: `journal_mode = wal`, `synchronous = normal`, `mmap_size` of 128MiB, `journal_size_limit` of 64MiB and `cache_size = 2000`. (@cllns in #1637, @timriley via hanami/hanami-db#28)

    These are given to Sequel as `connect_sqls`. Any `connect_sqls` you provide via a gateway's `connection_options` run after these, so your own pragmas take precedence. To opt out, call `skip_defaults :connect_sqls` (or `skip_defaults` for all defaults) in your SQL adapter config:

    ```ruby
    # config/providers/db.rb
    Hanami.app.configure_provider :db do
      config.adapter :sql do |a|
        a.skip_defaults :connect_sqls
      end
    end
    ```

    Existing SQLite apps will switch to WAL mode on upgrade. WAL mode is persisted in the database file, and SQLite creates `-wal` and `-shm` files beside the database while it is in use.

    Switching to WAL mode writes to the database file, which a read-only connection cannot do. For gateways using `connection_options readonly: true`, Hanami leaves out the `journal_mode` pragma. Hanami does not detect `?readonly=true` in a database URL, however. A gateway made read-only this way, on a database that is not already in WAL mode, will fail to connect with `SQLite3::ReadOnlyException: attempt to write a readonly database`. Give `readonly: true` in `connection_options` instead, or skip the defaults for that gateway:

    ```ruby
    # config/providers/db.rb
    Hanami.app.configure_provider :db do
      config.gateway :archive do |gw|
        gw.adapter :sql do |adapter|
          adapter.skip_defaults :connect_sqls
        end
      end
    end
    ```

    Note: this skips all of the default pragmas. You may want to add back the ones that help reads, like `mmap_size` and `cache_size`, which the example above does not set. Add them via `connect_sqls` in the gateway's `connection_options`.
- Build a database URL from separate env vars when no `DATABASE_URL` is given: `DATABASE_SCHEME` (required), `DATABASE_USER`, `DATABASE_PASSWORD`, `DATABASE_HOST` (defaulting to `localhost`), `DATABASE_PORT` and `DATABASE_NAME`. These follow the same slice prefix and gateway suffix rules as `DATABASE_URL`, such as `MAIN__DATABASE_HOST` or `DATABASE_HOST__EXTRA`. For SQLite, `DATABASE_NAME` is the path to the database file. A `database_url` configured for a gateway in `config/providers/db.rb` takes precedence over all env vars. (@aaronmallen in #1621, @timriley in #1679)
- Translate Dry Validation contract error messages using the slice's i18n, following its translation files, default locale and current locale. Contracts defined in a slice namespace, as well as contracts given to actions via `params do` or `contract do` blocks, use the same `dry_validation.errors` keys as Dry Validation's own I18n backend, falling back to Dry Validation's bundled English messages. Requires dry-validation 1.12 or later. Set `config.messages.backend = :yaml` on a contract to opt out. (@parndt in #1662)
- When `hanami` is required, check that first-party gems (hanami-action, hanami-view, etc.) share the hanami gem's major.minor version, raising a `Hanami::GemVersionError` when they don't. Set `HANAMI_SKIP_GEM_VERSION_CHECK=1` to skip the check. Outside a bundle, `Hanami.bundled?` activates Hanami's own gems only at a version on the same major.minor as hanami, rather than the latest installed version, so commands like `hanami new` work when other versions of these gems are installed. (@parndt in #1661, @timriley in #1671)
- Add a `multiple: true` option to `f.check_box`, for check boxes that let users choose several values for one field. For example, `f.check_box("book.languages", value: "en", multiple: true)` gives `name="book[languages][]"` and `id="book-languages-en"`, so you can point a label at it with `f.label("English", for: "book.languages.en")`. The check box is checked when the field's value is an array that contains its value (compared as strings, so integer values match string params). It has no hidden "unchecked" field. `multiple: true` requires `value:`, and does not take `checked_value:` or `unchecked_value:`. The existing form, with an explicit `name: "book[languages][]"`, still works. (@timriley in #1675)
- Support JRuby. Recognize JDBC database URLs (`jdbc:sqlite:`, `jdbc:postgresql:`, `jdbc:mysql:`) in the db provider, and raise a helpful error when the matching JDBC gem (`jdbc-sqlite3`, `jdbc-postgres` or `jdbc-mysql`) is missing. (@parndt in #1617, @timriley in #1640, #1641, #1667)
- Check the `HANAMI_APP_PATH` env var to load the Hanami app class from a file other than `config/app.rb`, such as `HANAMI_APP_PATH=app/hanami.rb`. This is useful for apps that combine Hanami with another framework. A relative path is found from the current directory only. Unlike `config/app.rb`, Hanami does not look for it in parent directories. (@sandbergja in #1665)

### Changed

- **Breaking:** Middleware added with `use` inside a `scope`, `slice`, `resources`, `member` or `collection` block in your routes now runs only for the routes defined in that block, after the router chooses the route. Previously, it ran before routing, for every request whose path started with the block's path. Middleware from `config.middleware`, and `use` outside any block, still runs before routing. (@timriley in #1677 and 891e270e)

  - Middleware in a block can't send a request to a different route. If it changes the request method, the app responds with 405. Put middleware that should affect routing, such as `Rack::MethodOverride`, in `config.middleware`.
  - For a request that matches no route, the middleware of the deepest block matching the path still runs. So authentication in `scope "admin"` also covers unknown paths under `/admin`.
  - Blocks with the same path share their middleware.
  - `use` at the top of a slice's `config/routes.rb` runs after routing when the app includes the slice with `slice`.
- **Breaking:** Name the params for routes nested under `resources` after the resource name, rather than its `path:`. `resources :cafes, path: "coffee-shops" do resources :reviews end` now gives `/coffee-shops/:cafe_id/reviews`. Previously, a `path:` with a dash or a slash gave an invalid param name, and the nested routes did not match any request. Apps that use a `path:` and read the old param name (for example, `article_id` for `resources :posts, path: "articles"`) will need to read the new name (`post_id`). (@timriley in #1643)
- Dry Validation contracts in a slice, and those given to actions as `params do`/`contract do` blocks, now give error messages in the slice's current locale (falling back to English) rather than always in English. Set `config.messages.backend = :yaml` on a contract to keep the previous behaviour. (@parndt in #1662)
- Respond with a 422 status for an invalid CSRF token (`Hanami::Action::InvalidCSRFTokenError`) when `config.render_errors` is enabled, rather than a 500. If the app has no `public/422.html`, the response has a plain text body. (@timriley in #1673)
- Give radio buttons from `f.radio_button` a default `id`, made from the field id and the value. For example, `f.radio_button("book.category", "Non-Fiction")` now has `id="book-category-non-fiction"`. Point a label at it with `f.label("Non-fiction", for: "book.category.non-fiction")`. Pass `id:` to use a different id, or `id: nil` for no id. (@timriley in #1673)
- Format `Date`, `Time` and `DateTime` values in `f.date_field`, `f.datetime_local_field`, `f.time_field`, `f.month_field` and `f.week_field` the way browsers expect. For example, a `Time` value in `f.datetime_local_field` is now `2024-01-01T10:00`, not `2024-01-01 10:00:00 +1000` (which browsers reject, and would show as empty). You no longer need to pass a formatted `value:`, so after a failed form submission the field keeps what the user typed. String values (including request params) are not changed. (@timriley in #1675)
- Give the slice, rather than its config, to `Hanami::Webconsole::Middleware`. (@timriley in #1658)
- With `config.db.configure_from_parent` (the default), a slice's database URLs now come from its parent's gateways. Previously, a slice found its URLs only in ENV vars, so a slice failed to start when its parent had a `database_url` configured in `config/providers/db.rb` and no matching ENV var was set. (@timriley in #1682)

    Each of a slice's gateways now finds its URL in this order:

    1. A `database_url` configured in the slice's own provider
    2. The slice's own prefixed ENV vars, such as `MAIN__DATABASE_URL` or `MAIN__DATABASE_NAME`
    3. The `database_url` of the parent's gateway with the same name

    Slices no longer read unprefixed ENV vars such as `DATABASE_URL` themselves. They get these through their parent, which reads them in finding its own URL.

    This means a slice now uses the same database as its parent unless you give the slice its own URL. Before, a slice would use `DATABASE_URL` even when its parent had a different `database_url` configured. Nested slices now use their parent slice's URL, such as from `ADMIN__DATABASE_URL`, rather than skipping to `DATABASE_URL`.

    A slice still gets only the gateways it configures itself or that its own ENV vars give. It does not get the parent's other gateways.

    A slice's own component vars now also take precedence over unprefixed complete URLs. With `MAIN__DATABASE_NAME=main` and `DATABASE_URL` both set, the `main` slice now uses a URL built from its own `MAIN__DATABASE_NAME`. Previously, it ignored `MAIN__DATABASE_NAME` and used `DATABASE_URL`. A URL built from component vars needs a scheme, so if you set slice-prefixed component vars like this without a `DATABASE_SCHEME` (or `MAIN__DATABASE_SCHEME`), your slice will now raise an error until you set one. Slices with `config.db.configure_from_parent = false` still read unprefixed ENV vars, and now also read `DATABASE_URL__DEFAULT`.

### Deprecated

- Deprecate `f.datetime_field`. HTML no longer has a `datetime` input type, so browsers show it as a plain text field. Use `f.datetime_local_field` instead. `f.datetime_field` will be removed in a future version. (@timriley in #1673)

### Removed

- **Breaking:** Remove `path_prefix:` from `config.middleware.use`. A prefix other than `"/"` now raises a `Hanami::UnsupportedMiddlewareSpecError`. Call `use` inside a `scope` or `slice` block in your routes instead. (@timriley in #1677)
- Remove the `inspector:` argument from `Hanami::Slice.router`, since Hanami Router no longer uses an inspector. To list a slice's routes, call `#routes` on its router. (@afomera in #1624)

### Fixed

- Load only a slice's configured translation files into its default `i18n` backend. Previously, the backend also loaded the files in the global `I18n.load_path` on its first lookup, and these could override the slice's own translations. (@timriley in #1664)

    If you added translation files to `I18n.load_path` and used them via the `i18n` component, add them to your i18n config instead. Use `config.i18n.load_path` for a single slice, or `config.i18n.shared_load_path` for every slice:

    ```ruby
    # config/app.rb
    config.i18n.shared_load_path += ["config/locales/**/*.yml"]
    ```

    Calling `I18n.t` directly on the global `I18n` module still uses `I18n.load_path`, as before.

    Calling `reload!` on the `i18n` component also now reloads the slice's translation files, rather than replacing them with the files in the global `I18n.load_path`. To use files from a gem, add their paths to `config.i18n.load_path` or `config.i18n.shared_load_path`.
- Add middleware given `before:` just before the named middleware, in both `config.middleware.use` and `use` in your routes. Previously, unless the named middleware was first, the new middleware was added one place too early. For example, with `A`, `B` and `C` added, `use X, before: C` gave `A, X, B, C` rather than `A, B, X, C`. (@timriley in #1677)
- Run middleware added with `use` in a `resources` block for all the resource's routes, including `index` and `create`. Previously this middleware ran only for paths below the resource's ID segment, such as `/books/new` and `/books/1`, so `GET /books` and `POST /books` skipped it. (@timriley in #1677)
- **Possibly breaking:** Use the `as:` option of `resources` for all the resource's route names, and pass it through the inflector in the same way as the resource name. Previously `as:` was used exactly as given, and not for every route. Now, member routes and routes nested under the resource use its singular form, and the index and create routes use its plural form. (@timriley in #1643)

    For example, `resources :books, as: :publications` now gives `publication`, `new_publication` and `edit_publication` for member routes, and `publication_reviews` rather than `book_reviews` for nested routes. The index route keeps its own `publications` name, instead of being overwritten by the show route. `resources :items, as: :data` gives `datum`, `edit_datum` and `datum_reviews`, and `data` for the index route. To change how a name is inflected, add a custom inflection with `config.inflections` in your app.
- Give the index and create routes of `resources` with an uncountable name (like `news`) a name with an `_index` suffix (`news_index`). Previously these shared the `news` name with the show route, which left the index route without a usable name. (@timriley in #1643)
- In the test env, use a test database for database URLs configured with `gw.database_url` in `config/providers/db.rb`, not only for URLs from env vars. For example, `postgres://localhost/my_app` becomes `postgres://localhost/my_app_test`. (@timriley in #1681)
- Name routes nested under a singular `resource` using the resource's name as given, matching the resource's own routes. `resource :settings do resources :items end` now gives `settings_items` rather than `setting_items`. (@timriley in #1643)
- Handle errors raised in views and templates during auto-render in the same way as errors raised in the action. These errors are now instrumented, and the action's `config.handle_exception` mappings now apply to them. Previously, these errors skipped the action's exception handling. (@katafrakt in #1660)
- Apply slice config to actions and views that inherit directly from `Hanami::Action` or `Hanami::View`. Previously these missed every setting the slice shared with the app, such as default headers and accepted formats. (@parndt in #1656)
- Resolve the `routes` helper in slice view contexts from the app, so views and actions in a slice generate the same named paths. (@aaronmallen in #1630)
- Generate content security policy nonces from the config of the slice whose router serves the request, rather than the app's. Previously a slice served through its own `rack_app` used the app's nonce generator. (@parndt in #1653)
- In request logs, include body params parsed by actions (such as from JSON request bodies). Parsed body params were missing from logs in Hanami 3.0 when body parsing moved into Hanami Action. (@timriley in #1649)
- Use the app name as the `progname` when logging a request error. Previously the exception message was the `progname`, so a log entry for `raise "boom"` started with `[boom] [ERROR]` in development, and had `"progname":"boom"` in production JSON logs. For this, Hanami now requires dry-logger 1.4 or later. (@timriley in #1678)
- Register Hanami's first-party provider sources when `Hanami::Slice` loads, rather than when a slice is prepared. This allows `configure_provider` to be called within an app or slice class body. (@timriley in #1636)
- Configure a slice's provider registrar when the slice class is defined rather than when it is prepared. Calling `register_provider` from within a slice class body previously left the slice with Dry System's default registrar, leading to errors when the slice was prepared. (@timriley in #1636)
- Apply adapter config from a parent's gateway (such as `gw.adapter :sql { |a| a.extension :foo }`) to slices that use the same gateway and database. Previously, slices ignored this config whenever the parent also had default adapter config (`config.adapter :sql { ... }`). A slice that configures the adapter itself still uses its own config. (@timriley in #1615)
- Build `logger` and `inflector` providers registered on a slice from the slice's own config, rather than the app's. (@parndt in #1613)
- Start a provider again on its next use after its start raised an error. Previously the provider never started again, and resolving its components raised a `KeyError` that hid the original error. For example, in `hanami console` with a relation whose table was not yet migrated, resolving the relation raised `key not found: "relations.posts"` even after the migration was run, until the console was restarted. The same happened to every request after a code reload. This needs dry-system 1.3.1 or later. (@timriley in #1684)
- Allow subclasses of `Hanami::Action`, `Hanami::View`, `Dry::Operation` and other Hanami-integrated classes to be defined before the Hanami app is defined. Previously, this raised a `Hanami::ComponentLoadError`, which could break gems that define such subclasses when they are required. Hanami now leaves these early subclasses unconfigured, and continues to configure any classes later defined within a slice's namespace. (@timriley in #1666)
- Return `false` from `Hanami::Slice.app?`, rather than raising `Hanami::AppLoadError`, when no app is defined. (@parndt in #1612)
- Detect already-activated gems in `Hanami.bundled?` when running outside of Bundler. Previously, gems like `rack` that were activated as a dependency of another gem were reported as missing, leaving `rack.monitor` unregistered and causing every request to return a 500 error. (@maksim-romanov in #1639)
- Register only ROM classes from the `relations`, `db/commands` and `db/mappers` directories, leaving any other classes in those directories untouched. (@aaronmallen in #1629)
- Raise a helpful error when the `pg` gem is missing for `postgresql://` database URLs, as already happened for `postgres://` URLs. (@parndt in #1647)
- Select the matching options in a multiple `f.select` when the field's value is an array, from either request params or form values. Option values and field values are now compared as strings, so integer option values match string params. (@timriley in #1673)
- When calling `helpers.form_for` inside a part, use the part as the default form values, as already documented. For example, `helpers.form_for("post", ...)` inside a post part fills the fields from the part. Request params still take priority. (@timriley in #1673)
- In `f.image_button`, keep relative URLs, such as `"/images/button.png"` or a URL from `asset_url`. Previously these gave an empty `src`. `f.image_button` now escapes its source URL but no longer changes it, the same as `image_tag`. (@timriley in #1673)
- Keep the value of `f.url_field` when it has no `http`, `https` or `mailto` scheme, such as `"example.com"`. Previously the field was empty, so saving an edit form could erase the stored value. The value is still escaped. (@timriley in #1673)
- In development and test request logs, escape control characters (such as newlines and terminal escape codes) in the request path and client IP. Previously these were logged as given, so a crafted path or `X-Forwarded-For` header could add fake log lines or change the terminal's output. Production JSON logs were not affected. (@timriley in #1680)

### Security

- Raise an `ArgumentError` from `form_for` when its URL uses a `javascript:` or `data:` scheme, since this would run script when the form is submitted. Schemes are found the way browsers find them, ignoring case, tabs, newlines and leading control characters. To allow such a URL, mark it as HTML safe. (@timriley in #1673)
- When a database gem is missing, give only the database URL's scheme in the error message, rather than the full URL, which may contain credentials. (@timriley in #1670)

[3.1.0]: https://github.com/hanami/hanami/compare/v3.0.0...v3.1.0

## [3.1.0.rc1.1] - 2026-11-27

Pre-release. All changes are included in the 3.1.0 notes above. See the [3.1.0.rc1.1 CHANGELOG](https://github.com/hanami/hanami/blob/v3.1.0.rc1.1/CHANGELOG.md) for the notes as released.

[3.1.0.rc1.1]: https://github.com/hanami/hanami/compare/v3.0.0...v3.1.0.rc1.1

## [3.1.0.rc1] - 2026-11-27

Pre-release. All changes are included in the 3.1.0 notes above. See the [3.1.0.rc1 CHANGELOG](https://github.com/hanami/hanami/blob/v3.1.0.rc1/CHANGELOG.md) for the notes as released.

[3.1.0.rc1]: https://github.com/hanami/hanami/compare/v3.0.0...v3.1.0.rc1

## [3.0.3] - 2026-11-24

### Security

- Change the default `config.logger.filters` to `["passw", "secret", "token", "_key", "crypt"]`. With the substring matching in dry-logger 1.3, these filter any key containing these words, ignoring case, such as `password_confirmation`, `client_secret`, `_csrf_token`, `api_key` and `encrypted_password`. To filter more keys, append to `config.logger.filters`. To match a short key exactly, use a regexp such as `/\Apin\z/`. (@timriley in #1657)
- Require dry-logger 1.3 or later, which the new default log filters depend on. To keep the previous defaults, set `config.logger.filters = %w[_csrf password password_confirmation]`. (@parndt in GHSA-2v2m-5qwc-qhpw)
- Escape every non-numeric interpolation value in HTML translations. Previously only Strings were escaped, so Arrays and Hashes from request params, Symbols, and view parts were inserted unescaped. (@parndt in GHSA-gc77-6753-x6mr)

[3.0.3]: https://github.com/hanami/hanami/compare/v3.0.2...v3.0.3

## [3.0.2] - 2026-08-21

### Fixed

- Prefer response exposures over request params when preparing input for the view as part of an action auto-rendering. Also drop the `format`, `context` and `layout` request params before auto-rendering, since these are options for the view itself, and a request should not control how the view renders. (@timriley in #1620)

[3.0.2]: https://github.com/hanami/hanami/compare/v3.0.1...v3.0.2

## [3.0.1] - 2026-07-03

### Fixed

- Only configure template for mailer classes if hanami-view is bundled. (@katafrakt in #1611)

[3.0.1]: https://github.com/hanami/hanami/compare/v3.0.0...v3.0.1

## [3.0.0] - 2026-06-30

### Added

- Integrate hanami-mailer gem when bundled. (@timriley in #1597, #1600, #1606, #1609)

    Load templates from `templates/mailers/`. Register a `"mailers.delivery_method"`, which is either an SMTP mailer when `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_AUTHENTICATION` env vars are present. These can also be prefixed with a slice name. Register a test delivery always in the test env, and also in other envs when the env vars are absent.
- Integrate i18n gem when bundled. (@timriley in #1562, #1589, #1590, #1591, #1592, #1593)

    Register an `"i18n"` component in each slice, which may be configured via `config.i18n` or a dedicated `:i18n` provider. Load translations from `config/i18n/` within each slice. Load shared translations from `config/i18n/shared/` at the app-level only. Bundle default English translations for `#localize`. Make helpers available in views and actions, which also prefix relative keys (with a leading ".") with their own dot-delimited template or action names.
- Wrap the configured app logger with `Hanami::UniversalLogger`, to provide a consistent logging interface regardless of the underlying logger. The app can now be depended upon to support (1) structured logging via keyword args passed to log methods, and (2) tagged logging via `#tagged`. (@timriley in #1567, #1568, #1608)
- Allow the built-in logger to be further configured in a `config/providers/logger.rb` provider file, useful for calling arbitrary methods on the logger, like adding backends. (@timriley in #1608)

    ```ruby
    Hanami.app.configure_provider :logger do
      before :start do
        logger.add_backend(
          stream: Hanami.app.root.join("log", "payments.log"),
          log_if: -> entry { entry.tag?(:payments) }
        )
      end
    end
    ```
- Support `HANAMI_LOG_LEVEL` env var to set the log level (e.g. `HANAMI_LOG_LEVEL=warn bundle exec hanami server`). Takes precedence over `config.logger.level` set in `config/app.rb`. (@cllns in #1580)
- Add `config.db.log_level` setting, for changing the log level for SQL logs. (@katafrakt in #1587)
- New setting `:default_template_engine` that sets which template engine should be used by default when doing `hanami generate`. (@katafrakt in #1564)
- Add `Hanami::Settings::CompositeStore`, which can be used to chain setting lookups from multiple stores. (@aaronmallen in #1572)
- Add `Hanami::Slice.with_slices`, returning the slice and all its nested slices. (@timriley in #1604)

### Changed

- Default to memoizing all components, except in test env. Opt out for some or all components via `config.no_memoize`. (@timriley in #1573, #1599)
- Colorize logs by default in development env. (@timriley in #1566)
- Emit structured log entries for SQL queries, formatted consistently with request logs. (@timriley in #1569)
- Syntax highlight SQL in logs when the rouge gem is bundled. (@timriley in #1570, #1607)
- Colorize web request logs. (@timriley in #1571)
- Change default log level for SQL (and other database) statements from `:info` to `:debug`. (@katafrakt in #1595)
- Raise a helpful error message when the `Slice.call` Rack entrypoint is called and no routes are available. (@sandbergja in #1586)
- Apply extensions to hanami-action gem rather than hanami-controller (which is now retired). (@cllns in #1582)
- Redesign the new app welcome screen to match our new Hanakai visuals. (@makenosound in #1598)
- Require Ruby 3.3 or newer.

### Removed

- Remove default body parsing middleware. This functionality has moved into Hanami Action. (@timriley in #1575)

[3.0.0]: https://github.com/hanami/hanami/compare/v2.3.2...v3.0.0

## [3.0.0.rc1] - 2026-06-16

### Added

- Integrate hanami-mailer gem when bundled. (@timriley in #1597, #1600)

    Load templates from `templates/mailers/`. Register a `"mailers.delivery_method"`, which is either an SMTP mailer when `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_AUTHENTICATION` env vars are present. These can also be prefixed with a slice name. Register a test delivery always in the test env, and also in other envs when the env vars are absent.
- Integrate i18n gem when bundled. (@timriley in #1562, #1589, #1590, #1591, #1592, #1593)

    Register an `"i18n"` component in each slice, which may be configured via `config.i18n` or a dedicated `:i18n` provider. Load translations from `config/i18n/` within each slice. Load shared translations from `config/i18n/shared/` at the app-level only. Bundle default English translations for `#localize`. Make helpers available in views and actions, which also prefix relative keys (with a leading ".") with their own dot-delimited template or action names.
- Wrap the configured app logger with `Hanami::UniversalLogger`, to provide a consistent logging interface regardless of the underlying logger. The app can now be depended upon to support (1) structured logging via keyword args passed to log methods, and (2) tagged logging via `#tagged`. (@timriley in #1567, #1568)
- Support `HANAMI_LOG_LEVEL` env var to set the log level (e.g. `HANAMI_LOG_LEVEL=warn bundle exec hanami server`). Takes precedence over `config.logger.level` set in `config/app.rb`. (@cllns in #1580)
- Add `config.db.log_level` setting, for changing the log level for SQL logs. (@katafrakt in #1587)
- New setting `:default_template_engine` that sets which template engine should be used by default when doing `hanami generate`. (@katafrakt in #1564)
- Add `Hanami::Settings::CompositeStore`, which can be used to chain setting lookups from multiple stores. (@aaronmallen in #1572)

### Changed

- Default to memoizing all components, except in test env. Opt out for some or all components via `config.no_memoize`. (@timriley in #1573, #1599)
- Colorize logs by default in development env. (@timriley in #1566)
- Emit structured log entries for SQL queries, formatted consistently with request logs. (@timriley in #1569)
- Syntax highlight SQL in logs when the rouge gem is bundled. (@timriley in #1570)
- Colorize web request logs. (@timriley in #1571)
- Change default log level for SQL (and other database) statements from `:info` to `:debug`. (@katafrakt in #1595)
- Raise a helpful error message when the `Slice.call` Rack entrypoint is called and no routes are available. (@sandbergja in #1586)
- Apply extensions to hanami-action gem rather than hanami-controller (which is now retired). (@cllns in #1582)
- Redesign the new app welcome screen to match our new Hanakai visuals. (@makenosound in #1598)
- Require Ruby 3.3 or newer.

### Removed

- Remove default body parsing middleware. This functionality has moved into Hanami Action. (@timriley in #1575)

[3.0.0.rc1]: https://github.com/hanami/hanami/compare/v2.3.2...v3.0.0.rc1

## [v2.3.2] - 2025-12-04

### Fixed

- Support the newly released Bundler v4 by removing upper version bound our dependency on it. Require at least Bundler 2.0 as well. (@timriley in #1559)

[v2.3.2]: https://github.com/hanami/hanami/compare/v2.3.1...v2.3.2

## [v2.3.1] - 2025-11-14

### Fixed

- Fix a circular require warning when loading router extensions. (@timriley in #1556)

## [v2.3.0] - 2025-11-12

### Added

- Add `resources` and `resource` methods to the routes DSL. (@afomera and @timriley in #1542 and #1548)

  ```ruby
  resources :users
  # Generates:
  # GET    /users          users.index
  # GET    /users/new      users.new
  # POST   /users          users.create
  # GET    /users/:id      users.show
  # GET    /users/:id/edit users.edit
  # PATCH  /users/:id      users.update
  # DELETE /users/:id      users.destroy

  resource :profile
  # Generates (singular, no index):
  # GET    /profile/new    profile.new
  # POST   /profile        profile.create
  # GET    /profile        profile.show
  # GET    /profile/edit   profile.edit
  # PATCH  /profile        profile.update
  # DELETE /profile        profile.destroy
  ```

### Changed

- Enable body parsing middleware by default. (@timriley in #1549)

  This will parse multipart form upload bodies in requests with content type of `multipart/form-data`, and JSON bodies in requests with content types of `application/json` or `application/vnd.api+json`.
- For standard logging, use block-based API to provide log payloads, so that log payloads are not generated if the log severity is less than the configured log level. (@p8 in #1550)

### Fixed

- Avoid errors when eagerloading Zeitwerk (or when running `bin/rails zeitwerk:check` if your Hanami app is embedded within Rails) by skipping autoloading for extension files that may depend on non-installed gems. (@timriley in #1498)
- Only extend `Dry::Operation` for Hanami’s database layer when the hanami-db gem is bundled. (@timriley in #1490)
- Address deprecation warnings from previous usage of `JSON.fast_generate`. (@krzykamil in #1546)

## [v2.3.0.beta2] - 2025-10-17

### Changed

- Use updated API for `config.actions.formats`. (@timriley in #1544)
- Show relative paths in `MissingActionError`. (@kyleplump and @timriley in #1445)

### Removed

- View context `settings` has been removed and is no longer accessible from templates. (@baweaver in #1536)

## [v2.3.0.beta1] - 2025-10-03

### Added

- Add `config.console` settings to app. Set an alternative engine with e.g. `config.console.engine = :pry` (`:irb` is default). Add your own methods to the console with `config.console.include MyModule, AnotherModule`. (@alassek in #1540)
- Support optional nonce in Rack requests, CSP header rules and view helpers (@svoop in #1500)
- Check `ENV["APP_ENV"]` for the Hanami env if `ENV["HANAMI_ENV"]` is not set. The order of environment variable checks is now `HANAMI_ENV`->`APP_ENV`->`RACK_ENV` (@svoop in #1487).

### Changed

- Support both Rack v2 and v3. (@kyleplump in #1493)
- Support single-character slice names. (@aaronmallen in #1528)

### Fixed

- Allow `include Deps` to be used in `Hanami::DB::Repo` subclasses. (@wuarmin in #1523)
- Properly infer root relations for deeper `Hanami::DB::Repo` subclasses, such as in slices. (@wuarmin in #1478)
- Delay loading `config/routes.rb` until after autoloading is setup, which means you can access your constants there. (@timriley in #1539)
- Avoid warning from referencing deprecated `URI::DEFAULT_PARSER`. (@wuarmin in #1518)

## v2.2.1 - 2024-11-12

### Changed

- [Tim Riley] Depend on matching minor version of hanami-cli (a version spec of `"~> 2.2.1"` instead of `"~> 2.2"`). This ensures that future bumps to the minor version of hanami-cli will not be inadvertently installed on user machines (#1471)

### Fixed

- [Tim Riley] Allow base operation class to load when a Hanami app is generated with `--skip-db` (i.e. when the "rom-sql" gem is not in the bundle) (#1475)

## v2.2.0 - 2024-11-05

### Changed

- [Tim Riley] Depend on dry-system v1.1, the stable release featuring the changes supporting the provider improvements introduced in beta1 and beta2 (#1467)
- [Tim Riley] Added specific "json" gem dependency to gemspec in order to suppress bundled gem deprecation warnings appearing in Ruby 3.3.5 (#1469)

## v2.2.0.rc1 - 2024-10-29

### Added

- [Adam Lassek] Add `#connection_options` to db gateways. These are a hash of options that will be passed to the lower-level driver when the gateway connects. For SQL databases, this means [Sequel's connection options](https://sequel.jeremyevans.net/rdoc/files/doc/opening_databases_rdoc.html) (#1450)
- [Adam Lassek] Automatically configure `Dry::Operation` subclasses within Hanami apps for `transaction` support using the app's ROM container. (#1456)

### Changed

- [Tim Riley] Apply config from matching gateways in parent slices (#1459)
- [Tim Riley] Remove `config.any_adapter` from DB provider (#1459)

## v2.2.0.beta2 - 2024-09-26

### Added

- [Tim Riley] Support multiple gateways within each slice's `:db` provider (#1452)
- [Tim Riley] Register ROM commands and mappers in `db/commands/` and `db/mappers/`. Support registration of components from deeply nested files within these directories. (#1448)
- [Adam Lassek, Tim Riley] Make `slice` available inside providers (as an alias for `target`) (#1446)

### Changed

- [Tim Riley] Register deeply nested relation files with ROM (#1448)
- [Kyle Plump] Raise helpful error when preparing `:db` provider if the relevant driver gem for the configured database type is not installed (#1453)
- [Sean Collins] Remove "disabled" attribute on the `<option>` generated via the `select` helper's `prompt:`, so it shows properly on the select box in the browser (#1444)

## v2.2.0.beta1 - 2024-07-16

### Added

- [Tim Riley, Adam Lassek] Introduce database layer
- [Adam Lassek] Add `Hanami::Slice.app?`, returning false for slices and true for the app (#1399)
- [Tim Riley] Add `Slice#registered?`, an additional method delegating to the internal container. Returns true only if a component is already registered for the given, without triggering lazy loading (#1382)

### Changed

- [Tim Riley] `target` inside providers is now the slice itself, instead of the slice's internal container (#1382)
- Drop support for Ruby 3.0

### Fixed

- [Damian C. Rossney] Allow form `label` helper to receive a symbol (#1423)
- [Damian C. Rossney] Fix invalid input names generated when using form `fields_for_collection` helper (#1421)
- [Tim Riley] Fix dry-logger compatibility check for versions of dry-logger >= 1.0.4 (#1384)

## v2.1.1 - 2024-05-12

### Fixed

- [Tim Riley] Ensure Rack logging continues to work when upgrading to dry-logger 1.0.4 (#1384)

## v2.1.0 - 2024-02-27

### Changed

- [Pat Allan] Pass keyword arguments through to configured middleware
- [Tim Riley] Expect underscored slice names in `public/assets/` to avoid naming conflicts with nested asset entry points. In this arrangement, an "admin" slice will have its assets compiled into `public/assets/_admin/`.

## v2.1.0.rc3 - 2024-02-16

### Changed

- [Tim Riley] Return `nil` when setting content via `#content_for` on the app's view context. This
  allows it to be used with template output tags (such as ERB's `<%=`) that capture a block for the
  given content. (#1369)

### Fixed

- [Tim Riley] Ensure assets Rake task for Heroku works (#1368)

## v2.1.0.rc2 - 2023-11-08

### Changed

- [Tim Riley] Enable `config.render_detailed_errors` in development mode only by default. (#1365)
- [Tim Riley] Remove current_path from context (#1362)

## v2.1.0.rc1 - 2023-11-01

### Added

- [Aaron Moodie & Tim Riley] Render a welcome page when no routes are defined (#1353)
- [Luca Guidi] Allow _Method Override_ by default, by mounting `Rack::MethodOverride` middleware. (#1344)

### Fixed

- [Luca Guidi] Ensure compatibility with Ruby Logger from stdlib (#1352)

### Changed

- [Philip Arndt] Add support for a slice's class definition file to exist inside either `config/slices/[slice_name].rb` or `slices/[slice_name]/config/slice.rb`, in that order of precedence, so that a slice can provide its own definition which the app, or the slice's parent slice if that exists, can override if needed.
- [Tim Riley] Use `helpers` prefix to access helper methods from view parts (e.g. `helpers.format_number`)
- [Tim Riley] Make it possible to directly initialize view parts to ease their unit tests (#1357)
- [Tim Riley] Remove short names for assets helpers (#1356):
  - Keep `javascript_tag` (remove `javascript` and `js` aliases)
  - Keep `stylesheet_tag` (renamed from `stylesheet_link_tag`; remove `stylesheet` and `css` aliases)
  - Keep `favicon_tag` (renamed from `favicon_link_tag`; remove `favicon` alias)
  - Keep `image_tag` (remove `image` alias)
  - Keep `video_tag` (remove `video` alias)
  - Keep `audio_tag` (remove `audio` alias)

## v2.1.0.beta2.1 - 2023-10-04

### Added

- [Tim Riley, Luca Guidi] Added assets helpers aliases (#1319, #1339):
  - Added `#js` and `#javascript_tag` as alias for `#javascript`
  - Added `#css` and `#stylesheet_link_tag` as alias for `#stylesheet`
  - Added `#image_tag` as alias for `#image`
  - Added `#favicon_link_tag` as alias for `#favicon`
  - Added `#video_tag` as alias for `#video`
  - Added `#audio_tag` as alias for `#audio`

## v2.1.0.beta2 - 2023-10-04

### Added

- [Luca Guidi, Tim Riley] Reimplement assets integration (#1319, #1332, #1333, #1336)
- [Tim Riley] Introduce `Hanami::Helpers::AssetsHelper`, automatically included in view templates, scopes and parts when hanami-assets is bundled (#1319)

### Fixed

- [Tim Riley] Return appropriate response statuses based on error type (#1330)

### Changed

- [Tim Riley] Removed `#asset_path` in favour of `#asset_url` only (#1319)

## v2.1.0.beta1 - 2023-06-29

### Added

- [Tim Riley] Introduce `Hanami::View` extensions to use alongside hanami-view v2.1.0.beta1 (#1292)
- [Tim Riley] Enable standard helpers (from hanami-view) for all view parts and scopes (#1303,
  #1307)
- [Tim Riley] Add `Hanami::Helpers::FormHelper` and include in all view parts and scopes (#1305,
  #1307)
- [Tim Riley] Include user defined helpers (at `MyApp::Views::Helpers` or `MySlice::Views::Helpers`)
  in all view parts and scopes (#1307)
- [Tim Riley] Introduce `Hanami::Middleware::RenderErrors` middleware to render error responses (in HTML or JSON) when errors are raised. For HTML responses, the error pages are expected to be found in `public/{404,500}.html` (#1309)
- [Tim Riley] Use hanami-webconsole (if bundled) to render detailed error pages in development mode (#1311).

### Fixed

- [Tim Riley] Prevent matching incorrect slice names (due to partial matches) in `Hanami::SliceConfigurable`. This ensures appropriate config is applied to actions and views within their respective slices. (#1302)
- [Masanori Ohnishi] Ensure content-length properly appears in rack logs (#1306)

## v2.0.3 - 2023-02-01

### Fixed

- [Adam Lassek] Ensure to setup a logger in a non-default Hanami env
- [R Gibim] Use production logger settings for non-default Hanami env
- [Adam Lassek] Allow slices to have a default for registrations directory

## v2.0.2 - 2022-12-25

### Added

- [Luca Guidi] Official support for Ruby 3.2

### Fixed

- [Luca Guidi] Content Security Policy: remove deprecated `plugin-types`

## v2.0.1 - 2022-12-06

### Fixed

- [Luca Guidi] Ensure `Content-Security-Policy` HTTP response header to be returned as a single line
- [Tim Riley] Ensure Rack events are on internal notifications system

## v2.0.0 - 2022-11-22

### Added

- [Tim Riley] Allow custom code from Hanami app `lib/` to be required before to load the app
- [Tim Riley] Support the new `Hanami::Action::Config#formats` config from hanami-controller 2.0.0
- [Tim Riley] Automatically use body_parser middleware when actions `:json` format is configured

### Fixed

- [Luca Guidi] Ensure Hanami app to not crash when `hanami-controller` isn't bundled
- [Piotr Solnica] Several logger fixes

### Changed

- [Tim Riley] Don't assign a default MIME Type for Hanami apps

## v2.0.0.rc1 - 2022-11-08

### Added

- [Piotr Solnica] Use Zeitwerk to auto-load Hanami
- [Tim Riley] Introduce `Hanami::Slice.stop` to properly shutdown all the application slices

### Fixed

- [Luca Guidi] Ensure to properly mount Rack middleware in routing scope and slice
- [Tim Riley] Simplify and clarify usage of `Hanami::Config#environment`
- [Tim Riley] Improve error message for missing action class
- [Tim Riley] Expect nested slices to use parent’s namespace

### Changed

- [Piotr Solnica] Replace `Hanami::Logger` with `Dry::Logger`
- [Tim Riley] Remove duplicated configuration `config.session` and keep `config.actions.sessions`

## v2.0.0.beta4 - 2022-10-24

### Added

- [Peter Solnica] Improve middleware config by avoiding class names and requires: symbols instead of classes can be passed as middleware identifiers (`config.middleware.use(:body_parser, :json)`); constant namespaces can be configured for resolving symbols into class names (`config.middleware.namespaces = [Hanami::Middleware, MyStuff::Middlewares]`), with the first match winning; first-party middleware classes are required automatically. (#1215)

### Fixed

- [Luca Guidi] Do not attempt to load routes if hanami-router is not bundled (#1214)
- [Marc Busqué] Ensure nested slices are considered when auto-configuring application components using `Hanami::SliceConfigurable` (#1212)
- [Tim Riley] Ensure errors are raised during settings loading for any settings that are missing entirely from ENV (#1222)

### Changed

- [Tim Riley] Rename `Hanami::App.configuration` to `Hanami::App.config` and `Hanami::Configuration` to `Hanami::Config` (#1218)
- [Tim Riley] Make `Hanami::App.settings` available as a class method again (#1213)
- [Tim Riley] `config/settings.rb` in apps no longer has access to autoloaded constants (changed back to behavior pre-beta3) (#1213)
- [Tim Riley] Auto-generate a nested `Types` module in `Hanami::Settings` subclasses if dry-types is available, for added convenience in type checking settings (#1213)
- [Marc Busqué] Hide values from `Hanami::Settings#inspect` (values may contain sensitive data). Values can be inspected via `#inspect_values` (#1217)

## v2.0.0.beta3 - 2022-09-21

### Changed

- [Piotr Solnica] Simplify routes definition, by removing `routes` block from `config/routes.rb`

### Added

## v2.0.0.beta2 - 2022-08-16

### Added

- [Tim Riley] Added `config.slices` setting to specify a list of slices to load. This may also be set via a comma-separated string in the `HANAMI_SLICES` env var. [#1189]

  This is useful when only certain parts of your application are required for particular workloads. Specifying those slices directly improves boot time and minimizes memory usage, as well as ensuring clean boundaries between your slices.

  For example, given an app with both `blog`, `shop` and `admin` slices, you can specify only the first two to load:

  ```ruby
  # config/app.rb

  module AppName
    class App < Hanami::App
      config.slices = %w[blog shop]
    end
  end
  ```

  Or by setting `HANAMI_SLICES=blog,shop` in the env.

  You can also specify arbitrarily nested slices using dot delimiters. For example, if you have an `admin` slice with nested `shop` and `blog` slices, you can specify `config.slices = %w[admin.shop]` to only load the admin slice and its nested shop slice.

- [Tim Riley] Added `App.prepare_load_path`, which need only be called if you explicitly change your app's `config.root`. The `$LOAD_PATH` is otherwise still prepared automatically for the default `root` of `Dir.pwd`. [#1188]
- [Marc Busqué, Tim Riley] Added `Hanami.setup` to find and load your Hanami app file (expected at `config/app.rb`). This will search in the current directory, and will search upwards through parent directories until the app file is found. [#1197]

  This behavior allows `Hanami.setup` (and its counterpart convenience require, `require "hanami/setup"`) to work even when called
  from a nested directory within your Hanami app.

  Also added `Hanami.app_path`, returning the absolute path of the app file, if found.

### Changed

- [Tim Riley] Allow access to autoloaded constants from within `config/settings.rb` [#1186]

  New Hanami apps generate a types module at `lib/[app_name]/types.rb`. Now you can access it within your settings class to type check your settings, e.g.

  ```ruby
  # config/settings.rb

  module AppName
    class Settings < Hanami::Settings
      # By default, AppName::Types is defined at `lib/[app_name]/types.rb`, and can be autoloaded here
      setting :some_flag, constructor: Types::Params::Bool
    end
  end
  ```

  For settings defined within a slice, you can access types (or any constant) defined within the slice:

  ```ruby
  # slices/slice_name/config/settings.rb

  module SliceName
    class Settings < Hanami::Settings
      # SliceName::Types is expected to be defined at `slices/[slice_name]/types.rb`
      setting :some_slice_flag, constructor: Types::Params::bool
    end
  end
  ```

- [Tim Riley] Every slice has a distinct `Zeitwerk::Loader` instance at `Slice.autoloader`. This change enabled the autoloading within settings described above. [#1186]
- [Tim Riley] `Slice.settings` reader method has been removed. Access settings via `App["settings"]` or `Slice["settings"]` (after the slice has been prepared) instead. [#1186]
- [Tim Riley] dry-types is no longer a dependency specified in the gemspec. This is made available to generated app via a line in their `Gemfile` instead. [#1186]

### Fixed

- [Tim Riley] `config` explicitly set in `Hanami::Action` or `Hanami::View` base classes (either app- or slice-level) is no longer overridden by slice-level configuration [#1193]
- [Nikita Shilnikov] Load dry-monitor rack extension explicitly to avoid autoloading errors [#1198] [#1199]

## v2.0.0.beta1.1 - 2022-07-22

### Changed

- [Andrew Croome] Specified 2.0.0.beta dependencies for hanami-cli and hanami-utils (to prefer these over previously installed alpha versions) [#1187]

## v2.0.0.beta1 - 2022-07-20

### Added

- [Luca Guidi] Added support for `hanami` CLI [#1096]
- [Luca Guidi] Added support for Rake tasks for compatibility with Ruby hosting services (`db:migrate` and `assets:precompile`) [#1096]
- [Tim Riley] Add `app/` as source dir for application container [#1174]
- [Piotr Solnica] Allow Rack middleware to be inserted before/after a specific router middleware [#1176]

  ```ruby
  # config/routes.rb:

  module TestApp
    class Routes < Hanami::Routes
      slice :admin, at: "/admin" do
        use TestApp::Middlewares::AppendOne
        use TestApp::Middlewares::Prepare, before: TestApp::Middlewares::AppendOne
        use TestApp::Middlewares::AppendTwo, after: TestApp::Middlewares::AppendOne
      end
    end
  end
  ```

### Fixed

- [Tim Riley] Fallback to `RACK_ENV` if `HANAMI_ENV` isn't set [#1168]
- [Tim Riley] Print error friendly messages when a soft dependency isn't installed [#1166]
- [Piotr Solnica] Ensure to handle properly Rack middleware that accept a block

  ```ruby
  # config/app.rb:

  module TestApp
    class App < Hanami::App
      config.middleware.use(TestApp::TestMiddleware) do |env|
        env["tested"] = "yes"
      end
    end
  end
  ```

- [Tim Riley] Ensure to correctly activate session middleware [#1179]
- [Tim Riley] Avoid redundant auto-registrations for `lib/` files [#1184]

### Changed

- [Luca Guidi] Make `app/` the core of Hanami 2 apps
- [Luca Guidi] `Hanami::Application` -> `Hanami::App`
- [Luca Guidi] `Hanami.application` -> `Hanami.app`
- [Luca Guidi] `config/application.rb` -> `config/app.rb`
- [Luca Guidi] Remove `::Application::` namespace in public API class names (e.g. `Hanami::Application::Routes` -> `Hanami::Routes`) [#1172]
- [Tim Riley] Removed `Hanami::Configuration#source_dirs` due to the new autoloading and auto-registration features [#1174]
- [Tim Riley] Removed `Hanami::Configuration#settings_path`, `#settings_class_name` [#1175]
- [Tim Riley] Removed `Hanami::Configuration::Router#routes_path`, and `#routes_class_name` [#1175]
- [Tim Riley] Make `Hanami::App` to inherit from `Hanami::Slice` [#1162]

## v2.0.0.alpha8 - 2022-05-19

### Added

- [Tim Riley] Introduced `Hanami::Application::Action` as base class for actions that integrate with Hanami applications. Base action classes in Hanami applications should now inherit from this.
- [Tim Riley] Introduced `Hanami::Application::View` and `Hanami::Application::View::Context` as base classes for views and view contexts that integrate with Hanami applications. Base view classes in Hanami applications should now inherit from these.
- [Tim Riley] Introduced `Hanami::Application.application_name`, which returns an `Hanami::SliceName` instance, with methods for representing the application name in various formats.

### Fixed

- [Andrew Croome] When a request is halted, do not attempt to automatically render any view paired with an `Hanami::Application::Action`

### Changed

- [Tim Riley] `Hanami::Application.namespace_name`, `.namespace_path` have been removed. These can now be accessed from the `.application_name`.
- [Tim Riley] `Hanami::Slice.slice_name` now returns an `Hanami::SliceName` instance instead of a Symbol
- [Tim Riley] `Hanami::Slice.namespace_path` has been removed. This can now be accessed from the `.slice_name`.

## v2.0.0.alpha7.1 - 2022-03-09

### Fixed

- [Tim Riley] Fixed error creating slice classes when the enclosing module did not already exist

## v2.0.0.alpha7 - 2022-03-08

### Added

- [Tim Riley] Introduced `Hanami::ApplicationLoadError` and `Hanami::SliceLoadError` exceptions to represent errors encountered during application and slice loading.
- [Tim Riley] `Hanami::Slice.shutdown` can be used to stop all the providers in a slice

### Changed

- [Tim Riley] Slices are now represented as concrete classes (such as `Main::Slice`) inheriting from `Hanami::Slice`, as opposed to _instances_ of `Hanami::Slice`. You may create your own definitions for these slices in `config/slices/[slice_name].rb`, which you can then use for customising per-slice config and behavior, e.g.

  ```ruby
  # config/slices/main.rb:

  module Main
    class Slice < Hanami::Slice
      # slice config here
    end
  end
  ```

- [Tim Riley] Application-level `config.slice(slice_name, &block)` setting has been removed in favour of slice configuration within concrete slice class definitions
- [Tim Riley] You can configure your slice imports inside your slice classes, e.g.

  ```ruby
  # config/slices/main.rb:

  module Main
    class Slice < Hanami::Slice
      # Import all exported components from "search" slice
      import from: :search
    end
  end
  ```

- [Tim Riley] You can configure your slice exports inside your slice classes, e.g.

  ```ruby
  # config/slices/search.rb:

  module Search
    class Slice < Hanami::Slice
      # Export the "index_entity" component only
      export ["index_entity"]
    end
  end
  ```

- [Tim Riley] For advanced cases, you can configure your slice's container via a `prepare_container` block:

  ```ruby
  # config/slices/search.rb:

  module Search
    class Slice < Hanami::Slice
      prepare_container do |container|
        # `container` object is available here, with
        # slice-specific configuration already applied
      end
    end
  end
  ```

- [Tim Riley] `Hanami::Application.shutdown` will now also shutdown all registered slices

## v2.0.0.alpha6 - 2022-02-10

### Added

- [Luca Guidi] Official support for Ruby: MRI 3.1
- [Tim Riley] Introduce partial Slice imports and exports. It allows to selectively export a functionality from a slice and import into another.

  Import from `search` slice, uses `search` as the imported key namespace:

  ```ruby
  # config/application.rb

  module MyApp
    class Application < Hanami::Application
      config.slice(:admin) do
        import(from: :search)
      end
    end
  end
  ```

  Import from `search` slice with custom namespace:

  ```ruby
  # config/application.rb

  module MyApp
    class Application < Hanami::Application
      config.slice(:admin) do
        import(from: :search, as: :search_engine)
      end
    end
  end
  ```

  Import specific keys from `search` slice

  ```ruby
  # config/application.rb

  module MyApp
    class Application < Hanami::Application
      config.slice(:admin) do
        import(keys: ["run_query"], from: :search)
      end
    end
  end
  ```

  Export only specific keys from `search` slice, and import them in `admin`

  ```ruby
  # config/application.rb

  module MyApp
    class Application < Hanami::Application
      config.slice(:admin) do
        import(from: :search)
      end

      config.slice(:search) do
        container.config.exports = %w[run_query index_item]
      end
    end
  end
  ```

### Fixed

- [Luca Guidi] Ensure request logger to respect logger formatter option.

### Changed

- [Luca Guidi] Drop support for Ruby: MRI 2.6 and 2.7.
- [Tim Riley] `Hanami.init` => `Hanami.prepare` and `hanami/init` => `hanami/prepare`
- [Tim Riley] `Hanami.register_bootable` => `Hanami.register_provider`
- [Tim Riley] `Hanami.start_bootable` => `Hanami.start`
- [Tim Riley] `Hanami::Slice#init` => `Hanami::Slice#prepare`
- [Tim Riley] `Hanami::Slice#register_bootable` => `Hanami::Slice#register_provider`
- [Tim Riley] `Hanami::Slice#start_bootable` => `Hanami::Slice#start`

## v2.0.0.alpha5 - 2022-01-12

### Changed

- [Luca Guidi] Sensible default configuration for application logger, with per-environment defaults:

  The defaults are:

  - In **production**, log for level `info`, send logs to `$stdout` in JSON format without colours
  - In **development**, log for level `debug`, send logs to `$stdout` in single-line format with colours
  - In **test**, log for level `debug`, send logs to `log/test.log` in single-line format without colours

  To configure the logger:

  ```ruby
  module MyApp
    class Application < Hanami::Application
      config.logger.level = :info

      config.logger.stream = $stdout
      config.logger.stream = "/path/to/file"
      config.logger.stream = StringIO.new

      config.logger.format = :json
      config.logger.format = MyCustomFormatter.new

      config.logger.color = false # disable coloring
      config.logger.color = MyCustomColorizer.new

      config.logger.filters << "secret" # add
      config.logger.filters += ["yet", "another"] # add
      config.logger.filters = ["foo"] # replace

      # See https://ruby-doc.org/stdlib/libdoc/logger/rdoc/Logger.html
      config.logger.options = ["daily"] # time based log rotation
      config.logger.options = [0, 1048576] # size based log rotation
    end
  end
  ```

  To configure the logger for specific environments:

  ```ruby
  module MyApp
    class Application < Hanami::Application
      config.environment(:staging) do
        config.logger.level = :info
      end
    end
  end
  ```

  To assign a custom replacement logger object:

  ```ruby
  module MyApp
    class Application < Hanami::Application
      config.logger = MyCustomLogger.new
    end
  end
  ```

- [Tim Riley] Comprehensive `config.source_dirs` setting

  This replaces the previous `component_dir_paths` setting, and contains two nested settings:

  - `config.source_dirs.component_dirs` (backed by `Dry::System::Config::ComponentDirs`), for directories of source files intended to be registered as components
  - `config.source_dirs.autoload_paths`, for directories of source files not intended for registration as components, but still to be made accessible by the autoloader

  To add and configure your own additional component dirs:

  ```ruby
  module MyApp
    class Application < Hanami::Application
      # Adding a simple component dir
      config.source_dirs.component_dirs.add "serializers"

      # Adding a component dir with custom configuration
      config.source_dirs.component_dirs.add "serializers" do |dir|
        dir.auto_register = proc { |component|
          !component.identifier.start_with?("structs")
        }
      end
    end
  end
  ```

  To customize the configuration of the default component dirs ("lib", "actions", "repositories", "views"):

  ```ruby
  module MyApp
    class Application < Hanami::Application
      # Customising a default component dir
      config.source_dirs.component_dirs.dir("lib").auto_register = proc { |component|
        !component.identifier.start_with?("structs")
      }

      # Setting default config to apply to all component dirs
      config.source_dirs.component_dirs.auto_register = proc { |component|
        !component.identifier.start_with?("entities")
      }

      # Removing a default component dir
      config.source_dirs.component_dirs.delete("views")
    end
  end
  ```

  To configure the autoload paths (defaulting to `["entities"]`):

  ```ruby
  module MyApp
    class Application < Hanami::Application
      # Adding your own autoload paths
      config.source_dirs.autoload_paths << "structs"

      # Or providing a full replacement
      config.source_dirs.autoload_paths = ["structs"]
    end
  end
  ```

- [Tim Riley] Application router is lazy loaded (not requiring application to be fully booted) and now available via `Hanami.rack_app` or `Hanami.application.rack_app`, instead of the previous `Hanami.app` (which required the app to be booted first).

## v2.0.0.alpha4 - 2021-12-07

### Added

- [Luca Guidi] Manage Content Security Policy (CSP) with "zero-defaults" policy. New API to change CSP values and to disable the feature.

  ```ruby
  # Read a CSP value

  module MyApp
    class Application < Hanami::Application
      config.actions.content_security_policy[:base_uri] # => "'self'"
    end
  end
  ```

  ```ruby
  # Override a default CSP value

  module MyApp
    class Application < Hanami::Application
      # This line will generate the following CSP fragment
      # plugin-types ;
      config.actions.content_security_policy[:plugin_types] = nil
    end
  end
  ```

  ```ruby
  # Append to a default CSP value

  module MyApp
    class Application < Hanami::Application
      # This line will generate the following CSP fragment
      # script-src 'self' https://my.cdn.test;
      config.actions.content_security_policy[:script_src] += " https://my.cdn.test"
    end
  end
  ```

  ```ruby
  # Add a custom CSP key. Useful when CSP standard evolves.

  module MyApp
    class Application < Hanami::Application
      # This line will generate the following CSP fragment
      # my-custom-setting 'self';
      config.actions.content_security_policy['my-custom-setting'] = "'self'"
    end
  end
  ```

  ```ruby
  # Delete a CSP key.

  module MyApp
    class Application < Hanami::Application
      config.actions.content_security_policy.delete(:object_src)
    end
  end
  ```

  ```ruby
  # Disable CSP feature.

  module MyApp
    class Application < Hanami::Application
      config.actions.content_security_policy = false
    end
  end
  ```

## v2.0.0.alpha3 - 2021-11-09

### Added

- [Luca Guidi] Added `Hanami.shutdown` to stop all bootable components in the application container
- [Tim Riley] Added `component_dir_paths` application setting to allow for components to be loaded from additional directories inside each slice directory. To begin with, this defaults to `%w[actions repositories views]`. Components inside these directories are expected to be namespaced to match the directory name; e.g. given a `main` slice, `slices/main/actions/home.rb` is expected to define `Main::Actions::Home`, and will be registered in the slice container as `"actions.home"`.

### Changed

- [Tim Riley] A slice's classes can now be defined directly inside `slices/[slice_name]/lib/`; e.g. given a `main` slice, `slices/main/lib/example.rb` is expected to define `Main::Example`, and will be registered in the slice container as `"example"`
- [Tim Riley] The root `lib/` directory is no longer configured as a component dir, and classes inside `lib/[app_namespace]/` will no longer be auto-registered into the container. If you need to share components, create them in their own slices as appropriate, and import those slices into the other slices that require them.
- [Tim Riley] `lib/[app_namespace]/` is configured for autoloading, and `lib/` is added to `$LOAD_PATH` to support explicit requires for source files outside `lib/[app_namespace]/`.
- [Tim Riley] (Internal) Ported `Hanami::Configuration` and related classes to use dry-configurable
- [Tim Riley] Application inflector can be entirely replaced, if required, via `Hanami::Configuration#inflector=`. Custom inflection rules can still be provided to the default inflector via `Hanami::Configuration#inflections`.
- [Marc Busqué] App settings are defined within a concrete class rather than an anonymous block, to allow for users to leverage the typical behavior of Ruby classes, such as for defining their own types module to use for coercing setting values. This class also relies on dry-configurable for its settings implementation, so the standard dry-configurable `setting` API is available, such as the `constructor:` and `default:` options.

  ```ruby
  # frozen_string_literal: true

  require "dry/types"
  require "hanami/application/settings"

  module TestApp
    class Settings < Hanami::Application::Settings
      # Example usage of a types module (previously not possible inside the anonymous block)
      Types = Dry.Types()

      setting :session_secret, constructor: Types::String.constrained(min_size: 20)

      setting :some_bool, constructor: Types::Params::Bool, default: false
    end
  end
  ```

- [Marc Busqué] Application `settings_loader` and `settings_loader_options` have been replaced with `settings_store`, which is an updated abstraction for providing setting values to work with the new `Hanami::Application::Settings` implementation noted above (see `Application::Settings::DotenvStore` for the default store, which provides the same behavior as previously)
- [Marc Busqué] Routes are defined within a concrete class rather than an anonymous block, to provide consistency with the settings (noted above), as well a place for additional behavior (in future releases):

  ```ruby
  # frozen_string_literal: true

  require "hanami/application/routes"

  module MyApp
    class Routes < Hanami::Application::Routes
      define do
        slice :main, at: "/" do
          root to: "home.show"
        end
      end
    end
  end
  ```

## v2.0.0.alpha2 - 2021-05-04

### Added

- [Luca Guidi] Official support for Ruby: MRI 3.0
- [Tim Riley] Code autoloading via Zeitwerk
- [Tim Riley] `Hanami::Application` subclasses generate and configure a `Dry::System::Container`, accessible via `.container` and `AppNamespace::Container`, with several common container methods available directly via the application subclass (e.g. `Bookshelf::Application["foo"]` or `Hanami.application["foo"]`)
- [Tim Riley] Introduced `Hanami::Application.register_bootable` to register custom components
- [Tim Riley] Introduced `Hanami::Application.keys` to get the list of resolved components
- [Tim Riley] Dynamically create an auto-injection mixin (e.g. `Bookshelf::Deps`)

  ```ruby
  # frozen_string_literal: true

  module Bookshelf
    class CreateThing
      include Deps[service_client: "some_service.client"]

      def call(attrs)
        # Validate attrs, etc.
        service_client.create(attrs)
      end
    end
  end
  ```

- [Tim Riley] Introduced application settings. They are accessible via `Hanami.application.settings` in `config/settings.rb`
- [Tim Riley] Introduced application slices to organise high-level application concerns. Slices are generated based on subdirectories of `slices/`, and map onto corresponding ruby module namespaces, e.g. `slices/main` -> `Main`, with the slice instance itself being `Main::Slice` (as well as being accessible via `Hanami.application.slices[:main]`)
- [Tim Riley] Each slice generates and configures has its own `Dry::System::Container`, accessible via the slice instance (e.g. `Main::Slice.container`) as well as via its own constant (e.g. `Main::Container`)
- [Tim Riley] Slice containers automatically import the application container, under the `"application"` namespace
- [Tim Riley] Allow slice containers to be imported by other slice containers

### Changed

- [Luca Guidi] Drop support for Ruby: MRI 2.5
- [Tim Riley] Removed `config.cookies` in favor of `config.actions.cookies`
- [Tim Riley] Removed `config.sessions` in favor of `config.actions.sessions`
- [Tim Riley] Removed `config.security` settings

## v2.0.0.alpha1 - 2019-01-30

### Added

- [Luca Guidi] Implemented from scratch `hanami version`
- [Luca Guidi] Implemented from scratch `hanami server`
- [Luca Guidi] Main configuration is opinionated: when a setting is not specified in generated code, it uses a framework default.
- [Luca Guidi] Main configuration setting `environment`: to yield env based settings (e.g. `config.environment(:production) { |c| c.logger = {...} }`)
- [Luca Guidi] Main configuration setting `base_url`: to set the base URL of the app (e.g. `config.base_url = "https://example.com"`)
- [Luca Guidi] Main configuration setting `logger`: to set the logger options (e.g. `config.logger = { level: :info, format: :json }`)
- [Luca Guidi] Main configuration setting `routes`: to set the path to routes file (e.g. `config.routes = "path/to/routes"`)
- [Luca Guidi] Main configuration setting `cookies`: to set cookies options (e.g. `config.cookies = { max_age: 300 }`)
- [Luca Guidi] Main configuration setting `sessions`: to set session options (e.g. `config.sessions = :cookie, { secret: "abc" }`)
- [Luca Guidi] Main configuration setting `default_request_format`: to set the fallback for request format (aka MIME Type) (e.g. `config.default_request_format = :json`)
- [Luca Guidi] Main configuration setting `default_response_format`: to set the default response format (aka MIME Type) (e.g. `config.default_response_format = :json`)
- [Luca Guidi] Main configuration setting `middleware` to mount Rack middleware (e.g. `config.middleware.use MyMiddleware, "argument"`)
- [Luca Guidi] Main configuration setting `security` to set security settings (see below)
- [Luca Guidi] Main configuration setting `inflections` to configure inflections (e.g. `config.inflections { |i| i.plural "virus", "viruses" }`)
- [Luca Guidi] Main configuration security setting `x_frame_options`: defaults to `"deny"` (e.g. `config.security.x_frame_options = "sameorigin"`)
- [Luca Guidi] Main configuration security setting `x_content_type_options`: defaults to `"nosniff"` (e.g. `config.security.x_content_type_options = nil`)
- [Luca Guidi] Main configuration security setting `x_xss_protection`: defaults to `"1; mode=block"` (e.g. `config.security.x_xss_protection = "1"`)
- [Luca Guidi] Main configuration security setting `content_security_policy`: defaults to `"form-action 'self'; frame-ancestors 'self'; base-uri 'self'; default-src 'none'; script-src 'self'; connect-src 'self'; img-src 'self' https: data:; style-src 'self' 'unsafe-inline' https:; font-src 'self'; object-src 'none'; plugin-types application/pdf; child-src 'self'; frame-src 'self'; media-src 'self'"`
  (e.g. `config.security.content_security_policy[:style_src] += " https://my.cdn.example"` to add another source)
  (e.g. `config.security.content_security_policy[:plugin_types] = nil` to override the settings)

### Changed

- [Luca Guidi] Drop support for Ruby: MRI 2.3, and 2.4.
- [Luca Guidi] `Hanami::Application` must be used as superclass for main application under `config/application.rb` (e.g. `Bookshelf::Application`)
- [Luca Guidi] Main configuration is available at `config/application.rb` instead of `config/enviroment.rb`
- [Luca Guidi] Removed `Hanami.configure` in favor of main application configuration (e.g. `Bookshelf::Application.config`)
- [Luca Guidi] Removed DSL syntax for main configuration (from `cookies max_age: 600` to `config.cookies = { max_age: 600 }`)
- [Luca Guidi] Per environment settings must be wrapped in a block (e.g. `config.environment(:production) { |c| c.logger = {} }`)
- [Luca Guidi] Concrete applications are no longer supported (e.g. `Web::Application` in `apps/web/application.rb`)
- [Luca Guidi] Main routes must be configured at `config/routes.rb`:

```ruby
# frozen_string_literal: true

Hanami.application.routes do
  mount :web, at: "/" do
    root to: "home#index"
  end

  mount :admin, at: "/admin" do
    root to: "home#index"
  end
end
```

- [Luca Guidi] Per application routes are no longer supported (e.g. `apps/web/config/routes.rb`)
- [Luca Guidi] Removed `shotgun` and code reloading from the core. Code reloading is implemented by `hanami-reloader` gem.
- [Luca Guidi] Removed support for `.hanamirc`

## v1.3.4 - 2021-05-02

### Fixed

- [Slava Kardakov] Fix generated `config.ru` `require_relative` statement
- [Armin] Fix `Hanami::CommonLogger` elapsed time compatibility with `rack` 2.1.0+
- [Adam Daniels] Fix generated tests compatibility with `minitest` 6.0+

## v1.3.3 - 2019-09-20

### Added

- [Gray Manley] Standardize file loading for `.env` files (see: https://github.com/bkeepers/dotenv#what-other-env-files-can-i-use)

### Fixed

- [Alfonso Uceda & Luca Guidi] Ensure to use `:host` option when mounting an application in main router (e.g. `mount Beta::Application.new, at: "/", host: "beta.hanami.test"`)

## v1.3.2 - 2019-07-26

### Added

- [Luca Guidi] Support both `hanami-validations` 1 and 2

### Fixed

- [Wisnu Adi Nurcahyo] Ensure `hanami generate` syntax for Welcome page is compatible with ZSH
- [Luca Guidi] Don't let `hanami` to crash when called without `bundle exec`

## v1.3.1 - 2019-01-18

### Added

- [Luca Guidi] Official support for Ruby: MRI 2.6
- [Luca Guidi] Support `bundler` 2.0+

### Fixed

- [Aidan Coyle] Remove from app generator support for deprecated `force_ssl` setting
- [Alessandro Caporrini] Remove from app generator support for deprecated `body_parsers` setting
- [Daphne Rouw & Sean Collins] Make app generator to work when code in `config/environment.rb` uses double quotes

## v1.3.0 - 2018-10-24

### Added

- [Luca Guidi] Automatically log body payload from body parsers

### Fixed

- [Luca Guidi] Generate correct syntax for layout unit tests
- [Vladislav Yashin] Fix concatenation of `Pathname` and `String` in `Hanami::CommonLogger`

## v1.3.0.beta1 - 2018-08-08

### Added

- [Sean Collins] Generate new projects with RSpec as default testing framework
- [Alfonso Uceda] Generate actions/views/mailers with nested module/class definition

### Fixed

- [Anton Davydov] Make possible to pass extra settings for custom logger instances (eg. `logger SemanticLogger.new, :foo, :bar`)
- [graywolf] Ensure `hanami generate app` to work without `require_relative` entries in `config/environment.rb`
- [Makoto Tajitsu & Luca Guidi] Fixed regression for `hanami new .` that used to generate a broken project

### Fixed

- [John Downey] Don't use thread unsafe `Dir.chdir` to serve static assets

## v1.2.0 - 2018-04-11

## v1.2.0.rc2 - 2018-04-06

### Fixed

- [Kelsey Judson] Ensure to not reload code under `lib/` when `shotgun` isn't bundled

## v1.2.0.rc1 - 2018-03-30

## v1.2.0.beta2 - 2018-03-23

### Fixed

- [Luca Guidi] Raise meaningful error message when trying to access `session` or `flash` with disabled sessions
- [Pistos] Print stack trace to standard output when a CLI command raises an error

## v1.2.0.beta1 - 2018-02-28

### Added

- [Luca Guidi] HTTP/2 Early Hints

### Fixed

- [Alfonso Uceda] Render custom template if an exception is raised from a view or template

## v1.1.1 - 2018-02-27

### Added

- [Luca Guidi] Official support for Ruby MRI 2.5+

### Fixed

- [Alfonso Uceda] Fixed regression for mailer generator: when using options like `--from` and `--to` the generated Ruby code isn't valid as it was missing string quotes.
- [Luca Guidi] Generate tests for views including `:format` in `exposures`. This fixes view unit tests when the associated template renders a partial.

## v1.1.0 - 2017-10-25

### Fixed

- [Luca Guidi] Ensure `hanami db rollback` steps to be a positive integer

## v1.1.0.rc1 - 2017-10-16

### Added

- [Yuji Ueki] Generate RSpec tests with `:type` metadata (eg `type: :action`)
- [Kirill] Add `--relation` option for `hanami generate model` (eg `bundle exec hanami generate model user --relation=accounts`)

## v1.1.0.beta3 - 2017-10-04

### Fixed

- [Luca Guidi] Don't require `:plugins` group when running `hanami new`

## v1.1.0.beta2 - 2017-10-03

### Added

- [Luca Guidi] Introduce `:plugins` group for `Gemfile` in order enable Hanami plugin gems
- [Alfonso Uceda] CLI: `hanami db rollback` to revert one or more migrations at once

### Fixed

- [Gabriel Gizotti] Fix generate/destroy for nested actions

## v1.1.0.beta1 - 2017-08-11

### Added

- [Ben Johnson] Allow to use custom logger as `Hanami.logger` (eg. `Hanami.configure { logger Timber::Logger.new($stdout) }`)
- [akhramov] Generate spec file for application layout when generating a new app
- [Anton Davydov] Generate `README.md` file for new projects
- [Anton Davydov] Selectively boot apps via `HANAMI_APPS=web bundle exec hanami server`
- [Marion Duprey & Gabriel Gizotti] Log payload (params) for non-GET HTTP requests
- [Marion Duprey & Gabriel Gizotti] Filter sensitive data in logs

### Fixed

- [jarosluv] Ensure to remove the correct migration file when executing `hanami db destroy model`
- [sovetnik] Fix require path for Minitest spec helper

## v1.0.0 - 2017-04-06

## v1.0.0.rc1 - 2017-03-31

### Added

- [Luca Guidi] Allow `logger` setting in `config/environment.rb` to accept arbitrary arguments to make `Hanami::Logger` to be compatible with Ruby's `Logger`. (eg. `logger 'daily', level: :info`)

### Fixed

- [Luca Guidi] Ensure code reloading don't misconfigure mailer settings (regression from v1.0.0.beta3)
- [Luca Guidi] Ensure database disconnection to happen in the same thread of `Hanami.boot`
- [Luca Guidi] Ensure `mailer` block in `config/environment.rb` to be evaluated multiple times, according to the current Hanami environment
- [Luca Guidi] Ensure a Hanami project to require only once the code under `lib/`

## v1.0.0.beta3 - 2017-03-17

### Fixed

- [Luca Guidi] Try to disconnect from database at the boot time. This is useful to prune stale connection during production deploys.
- [Tobias Sandelius] Don't mount `Hanami::CommonLogger` middleware if logging is disabled for the project.
- [Anton Davydov] Don't configure mailers, if it's mailing is disabled for the project.
- [Marcello Rocha] Ensure code reloading don't misconfigure mailer settings
- [Jimmy Börjesson] Make `apps/web/application.rb` code to wrap around the 80th column

### Changed

- [Luca Guidi] Removed deprecated `ApplicationConfiguration#default_format`. Use `#default_request_format` instead.

## v1.0.0.beta2 - 2017-03-02

## v1.0.0.beta1 - 2017-02-14

### Added

- [Luca Guidi] Official support for Ruby: MRI 2.4
- [yjukaku] CLI: `hanami generate model` now also generates a migration
- [Luca Guidi] Generate `config/boot.rb` for new Hanami projects.
- [Luca Guidi] Introduced `Hanami.logger` as project logger
- [Luca Guidi] Automatic logging of HTTP requests, migrations, and SQL queries
- [Luca Guidi] Introduced `environment` for env specific settings in `config/environment.rb`

### Fixed

- [Marcello Rocha] Fix Hanami::Mailer loading
- [Kai Kuchenbecker] Serve only existing assets with `Hanami::Static`
- [Gabriel Gizotti] Ensure inline ENV vars to not be overwritten by `.env.*` files
- [Adrian Madrid] Ensure new Hanami projects to have the right `jdbc` prefix for JRuby
- [Luca Guidi] Fixed code reloading for objects under `lib/`
- [Semyon Pupkov] Ensure generated mailer to respect the project name under `lib/`
- [Semyon Pupkov] Fixed generation of mailer settings for new projects
- [Victor Franco] Fixed CLI subcommands help output

### Changed

- [Ozawa Sakuro] Don't include `bundler` as a dependency `Gemfile` for new Hanami projects
- [Luca Guidi] Make compatible with Rack 2.0 only
- [Luca Guidi] Removed `logger` settings from Hanami applications
- [Luca Guidi] Removed logger for Hanami applications (eg `Web.logger`)
- [Luca Guidi] Changed mailer syntax in `config/environment.rb`

## v0.9.2 - 2016-12-19

## Added

- [The Crab] Mark unit tests/specs as pending for generated actions and views

### Fixed

- [Luca Guidi] Rake task `:environment` no longer depends on the removed `:preload` task
- [Luca Guidi] Ensure force SSL to use the default port, or the configured one
- [Luca Guidi] Boot the project when other it's started without `hanami server` (eg. `puma` or `rackup`)

## v0.9.1 - 2016-11-18

### Fixed

- [Luca Guidi] Ensure JSON body parser to not eval untrusted input

## v0.9.0 - 2016-11-15

### Added

- [Christophe Philemotte] Introduced `hanami secret` to generate and print a new sessions secret

### Fixed

- [Bruz Marzolf] Skip project code preloading when code reloading is enabled
- [Bruz Marzolf] Ensure to generate project in current directory when running `hanami new .`
- [Pascal Betz] Fix constant lookup within the project namespace
- [Sean Collins] Ensure consistent order of code loading across operating systems
- [Luca Guidi] Ensure to load the project configurations only once
- [Luca Guidi] Fix duplicated Rack middleware in single Hanami application stacks

### Changed

- [Luca Guidi] Official support for Ruby MRI 2.3+
- [Luca Guidi] Removed support for "application" architecture
- [Luca Guidi] Removed `Hanami::Container.new` in favor of `Hanami.app`
- [Luca Guidi] Removed `Hanami::Container.configure` in favor of `Hanami.configure`
- [Luca Guidi] Configure model and mailer within `Hanami.configure` block in `config/environment.rb`
- [Luca Guidi] Removed `mapping` from model configuration
- [Luca Guidi] Removed `Hanami::Application.preload!` in favor of `Hanami.boot`
- [Luca Guidi] Removed experimental code support for `entr(1)`
- [Luca Guidi & Sean Collins] Renamed assets configuration `digest` into `fingerprint`

## v0.8.0 - 2016-07-22

### Added

- [Luca Guidi] Generate new projects with Subresurce Integrity enabled in production (security).
- [Luca Guidi] Include `X-XSS-Protection: 1; mode=block` in default response headers (security).
- [Luca Guidi] Include `X-Content-Type-Options: nosniff` in default response headers (security).
- [Trung Lê & Neil Matatall] Added support for Content Security Policy 1.1 and 2.0
- [Andrey Deryabin] Experimental code reloading with `entr(1)`
- [Anton Davydov] Introduced JSON logging formatter for production environment
- [Anton Davydov] Allow to set logging formatters per app and per environment
- [Anton Davydov] Allow to set logging levels per app and per environment
- [Anton Davydov] Application logging now can log to any stream: standard out, file, `IO` and `StringIO` objects.
- [Andrey Deryabin] Allow new projects to be generated with `--template` CLI argument (eg. `hanami new bookshelf --template=haml`)
- [Sean Collins] Add `--version` and `-v` for `hanami version` CLI

### Fixed

- [Josh Bodah] Ensure consistent CLI messages
- [Andrey Morskov] Ensure consistent user experience and messages for generators
- [Luca Guidi] Fixed generators for camel case project names
- [Anton Davydov] Fixed model generator for camel case project names
- [Leonardo Saraiva] Fix `Rakefile` generation to safely ignore missing RSpec in production
- [Sean Collins] When generate an action, append routes to route file (instead of prepend)
- [Sean Collins] When an action is destroyed via CLI, ensure to remove the corresponding route
- [Bernardo Farah] Fix `require_relative` paths for nested generated actions and views unit tests
- [Anton Davydov] If database and assets Rake tasks fails, ensure to exit the process with a non-successful code
- [Luca Guidi] remove `Shotgun::Static` in favor of `Hanami::Assets::Static` for development/test and `Hanami::Static` for production
- [Alexandr Subbotin] Load initializers in alphabetical order
- [Matt McFarland] Fix server side error when CSRF token is not sent
- [Erol Fornoles] Fix route generations for mounted apps
- [Mahesh] Fix destroy action for application architecture
- [Karim Tarek & akhramov] Reference rendering errors in Rack env's `rack.exception` variable. This enables compatibility with exception reporting SaaS.
- [Luca Guidi] Detect assets dependencies changes in development (Sass/SCSS)
- [Luca Guidi & Lucas Amorim] Make model generator not dependent on the current directory name, but to the project name stored in `.hanamirc`

### Changed

– [Luca Guidi] Drop support for Ruby 2.0 and 2.1

- [Trung Lê] Database env var is now `DATABASE_URL` (without the project name prefix like `BOOKSHELF_DATABASE_URL`
- [Trung Lê] `lib/config/mapping.rb` is no longer generated for new projects and no longer loaded.
- [Anton Davydov] New generated projects will depend (in their `Gemfile`) on `hanami` tiny version (`~> 0.8'`) instead of patch version (`0.8.0`)
- [Andrey Deryabin] `dotenv` is now a soft dependency that will be added to the `Gemfile` `:development` and `:test` groups for new generated projects.
- [Andrey Deryabin] `shotgun` is now a soft dependency that will be added to the `Gemfile` `:development` group for new generated projects.
- [Anton Davydov] New logo in welcome page
- [Ozawa Sakuro] Remove `require 'rubygems'` from generated code (projects, apps, routes, etc..)
- [Eric Freese] Disable Ruby warnings in generated `Rakefile` for Minitest/RSpec tasks
- [Luca Guidi] Allow views to render any HTTP status code. In actions use `halt(422)` for default status page or `self.status = 422` for view rendering.

## v0.7.3 - 2016-05-23

### Fixed

- [Pascal Betz] Use `Shotgun::Static` to serve static files in development mode and avoid to reload the env

## v0.7.2 - 2016-02-09

### Fixed

- [Alfonso Uceda Pompa] Fixed routing issue when static assets server tried to hijack paths that are matching directories in public directory

## v0.7.1 - 2016-02-05

### Fixed

- [Anton Davydov] Fixed routing issue when static assets server tried to hijack requests belonging to dynamic endpoints
- [Anatolii Didukh] Ensure to fallback to default engine for `hanami console`

## v0.7.0 - 2016-01-22

### Changed

- [Luca Guidi] Renamed the project

## v0.6.1 - 2016-01-19

### Fixed

- [Anton Davydov] Show the current app name in Welcome page (eg. `/admin` shows instructions on how to generate an action for `Admin` app)
- [Anton Davydov] Fix project creation when name contains dashes (eg. `"awesome-project" => "AwesomeProject"`)
- [Anton Davydov] Ensure to add assets related entries to `.gitignore` when a project is generated with the `--database` flag
- [deepj] Avoid blank lines in generated `Gemfile`
- [trexnix] Fix for `lotus destroy app`: it doesn't cause a syntax error in `config/application.rb` anymore
- [Serg Ikonnikov & Trung Lê] Ensure console to use the bundled engine

## v0.6.0 - 2016-01-12

### Added

- [Luca Guidi] Introduced configurable assets compressors
- [Luca Guidi] Introduced "CDN mode" in order to serve static assets via Content Distribution Networks
- [Luca Guidi] Introduced "Digest mode" in production in order to generate and serve assets with checksum suffix
- [Luca Guidi] Introduced `lotus assets precompile` command to precompile, minify and append checksum suffix to static assets
- [Luca Guidi] Send `Content-Cache` HTTP header when serving static assets in production mode
- [Luca Guidi] Support new env var `SERVE_STATIC_ASSETS="true"` in order to serve static assets for the entire project
- [Luca Guidi] Generate new applications by including `Web::Assets::Helpers` in `view.prepare` block
- [Luca Guidi] Introduced new Rake tasks `:preload` and `:environment`
- [Luca Guidi] Introduced new Rake tasks `db:migrate` and `assets:precompile` for Rails/Heroku compatibility
- [Tadeu Valentt & Lucas Allan Amorin] Added `lotus destroy` command for apps, models, actions, migrations and mailers
- [Lucas Allan Amorim] Custom initializers (`apps/web/config/initializers`) they are ran when the project is loaded and about to start
- [Trung Lê] Generate mailer templates directory for new projects (eg. `lib/bookshelf/mailers/templates`)
- [Tadeu Valentt] Alias `--database` as `-d` for `lotus new`
- [Tadeu Valentt] Alias `--arch` as `-a` for `lotus new`
- [Sean Collins] Let `lotus generate action` to guess HTTP method (`--method` arg) according to RESTful conventions
- [Gonzalo Rodríguez-Baltanás Díaz] Generate new applications with default favicon

### Fixed

- [Neil Matatall] Use "secure compare" for CSRF tokens in order to prevent timing attacks
- [Bernardo Farah] Fix support for chunked response body (via `Rack::Chunked::Body`)
- [Lucas Allan Amorim] Add `bundler` as a runtime dependency
- [Lucas Allan Amorim] Ensure to load properly Bundler dependencies when starting the application
- [Luca Guidi] Ensure sessions to be always available for other middleware in Rack stack of single applications
- [Ken Gullaksen] Ensure to specify `LOTUS_PORT` env var from `.env`
- [Andrey Deryabin] Fix `lotus new .` and prevent to generate the project in a subdirectory of current one
- [Jason Charnes] Validate entity name for model generator
- [Caius Durling] Fixed generator for nested actions (eg. `lotus generate action web domains/certs#index`)
- [Tadeu Valentt] Prevent to generate migrations with the same name
- [Luca Guidi] Ensure RSpec examples to be generated with `RSpec.describe` instead of only `describe`
- [Andrey Deryabin] Avoid `lotus` command to generate unnecessary `.lotusrc` files
- [Jason Charnes] Convert camel case application name into snake case when generating actions (eg. `BeautifulBlossoms` to `beautiful_blossoms`)
- [Alfonso Uceda Pompa] Convert dasherized names into underscored names when generating projects (eg. `awesome-project` to `awesome_project`)

### Changed

- [Sean Collins] Welcome page shows current year in copyright notes
- [Luca Guidi] Add `/public/assets*` to `.gitignore` of new projects
- [Luca Guidi] Removed support for `default_format` in favor of `default_request_format`
- [Luca Guidi] Removed support for `apps/web/public` in favor of `apps/web/assets` as assets sources for applications
- [Luca Guidi] Removed support for `serve_assets` for single applications in order to global static assets server enabled via `SERVE_STATIC_ASSETS` env var
- [Luca Guidi] `assets` configuration in `apps/web/application.rb` now accepts a block to configure sources and other settings

## v0.5.0 - 2015-09-30

### Added

- [Ines Coelho & Rosa Faria] Introduced mailers support
- [Theo Felippe] Added configuration entries: `#default_request_format` and `default_response_format`
- [Rodrigo Panachi] Introduced `logger` configuration for applications, to be used like this: `Web::Logger.debug`
- [Ben Lovell] Simpler and less verbose RSpec tests
- [Pascal Betz] Introduced `--method` CLI argument for action generator as a way to specify the HTTP verb

### Fixed

- [Luca Guidi] Handle conflicts between directories with the same name while serving static assets
- [Derk-Jan Karrenbeld] Include default value `font-src: self` for CSP HTTP header
- [Cam Huynh] Make CLI arguments immutable for `Lotus::Environment`
- [Andrii Ponomarov] Disable welcome page in test environment
- [Alfonso Uceda Pompa] Print error message and exit when no name is provided to model generator

### Changed

- [Theo Felippe] Deprecated `#default_format` in favor of: `#default_request_format`

## v0.4.1 - 2015-07-10

### Added

- [Trung Lê] Alias `--database` as `--db` for `lotus new`

### Fixed

- [Alfonso Uceda Pompa] Ensure to load correctly apps in `lotus console`
- [Alfonso Uceda Pompa] Ensure to not duplicate prefix for Container mounted apps (eg `/admin/admin/dashboard`)
- [Alfonso Uceda Pompa] Ensure generator for "application" architecture to generate session secret
- [Alfonso Uceda Pompa & Trung Lê & Hiếu Nguyễn] Exit unsuccessfully when `lotus generate model` doesn't receive a mandatory name for model
- [Miguel Molina] Exit unsuccessfully when `lotus new --database` receives an unknown value
- [Luca Guidi] Ensure to prepend sessions middleware, so other Rack components can have access to HTTP session

## v0.4.0 - 2015-06-23

### Added

- [Luca Guidi] Database migrations and new CLI commands for database operations
- [Luca Guidi] Cross Site Request Forgery (CSRF) protection
- [Hiếu Nguyễn & Luca Guidi] Application Architecture
- [Alfonso Uceda Pompa] Force SSL for applications
- [Luca Guidi] Introduced `--url` CLI argument for action generator
- [Luca Guidi] Added `rendered` "let" variable for new generated tests for views

### Fixed

- [Alfonso Uceda Pompa] Fix generated routes for Container applications mounted on a path different from `/`.
- [Luca Guidi] Reading `.lotusrc` pollutes `ENV` with unwanted variables.
- [Alfonso Uceda Pompa] Added sqlite extension to SQLite/SQLite3 database URL.

### Changed

- [Luca Guidi] `.env`, `.env.development` and `.env.test` are generated and expected to be placed at the root of the project.
- [Luca Guidi] Remove database mapping from generated apps.
- [Trung Lê & Luca Guidi] Remove default generated from new apps.
- [Luca Guidi] New projects should depend on `lotus-model ~> 0.4`

## v0.3.2 - 2015-05-22

### Added

- [Alfonso Uceda Pompa] Automatic secure cookies if the current connection is using HTTPS.
- [Alfonso Uceda Pompa] Routing helpers for actions (via `#routes`).
- [My Mai] Introduced `Lotus.root`. It returns the top level directory of the project.

### Fixed

- [Ngọc Nguyễn] Model generator should use new RSpec syntax.
- [Ngọc Nguyễn] Model generator must respect file name conventions for Ruby.
- [Ngọc Nguyễn] Action generator must respect file name conventions for Ruby.
- [Alfonso Uceda Pompa] Action generator must raise error if name isn't provided.
- [Luca Guidi] Container generator for RSpec let the application to be preloaded (discard `config.before(:suite)`)

## v0.3.1 - 2015-05-15

### Added

- [Hiếu Nguyễn] Introduced application generator (eg. `bundle exec lotus generate app admin` creates `apps/admin`).
- [Ngọc Nguyễn] Introduced model generator (eg. `bundle exec lotus generate model user` creates entity, repository and test files).
- [Ngọc Nguyễn] Introduced `Lotus.env`, `Lotus.env?` for current environment introspection (eg. `Lotus.env?(:test)` or `Lotus.env?(:staging, :production)`)
- [Miguel Molina] Skip view creation when an action is generated via `--skip-view` CLI arg.

### Fixed

- [Luca Guidi] Ensure routes to be loaded for unit tests

## v0.3.0 - 2015-03-23

### Added

- [Luca Guidi] Introduced action generator. Eg. `bundle exec lotus generate action web dashboard#index`
- [Alfonso Uceda Pompa] Allow to specify default cookies options in application configuration. Eg. `cookies true, { domain: 'lotusrb.org' }`
- [Tom Kadwill] Include `Lotus::Helpers` in views.
- [Linus Pettersson] Allow to specify `--database` CLI option when generate a new project. Eg. `lotus new bookshelf --database=postgresql`
- [Linus Pettersson] Initialize a Git repository when generating a new project
- [Alfonso Uceda Pompa] Produce `.lotusrc` when generating a new project
- [Alfonso Uceda Pompa] Security HTTP headers. `X-Frame-Options` and `Content-Security-Policy` are now enabled by default.
- [Linus Pettersson] Database console. Run with `bundle exec lotus db console`
- [Luca Guidi] Dynamic finders for relative and absolute routes. It implements method missing: `Web::Routes.home_path` will resolve to `Web::Routes.path(:home)`.

### Changed

– [Alfonso Uceda Pompa] Cookies will send `HttpOnly` by default. This is for security reasons.

- [Jan Lelis] Enable `templates` configuration for new generated apps
- [Mark Connell] Change SQLite file extension from `.db` to `.sqlite3`

## v0.2.1 - 2015-02-06

### Added

- [Huy Đỗ] Introduced `Lotus::Logger`
- [Jimmy Zhang] `lotus new` accepts a `--path` argument
- [Jimmy Zhang] Project generator for the current directory (`lotus new .`). This is useful to provide a web deliverable for existing Ruby gems.
- [Trung Lê] Add example mapping file for project generator: `lib/config/mapping.rb`
- [Hiếu Nguyễn] RSpec support for project generator: `--test=rspec` or `--test=minitest` (default)

### Fixed

- [Luca Guidi] `lotus version` to previx `v` (eg `v0.2.1`)
- [Rob Yurkowski] Ensure project name doesn't contain special or forbidden characters
- [Luca Guidi] Ensure all the applications are loaded in console
- [Trung Lê] Container architecture: preload only `lib/<projectname>/**/*.rb`
- [Hiếu Nguyễn] Fixed `lotus new` to print usage when project name isn't provided

## v0.2.0 - 2014-06-23

### Added

- [Luca Guidi] Introduced `lotus new` as a command to generate projects. It supports "container" architecture for now.
- [Luca Guidi] Show a welcome page when one mounted Lotus application doesn't have routes
- [Luca Guidi] Introduced `Lotus::Application.preload!` to preload all the Lotus applications in a given Ruby process. (Bulk `Lotus::Application.load!`)
- [Trung Lê] Allow browsers to fake non `GET`/`POST` requests via `Rack::MethodOverride`
- [Josue Abreu] Allow to define body parses for non `GET` HTTP requests (`body_parsers` configuration)
- [Alfonso Uceda Pompa] Allow to toggle static assets serving (`serve_assets` configuration)
- [Alfonso Uceda Pompa] Allow to serve assets from multiple sources (`assets` configuration)
- [Luca Guidi] Allow to configure `ENV` vars with per environment `.env` files
- [Alfonso Uceda Pompa] Introduced `lotus routes` command
- [Luca Guidi] Allow to configure low level settings for MVC frameworks (`model`, `view` and `controller` configuration)
- [Luca Guidi] Introduced `Lotus::Container`
- [Trung Lê] Include `Lotus::Presenter` as part of the duplicated modules
- [Trung Lê] Include `Lotus::Entity` and `Lotus::Repository` as part of the duplicated modules
- [Luca Guidi] Introduced code reloading for `lotus server`
- [Trung Lê] Allow to configure database adapter (`adapter` configuration)
- [Luca Guidi & Trung Lê] Allow to configure database mapping (`mapping` configuration)
- [Piotr Kurek] Introduced custom templates for non successful responses
- [Luca Guidi] Allow to configure exceptions handling (`handle_exceptions` configuration)
- [Michal Muskala] Allow to configure sessions (`sessions` configuration)
- [Josue Abreu] Allow to configure cookies (`cookies` configuration)
- [Piotr Kurek] Allow to yield multiple configurations per application, according to the current environment
- [David Celis] Allow to configure Rack middleware stack (`middleware` configuration)
- [David Celis] Introduced `lotus console` command. It runs the REPL configured in `Gemfile` (eg. pry or ripl). Defaults to IRb.
- [Luca Guidi] Introduced `Lotus::Environment` which holds the information about the current environment, and CLI arguments
- [Luca Guidi] Introduced `Lotus::Application.load!` to load and configure an application without requiring user defined code (controllers, views, etc.)
- [Leonard Garvey] Introduced `lotus server` command. It runs the application with the Rack server declared in `Gemfile` (eg. puma, thin, unicorn). It defaults to `WEBRick`.
- [Luca Guidi] Official support for MRI 2.1 and 2.2

### Changed

- [Alfonso Uceda Pompa] Changed semantic of `assets` configuration. Now it's only used to set the sources for the assets. Static serving assets has now a new configuration: `serve_assets`.

### Fixed

- [Luca Guidi] Ensure `HEAD` requests return empty body

## v0.1.0 - 2014-06-23

### Added

- [Luca Guidi] Allow to run multiple Lotus applications in the same Ruby process (framework duplication)
- [Luca Guidi] Introduced `Lotus::Routes` as factory to generate application URLs
- [Luca Guidi] Allow to configure scheme, host and port (`scheme`, `host` and `port` configuration)
- [Luca Guidi] Allow to configure a layout to use for all the views of an application (`layout` configuration)
- [Luca Guidi] Allow to configure routes (`routes` configuration)
- [Luca Guidi] Allow to configure several load paths for Ruby source files (`load_paths` configuration)
- [Luca Guidi] Allow to serve static files (`assets` configuration)
- [Luca Guidi] Render default pages for non successful responses (eg `404` or `500`)
- [Luca Guidi] Allow to configure the root of an application (`root` configuration)
- [Luca Guidi] Introduced `Lotus::Configuration`
- [Luca Guidi] Introduced `Lotus::Application`
- [Luca Guidi] Official support for MRI 2.0


[v2.3.1]: https://github.com/hanami/hanami/compare/v2.3.0...v2.3.1
[v2.3.0]: https://github.com/hanami/hanami/compare/v2.3.0.beta2...v2.3.0
[v2.3.0.beta2]: https://github.com/hanami/hanami/compare/v2.3.0.beta1...v2.3.0.beta2
[v2.3.0.beta1]: https://github.com/hanami/hanami/compare/v2.2.1...v2.3.0.beta1

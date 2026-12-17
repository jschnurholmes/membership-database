# Running the tests

The tests need MariaDB 10.6 or later (the period filter uses `JSON_TABLE`). They empty the database they run against, and `test/test_helper.rb` refuses to run unless `RAILS_ENV` is `test`.

## In the development containers

```bash
docker compose exec -e RAILS_ENV=test app bin/rails db:create db:schema:load
```

```bash
docker compose exec -e RAILS_ENV=test app bin/rails test
```

This uses the `members_test` database on the compose MariaDB service, and one database per worker (`members_test-0`, `members_test-1`, …) when there are 100 or more tests. Set `PARALLEL_WORKERS=1` to run in one process.

## Browser tests

`bin/rails test` skips `test/system`. Browser tests need Chrome, which the app image doesn't include. To use a Selenium Chromium container on the same Docker network:

```bash
docker run -d --name members-chrome --network cdny-members_default --shm-size=2g selenium/standalone-chromium:latest
```

```bash
docker compose exec -e RAILS_ENV=test -e SELENIUM_REMOTE_URL=http://members-chrome:4444 -e CAPYBARA_APP_HOST=app app bin/rails test:system
```

`CAPYBARA_APP_HOST` is the name the Chrome container uses to reach the app container. The first page in each run takes about half a minute while the stylesheets compile.

## Running one file or one test

```bash
docker compose exec -e RAILS_ENV=test app bin/rails test test/models/membership_test.rb
```

```bash
docker compose exec -e RAILS_ENV=test app bin/rails test test/models/membership_test.rb:42
```

## Conventions

- Build records with the helpers in `test/support/factories.rb`; there are no fixtures.
- The clock is fixed at 2026-06-15 (`test/support/fixed_clock.rb`). `create_current_periods` returns the expired 2024 period and the overlapping 2025 and 2026 periods that both cover that date.
- Tests that fail on purpose document a bug in the app; their failure messages say so. `test/REPORT.md` lists them.

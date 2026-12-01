# TripSplit Backend (Rails API)

Rails 8 API backend for TripSplit, providing authentication and expense-splitting endpoints.

## Requirements
- Ruby `3.2.0`
- Bundler
- PostgreSQL

## Setup

```bash
cp .env.example .env
bundle install
bin/rails db:prepare
```

Run the server:

```bash
bin/rails server
```

Backend runs on `http://localhost:3000` by default.

## Environment Variables

Local development:
- Create `backend/.env` from `backend/.env.example`.
- `dotenv-rails` loads values from `.env` automatically in `development` and `test`.

Database (`config/database.yml`):
- `DB_USERNAME` (default: `postgres`)
- `DB_PASSWORD` (default: `postgres`)
- `DB_HOST` (default: `localhost`)
- `DATABASE_URL` (optional in local, required in production; use Neon URL on Northflank)
- `TEST_DATABASE_URL` (optional disposable test database; defaults to `tripsplit_test` on local PostgreSQL)

JWT/Auth (`config/initializers/devise.rb`):
- `DEVISE_JWT_SECRET_KEY` (set this in real environments)
- `DEVISE_JWT_EXPIRATION_HOURS` (default: `24`)

Production/security:
- `RAILS_MASTER_KEY` (required in production)
- `FORCE_SSL` (default: `true` in production)
- `CORS_ALLOWED_ORIGINS` (comma-separated, for example `https://app.example.com`)
- `FRONTEND_APP_URL` (used to generate shareable invite links)

Northflank + Neon deployment notes:
- Set env vars in Northflank project settings (do not upload `.env`).
- Point `DATABASE_URL` to your Neon connection string.
- Ensure `RAILS_MASTER_KEY` and `DEVISE_JWT_SECRET_KEY` are both set.

## Authentication

Uses Devise + JWT.

Auth endpoints:
- `POST /users` (register)
- `POST /users/sign_in` (login)
- `DELETE /users/sign_out` (logout)

For protected routes, send:
- `Authorization: Bearer <jwt_token>`

## API Routes

Versioned API routes are under `/api/v1`.

Health check:
- `GET /up`

Main resources:
- `groups`
- nested `expenses`
- nested `settlements`
- nested `settlement_attempts` (prepare, resume, or cancel an external UPI payment)
- nested `payment_reminders` (send a reminder for an outstanding payment)
- nested `invites` (create/list/revoke invite links)
- `GET /api/v1/invites/:token`
- `POST /api/v1/invites/:token/accept`
- `GET /api/v1/groups/:group_id/balances`

## UPI payment attempts

Run `bin/rails db:migrate` when updating an existing checkout. UPI attempts require the `settlement_attempts` table.

The frontend saves a pending attempt before opening the UPI app. Only one pending attempt is allowed per payer and group. It survives refreshes and can be reviewed from another tab or device.

- `POST /api/v1/groups/:group_id/settlement_attempts` accepts `payment_attempt: { to_user_id, amount, date, note }`. It validates the current payable amount and returns `201`. If an attempt is already pending, it returns `409` with `payment_attempt` for recovery; the client must resume it without reopening UPI.
- `GET /api/v1/groups/:group_id/settlement_attempts` returns the current user's pending attempts in that group.
- `POST /api/v1/groups/:group_id/settlements` with `settlement: { payment_attempt_id }` records the saved details under the group lock. The first success returns `201`; retries return the same settlement with `200`, including after the group was archived. The saved attempt ID provides idempotency for this flow.
- `DELETE /api/v1/groups/:group_id/settlement_attempts/:id` marks an unresolved attempt cancelled after the user confirms no money was sent. Recorded attempts cannot be cancelled. A pending or unknown UPI result should be kept for later review.

If recording fails, retry recording the same attempt after checking the original UPI transaction. Starting another transfer may send money twice. A changed payable balance leaves the attempt pending for manual reconciliation. TripSplit does not receive verified bank payment status or reverse external transfers. Ordinary manual settlement requests without an attempt ID retain their existing behavior.

## Payment reminders

Run `bin/rails db:migrate` after updating an existing checkout. A creditor can send `POST /api/v1/groups/:group_id/payment_reminders` with `payment_reminder: { to_user_id }` to remind a registered group member who currently owes them money. The amount is calculated on the server using the group's settlement method; sending a reminder does not change balances or record a payment.

Reminders appear in the debtor's notification feed and use existing device push delivery when configured. A payer can turn them off under Profile → Notifications → Payment reminders. Archived groups, guests, unrelated members, and already-settled debts cannot receive reminders through this endpoint.

The cooldown is 24 hours per creditor, debtor, and group. The first request returns `201` and `next_available_at`. Requests during the cooldown return `429`, `Retry-After`, and `next_available_at`; simultaneous requests are serialized under the group lock. Balance suggestions include `reminder.can_send` and `reminder.next_available_at` for payments owed to the current viewer. The saved notification provides cooldown history even after it is read.

## Automated tests

The test suite always uses `TEST_DATABASE_URL` and never uses the development `DATABASE_URL`.

Prepare and run it locally or in CI, not in the production container:

```bash
RAILS_ENV=test bin/rails db:prepare
bin/rails test
```

Run only the financial service or API flow tests with:

```bash
bin/rails test test/services/balances
bin/rails test test/requests
```

The complete planned coverage is documented in `API_TEST_SCENARIOS.md`.

## Backfill expense categories

Run the preview against the target environment to see counts by proposed category.

```bash
bin/rails expenses:backfill_categories
```

Apply the assignments after reviewing the counts.

```bash
bin/rails 'expenses:backfill_categories[apply]'
```

Each run uses its start time as the cutoff and considers blank categories on expenses last updated before then, including expenses in archived groups. Expenses with ambiguous or unrecognized descriptions stay uncategorized.

## Dev Notes
- CORS is configured via `CORS_ALLOWED_ORIGINS` in `config/initializers/cors.rb`.
- Current app is API-only with Devise configured for JSON auth flows.

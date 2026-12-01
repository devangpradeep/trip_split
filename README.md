# TripSplit

TripSplit is a split-expense app with:
- `backend/`: Rails 8 API (JWT auth with Devise)
- `frontend/`: React + Vite UI

## Tech Stack
- Backend: Ruby 3.2, Rails 8.1, PostgreSQL, Devise JWT
- Frontend: React 19, Vite 8, Axios, React Router

## Project Structure
- `backend/` Rails API server on `http://localhost:3000`
- `frontend/` Vite dev server on `http://localhost:5173`

## Prerequisites
- Ruby `3.2.0`
- Bundler
- Node.js `20.19+` (20.x) or `22.12+`, and npm
- PostgreSQL `13+`

## Quick Start

1. Start PostgreSQL.
2. Start backend:

```bash
cd backend
bundle install
bin/rails db:prepare
bin/rails server
```

3. Start frontend in a second terminal:

```bash
cd frontend
npm install
npm run dev
```

4. Open `http://localhost:5173`.

## Environment Variables

Backend (`backend/config/database.yml`, `backend/config/initializers/devise.rb`) supports:
- `DB_USERNAME` (default: `postgres`)
- `DB_PASSWORD` (default: `postgres`)
- `DB_HOST` (default: `localhost`)
- `DEVISE_JWT_SECRET_KEY` (recommended to set in non-local envs)
- `DEVISE_JWT_EXPIRATION_HOURS` (default: `24`)
- `CORS_ALLOWED_ORIGINS` (comma-separated, default local dev origins only)
- `FRONTEND_APP_URL` (recommended in production for invite link generation)
- `RAILS_MASTER_KEY` (required in production)
- `FORCE_SSL` (default: `true` in production)

## Notes
- Health endpoint is available at `GET /up`.
- Frontend API config is env-driven (`frontend/.env.example`).

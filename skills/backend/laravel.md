# Skill: laravel

Category: backend · Test runner: `php artisan test` (Pest or PHPUnit — detect from repo)
When to use: read before any controller, service, repository, model, or migration work.

## Service–Repository Discipline

```
routes → Controller → FormRequest (validation) → Service (business) → Repository (persistence) → Model
```

- Controllers: ≤ ~20 lines per action — resolve validated input, call ONE service method,
  return a Resource/response. No queries, no business rules, no `DB::` in controllers. Ever.
- Validation lives in FormRequest classes (`php artisan make:request`), never inline
  `$request->validate()` in controllers for non-trivial input.
- Services hold business logic, are constructor-injected, and own DB transactions
  (`DB::transaction(fn () => ...)`).
- Repositories are the only layer touching Eloquent query building. Bind interface →
  implementation in a service provider. Models stay thin: relationships, casts, scopes,
  accessors — no business decisions.
- API responses go through `JsonResource` classes — never `return $model` raw.

## Eloquent Rules

- Eager-load explicitly (`with()`); N+1 is a defect — enable
  `Model::preventLazyLoading(!app()->isProduction())` in AppServiceProvider.
- `$fillable` allowlists on every model (never `$guarded = []`).
- No query builder calls in Blade views or controllers.

## Structure & Style

- Jobs for anything slower than a request should feel; events/listeners for cross-domain
  side-effects; never bury side-effects in model observers without an ADR.
- PSR-12 via Laravel Pint (`vendor/bin/pint`); config/env access through `config()`, never
  `env()` outside config files.

## Testing

- Feature tests hit real routes with `RefreshDatabase`; factories for all fixtures.
- Unit tests for services with repository interfaces faked/mocked.
- Assert database state (`assertDatabaseHas`) and response contracts (`assertJsonStructure`),
  not implementation internals.

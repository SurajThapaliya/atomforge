# Skill: spring

Category: backend · Test runner: `mvn test` / `./gradlew test` · Stacks with: java skill
When to use: read before any controller, service, repository, config, or Spring test work.

## Dependency Injection

- **Constructor injection ONLY.** `@Autowired` on fields or setters is forbidden. With a single
  constructor, omit the annotation entirely; make dependencies `private final`.
- No `@Lazy` circular-dependency band-aids — a cycle is a design defect: break it or ADR it.

## Layered Boundaries (decoupled architecture)

```
web (controllers, DTOs)  →  application (services, use-cases)  →  domain (entities, rules)
                                        ↓ (interfaces owned by application/domain)
                          infrastructure (repositories impl, clients, config)
```

- Controllers: HTTP concerns only — bind, validate (`@Valid`), delegate, map to response DTO.
  Zero business logic; zero repository access.
- Services own transactions: `@Transactional` at the service method, never on controllers or
  repositories; `readOnly = true` for queries.
- JPA entities NEVER cross the web boundary — map to DTOs (records) explicitly. Exposing an
  entity in a controller signature is a review blocker.
- Domain/application layers MUST NOT import `org.springframework.web.*` or persistence
  implementation classes.

## Configuration

- Type-safe `@ConfigurationProperties` records over `@Value` scatter.
- Profiles for environments; secrets from environment/vault, never committed YAML.

## Error Handling

- One `@RestControllerAdvice` with `ProblemDetail` (RFC 7807) responses. Services throw
  domain exceptions; controllers never try/catch business errors.

## Testing

- Slice tests first: `@WebMvcTest` (controllers, MockMvc), `@DataJpaTest` (repositories,
  Testcontainers for real DB behavior).
- Full `@SpringBootTest` only for wiring/e2e — keep the count low; it is the slowest oracle.
- No mocking of the class under test; mock ports, not internals.

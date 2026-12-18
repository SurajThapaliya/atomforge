# Skill: java

Category: backend · Test runner: `mvn test` (or `./gradlew test` — detect from repo)
When to use: read before writing ANY Java class, record, or test.

## Language Level

- Java 17+ baseline. Use records for immutable data carriers, sealed interfaces for closed
  hierarchies, switch expressions with exhaustiveness.
- Immutability by default: fields `final`, collections wrapped `List.copyOf(...)`; setters are
  a design smell outside frameworks that demand them.

## Nullness & Errors

- `Optional<T>` for "maybe absent" return values only — never for fields or parameters.
- Returning `null` from public methods is forbidden; returning null collections doubly so
  (return empty).
- Checked exceptions only when the caller can meaningfully recover; otherwise unchecked with a
  precise message. Never swallow exceptions (`catch (Exception e) {}` is a blocker).

## Design

- Program to interfaces at architectural seams only — do not interface-ify everything.
- Static utility classes: private constructor, stateless, and rare.
- `equals`/`hashCode`/`toString` via records or generated consistently — never hand-rolled
  partially.
- One public type per file; package-by-feature, not package-by-layer, unless Spring skill says
  otherwise for module boundaries.

## Testing (JUnit 5 + AssertJ)

- `@DisplayName` or method names in `should_do_x_when_y` form.
- AssertJ fluent assertions; one logical assertion cluster per test.
- Mockito only at architectural boundaries (ports); never mock value objects or the class
  under test. No `Thread.sleep` in tests — use awaitility-style waiting.

## Formatting

- google-java-format (or the repo's established formatter) — applied, not debated.

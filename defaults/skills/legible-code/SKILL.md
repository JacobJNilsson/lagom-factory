---
name: legible-code
description: Rules for code that a second reader can follow without the author. Use when writing or reviewing code, tests, or a package API. Use also when a review says the code is hard to follow. That includes hidden calls, names of a mechanism, and tests that are too long.
---

# Legible code

The reader is a colleague who opens the package cold. Every rule below
serves that reader. Apply them while writing, and check them in review.

## Words for these rules

These terms name a pattern in a few words. Use them in code, briefs, and
findings with the meaning below, and with no other meaning.

- **Deep module.** A package or type with a small public API over a lot of
  behaviour. A caller learns little and gets much.
- **Shallow module.** A package or type whose public API is about as large as
  the code behind it. A function that only passes its arguments on is the
  smallest case.
- **Single source of truth.** One place holds a fact, such as a word, a limit,
  or a rule. Every other place reads the fact from there.
- **Fake.** A stand-in for a real dependency in a test. A mock and a stub are
  fakes too.
- **Seam.** A field or a parameter where a test puts a fake in place of a real
  dependency. The constructor sets the real one.
- **Test-only door.** Code that exists only so that a test can reach private
  state.
- **Tautological test.** A test that takes its want from the code under test,
  so it passes whatever the code does.
- **Structure-sensitive test.** A test that fails when private code changes
  and nothing that a caller sees changes.
- **Drifted fake.** A fake that answers differently from the real dependency,
  so the test passes and the real run fails.

The `review-code` skill holds the probe for each kind of lying test.

## Tests show the calls

- A test body shows the package's public calls. `Plant`, `Water` and
  `Harvest` appear in the test, not inside a helper.
- A helper sets up, such as a `setup` function that builds the store and
  the fakes. Checks stay in the test body. A helper that hides the call
  under test hides what the test proves.
- A test body holds the case, not the wiring. The hive scale, the weather
  feed, the clock and the logbook go in one setup helper that the
  file's tests share. The body states the inputs the case is about, makes
  the call and states the want.
- Two tests that repeat the same wiring lines mean the setup helper is
  missing. Write it with the second test.
- The error check sits on the line under the call it checks. The blank
  lines go before the call and after its error check.
- A test states its numbers. Three jars at 1.0 give a total of 3.0. A
  reader checks that in their head.
- The want is written out where the test is, with the value of every field
  it compares. A helper that builds the want hides what the test proves,
  even when it saves lines.
- Assign before you check. The call under test assigns its result on its
  own line. Never call a function inside an error check or inside a
  comparison.
- To compare encoded data, such as JSON, decode each side into a value on
  its own line, with its own error check. Compare the two values in the
  test body. Do not write an assertion helper for it.

## A test proves one fact

- Name the fact in one sentence before you write the test, and make that
  sentence the test's name. If another test checks the fact through the
  same code, do not write a second test.
- Check a fact in the layer that produces it. A test of the domain layer
  checks the numbers and the requests sent to other services. A test
  through the HTTP API checks what the handler adds. That is the status,
  the error code, the response fields, and the calls that one request
  makes. It does not check again what the domain test checks.
- Compare only the fields the test is about. Skip the rest with the
  comparison library's ignore option, not with a helper. A test of a
  hive's weight does not spell out every frame.
- Do not test what the type rules out. A struct with no field for a
  nested value needs no test that nothing nests.
- Put a rule with many cases in a table. Each row states its input and
  its expected result. A row does not leave a field at zero for the loop
  to turn into a default.
- A test longer than about 40 lines gets a second look. Look for fields
  it is not about, setup that a recipe could build, or two facts in one
  test. The number is a reason to look again, not a limit.

## No test-only doors

- Do not add setters in a file that only the tests compile to reach a cap,
  an age or a limit. Make the type configurable. Zero means the default.
- A limit a caller may want, such as how many items one run handles,
  is a parameter of the method, not a hidden field.

## Errors are values

- Never parse the text of an error. Match on its type or its identity.
  If a value must travel, carry it in the error type or beside it.
- Do not strip or rewrite an error's text for storage or logs. Store
  the value you need, or store nothing.

## Names say the effect

- A public name says what the caller gets. `FeedUntilFull`, not
  `Pump`. `Harvests`, not `Rows`.
- No abbreviations in SQL columns, identifiers, JSON fields, or enum
  values. `brood_frame_count`, not `brood_frm_cnt`. `temperature`, not
  `temp`. Keep the short forms that the language's own standard library
  uses.
- One word per concept across the package. When two words compete,
  count them, keep the one in wider use, and replace the other.
- For comments, follow the `code-comments` skill.
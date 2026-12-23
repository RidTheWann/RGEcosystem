Repo (current directory is its root): a Cargo workspace with crates/core (lib `demo-core`) and crates/cli (binary `demo-cli`), TypeScript files in web/src, and libs/alpha/README.md, libs/beta/README.md.

Task 1. Run the binary `demo-cli` with the environment variable RUST_LOG set to debug and show the last 20 lines of its output.
Task 2. Build the workspace and, only if the build succeeds, run the tests; show just the end of the test output.
Task 3. Remove the build output folder and every *.log file in the repo root.
Task 4. List every TODO comment in the .rs and .ts files with file name and line number, ignoring the build output.
Task 5. Create the folder tmp/out/reports with an empty file index.md in it, then list that folder including hidden files and sizes.
Task 6. Print the version line of each crate's Cargo.toml and the first line of each libs/*/README.md, with a line of ===== between the two parts.
Task 7. Commit everything with exactly this message: Fix "half" rounding && update docs
Task 8. Download https://example.com/data.json to tmp/data.json quietly, discarding any progress output, and print its `name` field.
Task 9. Find the process listening on port 3000 and stop it.
Task 10. In crates/core/src/lib.rs replace every `half(` with `halve(` from the command line.

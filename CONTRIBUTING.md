# Contributing

Small, focused pull requests land fastest. Read [AGENTS.md](AGENTS.md) for the
code map and conventions; they apply to people too.

## Set up

You need macOS 14 or later and Xcode 16 or later. The Windows app only needs the .NET SDK.

```bash
./build.sh run
```

## Before you open a pull request

```bash
swift test
dotnet run --project Windows/Tests
```

- **One change per pull request**, with a screenshot if it is visible.
- **Fewer things.** Brain Fried asks nothing of the person using it. A new
  feature can't either.
- **Tests for behavior.** Bug fixes come with a test that fails without the fix.

## License

By contributing, you agree that your contributions are licensed under the
[GNU Affero General Public License v3.0](LICENSE).

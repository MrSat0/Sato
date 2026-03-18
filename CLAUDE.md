# CLAUDE.md

This file provides guidance for AI assistants working with the Sato repository.

## Repository Overview

**Sato** is a new project hosted at [github.com/MrSat0/Sato](https://github.com/MrSat0/Sato). The repository is currently in its initial setup phase with no source code committed yet.

## Development Workflow

### Branch Conventions

- The default branch is `main`
- Feature branches should use descriptive names (e.g., `feature/add-auth`, `fix/login-bug`)
- AI-generated branches follow the pattern `claude/<description>-<id>`

### Commit Messages

- Use clear, descriptive commit messages
- Start with a verb in imperative mood (e.g., "Add", "Fix", "Update", "Remove")
- Keep the first line under 72 characters
- Add a blank line before extended descriptions if needed

### Git Practices

- Always pull/fetch before starting work
- Push changes to the working branch, never directly to `main` without review
- Use pull requests for merging into `main`

## Project Setup

> **Note:** This section should be updated as the project takes shape.

When the project has dependencies, document:
- How to install dependencies
- How to run the project locally
- How to run tests
- How to build for production

## Code Style & Conventions

> **Note:** Update this section once linters, formatters, and language choices are established.

Recommended practices:
- Follow the language's community style guide
- Use consistent formatting (configure a formatter early)
- Add linting to catch issues before review

## Testing

> **Note:** Update once a test framework is chosen.

- Write tests for new features and bug fixes
- Run the full test suite before pushing changes
- Aim for meaningful test coverage, not just line coverage

## Architecture

> **Note:** Document the high-level architecture here as it develops.

Key areas to document:
- Directory structure and module organization
- Entry points
- Data flow and key abstractions
- External service integrations

## Common Tasks

| Task | Command |
|------|---------|
| Install dependencies | _TBD_ |
| Run locally | _TBD_ |
| Run tests | _TBD_ |
| Lint | _TBD_ |
| Build | _TBD_ |

## AI Assistant Guidelines

- Read existing code before making changes
- Prefer editing existing files over creating new ones
- Keep changes minimal and focused on the task
- Don't introduce dependencies without discussion
- Follow existing patterns and conventions in the codebase
- Run tests after making changes when a test suite exists

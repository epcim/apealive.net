# make me : APe - Technical Blog Justfile
set shell := ["/opt/homebrew/bin/fish", "-c"]

# Import Hugo and Blog modules as namespaces (requires just v1.13.0+)
mod blog 'just/blog.just'
mod hugo 'just/hugo.just'

# List all available recipes across namespaces
default:
    @just --list

# Shortcut to serve the site locally
serve:
    @just hugo::serve

# Shortcut to compile the site for production
build:
    @just hugo::build

# Shortcut to clean caches
clean:
    @just hugo::clean

# Setup Python environment using uv
setup-env:
    uv venv
    @echo "Virtual environment created! Activate with: source .venv/bin/activate"

# Shortcut to create a new Markdown post bundle (folder-per-article) from clipboard
new-post title:
    @just blog::new-post "{{title}}"

# Shortcut to create a new AsciiDoc post bundle (folder-per-article) from clipboard
new-post-adoc title:
    @just blog::new-post-adoc "{{title}}"

# Validate and run tests on the website compilation
test:
    @just hugo::test

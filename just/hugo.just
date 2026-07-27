# Hugo sub-justfile for site operations
set shell := ["/opt/homebrew/bin/fish", "-c"]

# Run the local Hugo development server with drafts enabled
serve:
    hugo server -D -F --source ..

# Build the optimized production site in the public/ folder
build:
    hugo --gc --minify --source ..

# Clean temporary folders, resources, and build output
clean:
    rm -rf ../public ../resources ../.hugo_build_temp

# Run tests and validate Hugo configuration
test:
    hugo --gc --minify --source ..

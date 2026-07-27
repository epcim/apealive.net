# Blog content management sub-justfile written in Fish Shell
set shell := ["/opt/homebrew/bin/fish", "-c"]

# Create a new Markdown article (folder-per-article Page Bundle) and paste clipboard content
new-post title:
    #!/usr/bin/env fish
    set title "{{title}}"
    set slug (echo "$title" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g' | sed -E 's/^-+|-+$//g')
    set out_dir "../content/post/$slug"
    mkdir -p $out_dir
    set out_file "$out_dir/index.md"
    set date_str (date +"%Y-%m-%dT%H:%M:%S+02:00")
    
    set content (pbpaste)
    if test -z "$content"
        set content "<!-- Paste your Obsidian-friendly Markdown content here. -->\n\nThis is a placeholder for your content."
    end
    
    echo "---" > $out_file
    echo "title: \"$title\"" >> $out_file
    echo "date: $date_str" >> $out_file
    echo "tags: []" >> $out_file
    echo "draft: false" >> $out_file
    echo "---" >> $out_file
    echo "" >> $out_file
    echo "$content" >> $out_file
    
    echo "🎉 Success! Created new Page Bundle article:"
    echo "  - Title:   $title"
    echo "  - Slug:    $slug"
    echo "  - Format:  MD"
    echo "  - Date:    $date_str"
    echo "  - Path:    $out_file"
    echo ""
    echo "📂 Upload image here:"
    echo "  mkdir -p content/post/$slug/"
    echo "  Reference as: ![Caption](image.png)"
    echo ""
    echo "🚀 Opening index.md in Neovim..."
    nvim $out_file

# Create a new AsciiDoc article (folder-per-article Page Bundle) and paste clipboard content
new-post-adoc title:
    #!/usr/bin/env fish
    set title "{{title}}"
    set slug (echo "$title" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g' | sed -E 's/^-+|-+$//g')
    set out_dir "../content/post/$slug"
    mkdir -p $out_dir
    set out_file "$out_dir/index.adoc"
    set date_str (date +"%Y-%m-%dT%H:%M:%S+02:00")
    
    set content (pbpaste)
    if test -z "$content"
        set content "= $title\n:showtitle:\n\nPaste your AsciiDoc content here."
    end
    
    echo "---" > $out_file
    echo "title: \"$title\"" >> $out_file
    echo "date: $date_str" >> $out_file
    echo "tags: []" >> $out_file
    echo "draft: false" >> $out_file
    echo "---" >> $out_file
    echo "" >> $out_file
    echo "$content" >> $out_file
    
    echo "🎉 Success! Created new Page Bundle article:"
    echo "  - Title:   $title"
    echo "  - Slug:    $slug"
    echo "  - Format:  ADOC"
    echo "  - Date:    $date_str"
    echo "  - Path:    $out_file"
    echo ""
    echo "📂 Upload image here:"
    echo "  mkdir -p content/post/$slug/"
    echo "  Reference as: image::image.png[Caption]"
    echo ""
    echo "🚀 Opening index.adoc in Neovim..."
    nvim $out_file

# Create a quick technical bookmark / URL record
add-link title url:
    #!/usr/bin/env fish
    set title "{{title}}"
    set url "{{url}}"
    set slug "link-"(echo "$title" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g' | sed -E 's/^-+|-+$//g')
    set out_dir "../content/post/$slug"
    mkdir -p $out_dir
    set out_file "$out_dir/index.md"
    set date_str (date +"%Y-%m-%dT%H:%M:%S+02:00")
    
    echo "---" > $out_file
    echo "title: \"$title\"" >> $out_file
    echo "date: $date_str" >> $out_file
    echo "tags: ['link', 'bookmark']" >> $out_file
    echo "draft: false" >> $out_file
    echo "---" >> $out_file
    echo "" >> $out_file
    echo "Bookmark Link: [{$title}]({$url})" >> $out_file
    echo "" >> $out_file
    echo "### Context / Notes" >> $out_file
    echo "- Added on $date_str" >> $out_file
    
    echo "🎉 Success! Added technical bookmark:"
    echo "  - Title:   $title"
    echo "  - Slug:    $slug"
    echo "  - Format:  Bookmark Link"
    echo "  - Date:    $date_str"
    echo "  - Path:    $out_file"

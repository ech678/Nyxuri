# Deliberately limited canonical TOML, not a general TOML parser.
# Strings use the common single-line basic-string / JSON escape subset.
def trim: gsub("^\\s+|\\s+$"; "");
def safe_id: test("^[A-Za-z0-9_-]+(?:[.][A-Za-z0-9_-]+)*$");
def issue($message):
    .errors += ["Line \(.line + 1): \($message)"] |
    if .current >= 0 then .sections[.current].errors += [$message] else . end;
def finish:
    if .current >= 0 then .sections[.current].end = .line else . end;
def path($base):
    if . == "~" or . == "$HOME" then $ENV.HOME
    elif startswith("~/") then $ENV.HOME + .[1:]
    elif startswith("$HOME/") then $ENV.HOME + .[5:]
    else . end |
    if test("[$`\u0000-\u001f\u007f]") or startswith("~") or . == "" then ""
    elif startswith("/") then .
    elif $base != "" then $base + "/" + .
    else "" end;
split("\n") as $lines |
reduce range(0; $lines | length) as $i (
    {sections: [], catalog: {}, errors: [], current: -1, catalogId: "", context: "", line: 0};
    .line = $i | ($lines[$i] | trim) as $s |
    if $s == "" or ($s | startswith("#")) then .
    elif ($s | test("^\\[templates\\.(?:[A-Za-z0-9_-]+|\"[A-Za-z0-9._-]+\")\\]\\s*(?:#.*)?$")) then
        finish | .catalogId = "" |
        ($s | capture("^\\[templates\\.(?<id>[A-Za-z0-9_-]+|\"[A-Za-z0-9._-]+\")\\]").id | gsub("\""; "")) as $id |
        .sections += [{id: $id, start: $i, end: ($lines | length), fields: {}, errors: []}] |
        .current = (.sections | length) - 1 | .context = "template" |
        if ($id | safe_id) then . else issue("Invalid template ID") end
    elif ($s | test("^\\[catalog\\.(?:[A-Za-z0-9_-]+|\"[A-Za-z0-9._-]+\")\\]\\s*(?:#.*)?$")) then
        finish | .current = -1 |
        ($s | capture("^\\[catalog\\.(?<id>[A-Za-z0-9_-]+|\"[A-Za-z0-9._-]+\")\\]").id | gsub("\""; "")) as $id |
        if ($id | safe_id) then
            .catalogId = $id | .context = "catalog" |
            .catalog[$id] = (.catalog[$id] // {})
        else
            .catalogId = "" | .context = "unsupported" | issue("Invalid catalog ID")
        end
    elif ($s | startswith("[")) then
        finish | .current = -1 | .catalogId = "" |
        if $s == "[config]" and $origin == "builtin" then .context = "config"
        else .context = "unsupported" | issue("Unsupported section syntax: " + $s) end
    elif .context == "config" and $s == "version_check = false" then .
    elif .context == "catalog" then
        (try ($s | [capture("^(?<key>name|category|icon|description|group|compositor)\\s*=\\s*(?<value>\"(?:[^\"\\\\\\x00-\\x1f]|\\\\[\"\\\\bfnrt]|\\\\u[0-9A-Fa-f]{4})*\")\\s*(?:#.*)?$")] | .[0]) catch null) as $field |
        if $field == null then issue("Unsupported catalog field or string syntax")
        else (try ($field.value | fromjson) catch null) as $value |
            if $value == null then issue("Invalid string")
            else .catalog[.catalogId][$field.key] = $value end
        end
    elif .context == "template" then
        (try ($s | [capture("^(?<key>input_path|output_path|post_hook|requires_path)\\s*=\\s*(?<value>\"(?:[^\"\\\\\\x00-\\x1f]|\\\\[\"\\\\bfnrt]|\\\\u[0-9A-Fa-f]{4})*\")\\s*(?:#.*)?$")] | .[0]) catch null) as $field |
        (try ($s | [capture("^(?<key>hook_async)\\s*=\\s*(?<value>true|false)\\s*(?:#.*)?$")] | .[0]) catch null) as $bfield |
        if $field != null then
            if (.sections[.current].fields | has($field.key)) then issue("Duplicate field: " + $field.key)
            else (try ($field.value | fromjson) catch null) as $value |
                if $value == null then issue("Invalid string")
                else .sections[.current].fields[$field.key] = $value end
            end
        elif $bfield != null then
            if (.sections[.current].fields | has($bfield.key)) then issue("Duplicate field: " + $bfield.key)
            else .sections[.current].fields[$bfield.key] = ($bfield.value == "true") end
        else issue("Unsupported template field or string syntax") end
    else issue("Unsupported registry syntax") end
) |
.sections as $all |
.catalog as $catalog |
.sections |= map(
    . as $entry |
    ($catalog[$entry.id] // {}) as $meta |
    .origin = $origin |
    .title = (($meta.name // "") | if . == "" then $entry.id else . end) |
    .category = (($meta.category // "") | if . == "" then (if $origin == "user" then "user" else "misc" end) else . end) |
    .icon = (($meta.icon // "") | if . == "" then "palette" else . end) |
    .description = ($meta.description // "") |
    .group = ($meta.group // "") |
    .compositor = ($meta.compositor // "") |
    .inputPath = ((.fields.input_path // "") | path($base)) |
    .outputPath = ((.fields.output_path // "") | path("")) |
    .postHook = (.fields.post_hook // "") |
    .hasPostHook = (.postHook != "") |
    .requiresPath = ((.fields.requires_path // "") | if . == "" then "" else path("") end) |
    .hookAsync = (.fields.hook_async // false) |
    if ([$all[] | select(.id == $entry.id)] | length) > 1 then .errors += ["Duplicate template ID"] else . end |
    if .inputPath == "" then .errors += ["Invalid input path"] else . end |
    if .outputPath == "" or (.outputPath | endswith("/")) then .errors += ["Use an absolute output file path, ~/ or $HOME/"] else . end |
    .valid = (.errors | length == 0) | .error = (.errors | unique | join("; "))
) | {sections, errors}
